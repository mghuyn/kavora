import { createHash, createHmac } from 'node:crypto';
import { AppError, permissions } from './security.js';

// Explicit, per-shop enrollment. A coincidentally identical SQL shop ID does
// not grant access to a room. Only the trusted backend operator sets this map.
export function parseChatRooms(raw) {
  if (!raw?.trim()) return new Map();
  let entries;
  try {
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw Error();
    entries = Object.entries(parsed);
    for (const [shop, key] of entries) {
      if (!/^[A-Za-z0-9_-]{1,100}$/.test(shop) || typeof key !== 'string' || !/^[a-fA-F0-9]{64}$/.test(key)) throw Error();
    }
  } catch {
    throw new Error('CHAT_SHARED_ROOMS_JSON phải là JSON ánh xạ mã gian hàng sang khóa hex 64 ký tự.');
  }
  return new Map(entries.map(([shop, key]) => [shop, createHmac('sha256', Buffer.from(key, 'hex')).update(`kavora-chat-v1:${shop}`).digest('hex')]));
}

// RTDB key ordering is lexicographic for these non-integer keys. Using hex
// preserves ID ordering without any forbidden Firebase path characters.
export function messageKey(message) {
  const time = Date.parse(message.createdAt);
  if (!Number.isSafeInteger(time) || time < 0 || typeof message.id !== 'string' || !message.id || message.id.length > 100) {
    throw new AppError(422, 'Mốc tin nhắn không hợp lệ.');
  }
  return `m${String(time).padStart(15, '0')}_${Buffer.from(message.id).toString('hex')}`;
}
const tokenKey = token => createHash('sha256').update(token).digest('hex');
const leaseMs = 8 * 60 * 60 * 1000;

export class CloudChatStore {
  constructor(root, rooms) {
    this.root = root;
    this.rooms = rooms;
  }
  room(shopId) {
    const key = this.rooms.get(shopId);
    if (!key) throw new AppError(403, 'Gian hàng chưa được cấu hình chat dùng chung.');
    return this.root.child(`chatRoomsV1/${key}`);
  }
  messages(shopId) { return this.room(shopId).child('messages'); }
  async listChatMessages(shopId, {cursor = null, limit = 40} = {}) {
    let query = this.messages(shopId).orderByKey();
    if (cursor) query = query.endBefore(messageKey(cursor));
    const snapshot = await query.limitToLast(limit + 1).once('value');
    const rows = [];
    snapshot.forEach(child => { rows.push(child.val()); });
    return {messages: rows.slice(-limit).map(row => ({...row, shopId})), hasMore: rows.length > limit};
  }
  async appendChatMessage(message) {
    const ref = this.messages(message.shopId).child(messageKey(message));
    // Never overwrite existing history, including when importing it again.
    const result = await ref.transaction(current => current === null ? message : undefined);
    return {message: result.snapshot.val(), inserted: result.committed};
  }
  async importSqlHistory(store, shopId) {
    let cursor = null;
    let imported = 0;
    for (;;) {
      const page = await store.listChatMessages(shopId, {cursor, limit: 80});
      for (const message of page.messages) {
        if (message.shopId !== shopId) throw new Error('SQL chat history does not match shop');
        if ((await this.appendChatMessage(message)).inserted) imported++;
      }
      if (!page.hasMore || !page.messages.length) return imported;
      const oldest = page.messages[0];
      cursor = {createdAt: oldest.createdAt, id: oldest.id};
    }
  }
  subscribe(shopId, onChange, onError) {
    const query = this.messages(shopId).orderByKey().limitToLast(1);
    const handler = () => onChange();
    query.on('value', handler, onError);
    return () => query.off('value', handler);
  }
  async saveChatDevice(device) {
    await this.room(device.shopId).child(`devices/${tokenKey(device.token)}`).set({
      ...device, expiresAt: Date.now() + leaseMs,
    });
  }
  async removeChatDevice(shopId, userId, token) {
    await this.room(shopId).child(`devices/${tokenKey(token)}`).transaction(current => current?.userId === userId ? null : undefined);
  }
  async chatPushTokens(shopId, senderId, state) {
    // Only notify identities still active and authorized in the sender's SQL.
    // Shared installs must use the same employee IDs; not a central identity service.
    const users = new Set((state.users ?? []).filter(user => user.shopId === shopId && user.id !== senderId && user.active && permissions[user.role]?.includes('chat')).map(user => user.id));
    const snap = await this.room(shopId).child('devices').once('value');
    const tokens = new Set();
    const expired = [];
    snap.forEach(child => {
      const device = child.val();
      if (device?.expiresAt <= Date.now()) expired.push(child.key);
      else if (device?.shopId === shopId && users.has(device.userId) && Number.isFinite(device.expiresAt) && typeof device.token === 'string') tokens.add(device.token);
    });
    // A refreshed registration must not be deleted by cleanup of an old snapshot.
    await Promise.allSettled(expired.map(key => this.room(shopId).child(`devices/${key}`).transaction(current => current && current.expiresAt <= Date.now() ? null : undefined)));
    return [...tokens];
  }
  async removeChatTokens(shopId, tokens) {
    await Promise.allSettled(tokens.map(token => this.room(shopId).child(`devices/${tokenKey(token)}`).remove()));
  }
}

export function cloudChatFor(realtime, rooms, shopId) {
  if (!rooms.has(shopId)) return null;
  if (!realtime.ref?.root || realtime.mode !== 'firebase') {
    // No silent fallback: otherwise the two machines would diverge again.
    throw new AppError(503, 'Chat dùng chung chưa kết nối Firebase. Kiểm tra cấu hình backend.');
  }
  return new CloudChatStore(realtime.ref.root, rooms);
}
