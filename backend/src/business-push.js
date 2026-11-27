import { permissions } from './security.js';
import { pushPayload } from './push-payload.js';

const key = (row) => JSON.stringify([row.shopId, row.id]);
const rows = (state, name) => state[name] ?? [];
const index = (list) => new Map(list.map(row => [key(row), row]));

// Capture only business fields before mutation. Never retain credentials or tokens.
export function pushSnapshot(state) {
  return {
    orders: rows(state, 'orders').map(o => ({ shopId: o.shopId, id: o.id, status: o.status,
      items: (o.items ?? []).map(i => ({ id: i.id, status: i.status })) })),
    ingredients: rows(state, 'ingredients').map(i => ({ shopId: i.shopId, id: i.id, stock: i.stock, threshold: i.threshold })),
    invoices: rows(state, 'invoices').map(i => ({ shopId: i.shopId, id: i.id })),
  };
}

// Only transitions produce a notification; replayed idempotent commands do not.
export function businessPushEvents(before, after) {
  const events = [];
  const oldOrders = index(before.orders);
  const oldStock = index(before.ingredients);
  const oldInvoices = index(before.invoices);
  const add = (shopId, type, permission, title, body) => {
    if (shopId) events.push({shopId, type, permission, title, body});
  };
  for (const o of rows(after, 'orders')) {
    const old = oldOrders.get(key(o));
    const previous = new Map((old?.items ?? []).map(i => [i.id, i.status]));
    const items = o.items ?? [];
    if (o.status === 'active' && items.some(i => i.status === 'pending' && !previous.has(i.id))) {
      add(o.shopId, 'order_new', 'prepare', 'Có món mới', `${o.tableName ?? 'Đơn hàng'} · Có món chờ pha chế.`);
    }
    if (o.status === 'active' && items.some(i => i.status === 'ready' && previous.has(i.id) && previous.get(i.id) !== 'ready')) {
      add(o.shopId, 'item_ready', 'serve', 'Món đã hoàn thành', `${o.tableName ?? 'Đơn hàng'} · Có món chờ phục vụ.`);
    }
    if (old && ((old.status !== 'cancelled' && o.status === 'cancelled') || items.some(i => i.status === 'cancelled' && previous.has(i.id) && previous.get(i.id) !== 'cancelled'))) {
      add(o.shopId, 'order_cancelled', 'prepare', 'Món hoặc đơn đã hủy', `${o.tableName ?? 'Đơn hàng'} · Kiểm tra danh sách bếp.`);
    }
  }
  const low = new Map();
  for (const i of rows(after, 'ingredients')) {
    const old = oldStock.get(key(i));
    if (old && Number(old.stock) > Number(old.threshold) && Number(i.stock) <= Number(i.threshold)) {
      low.set(i.shopId, (low.get(i.shopId) ?? 0) + 1);
    }
  }
  for (const [shopId, count] of low) {
    add(shopId, 'stock_low', 'stock', 'Cảnh báo tồn kho', `${count} nguyên liệu vừa chạm ngưỡng cảnh báo.`);
  }
  for (const invoice of rows(after, 'invoices')) {
    if (!oldInvoices.has(key(invoice))) {
      add(invoice.shopId, 'payment_paid', 'pay', 'Thanh toán thành công', `${invoice.number ?? 'Hóa đơn'} · Đã hoàn tất thanh toán.`);
    }
  }
  return events;
}

export function recipientTokens(state, event) {
  if (!rows(state, 'shops').some(s => s.id === event.shopId && s.active)) return [];
  const users = new Set(rows(state, 'users').filter(u => u.shopId === event.shopId && u.active && permissions[u.role]?.includes(event.permission)).map(u => u.id));
  return [...new Set(rows(state, 'pushDevices').filter(d => d.shopId === event.shopId && users.has(d.userId) && typeof d.token === 'string' && d.token).map(d => d.token))];
}

export async function sendBusinessPush(store, realtime, events, messagingFactory = async app => (await import('firebase-admin/messaging')).getMessaging(app)) {
  if (!realtime.app || !events.length) return;
  // Read current permissions and device bindings after commit, not client-supplied roles.
  const state = await store.read();
  const messaging = await messagingFactory(realtime.app);
  for (const event of events) {
    const tokens = recipientTokens(state, event);
    const category = ({ order_new: 'Bếp', item_ready: 'Phục vụ', order_cancelled: 'Bếp', stock_low: 'Kho', payment_paid: 'Thanh toán' })[event.type] ?? 'Nghiệp vụ';
    const payload = pushPayload({ ...event, title: `${category} — ${event.title}` });
    for (let offset = 0; offset < tokens.length; offset += 500) {
      const batch = tokens.slice(offset, offset + 500);
      try {
        const response = await messaging.sendEachForMulticast({
          tokens: batch,
          ...payload,
        });
        const invalid = batch.filter((_, n) => ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(response.responses[n]?.error?.code));
        if (invalid.length) await store.removeChatTokens(invalid);
        if (response.failureCount) console.warn('FCM nghiệp vụ: số thiết bị gửi lỗi:', response.failureCount);
      } catch (error) {
        // No retry here: an unknown send result must not duplicate a notification.
        console.warn('FCM nghiệp vụ gửi lỗi:', error.code ?? 'unknown');
      }
    }
  }
}

// Decorate the app's transaction boundary. Covers normal commands, inventory and
// nested payment drafts (SePay/MoMo/VNPay) only after the OUTER commit succeeds.
// Existing store methods keep their original receiver; chat push remains separate.
export function withBusinessPush(store, realtime, deliver = events => sendBusinessPush(store, realtime, events)) {
  return new Proxy(store, {
    get(target, prop) {
      if (prop === 'transact') return async (action, write = true) => {
        if (!realtime.app || !write) return target.transact(action, write);
        let events = [];
        const result = await target.transact(async state => {
          let before;
          try { before = pushSnapshot(state); } catch (_) {}
          const result = await action(state);
          if (before) {
            try { events = businessPushEvents(before, state); } catch (_) {
              console.warn('Không tạo được thông báo nghiệp vụ.');
            }
          }
          return result;
        }, write);
        if (events.length) void Promise.resolve().then(() => deliver(events)).catch(error => {
          console.warn('FCM nghiệp vụ chưa gửi được:', error.code ?? 'unknown');
        });
        return result;
      };
      const value = Reflect.get(target, prop, target);
      return typeof value === 'function' ? value.bind(target) : value;
    },
  });
}
