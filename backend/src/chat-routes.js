import { randomUUID } from "node:crypto";
import { pushPayload } from "./push-payload.js";
import { AppError, requirePermission } from "./security.js";
import { cloudChatFor, parseChatRooms } from "./chat-cloud-store.js";

function pageSize(value) {
  const size = Number(value ?? 40);
  return Number.isInteger(size) ? Math.min(Math.max(size, 10), 80) : 40;
}

function decodeCursor(value) {
  if (value == null || value === "") return null;
  try {
    const [createdAt, id] = JSON.parse(
      Buffer.from(value, "base64url").toString("utf8"),
    );
    if (
      typeof createdAt !== "string" ||
      !Number.isFinite(Date.parse(createdAt)) ||
      typeof id !== "string" ||
      !id
    )
      throw new Error();
    return { createdAt, id };
  } catch {
    throw new AppError(422, "Mốc tải tin nhắn không hợp lệ.");
  }
}

function encodeCursor(message) {
  return Buffer.from(JSON.stringify([message.createdAt, message.id])).toString(
    "base64url",
  );
}

async function sendChatPush(store, realtime, message, cloud = null) {
  if (!realtime.app) return;
  try {
    const tokens = cloud
      ? await cloud.chatPushTokens(message.shopId, message.userId, await store.read())
      : await store.chatPushTokens(message.shopId, message.userId);
    if (!tokens.length) return;
    const { getMessaging } = await import("firebase-admin/messaging");
    const invalid = [];

    for (let start = 0; start < tokens.length; start += 500) {
      const batch = tokens.slice(start, start + 500);
      const response = await getMessaging(realtime.app).sendEachForMulticast({
        tokens: batch,
        ...pushPayload({ type: "shop_chat", shopId: message.shopId,
          title: `Chat — ${message.senderName}`, body: message.body, eventId: message.id }),
      });
      response.responses.forEach((result, index) => {
        const code = result.error?.code;
        if (
          [
            "messaging/registration-token-not-registered",
            "messaging/invalid-registration-token",
          ].includes(code)
        ) {
          invalid.push(batch[index]);
        }
      });
    }
    if (invalid.length) {
      await store.removeChatTokens(invalid);
      if (cloud) await cloud.removeChatTokens(message.shopId, invalid);
    }
  } catch (error) {
    // Push lỗi không được làm mất tin nhắn đã lưu.
    console.error("Không gửi được thông báo chat:", error);
  }
}

// Chat cloud is opt-in per shop. Business storage and SSE are unchanged.
export function mountChatRoutes(app, store, realtime, env = realtime.env ?? process.env) {
  const rooms = parseChatRooms(env.CHAT_SHARED_ROOMS_JSON);
  const imports = new Map();
  const cloudFor = shopId => cloudChatFor(realtime, rooms, shopId);
  async function readyCloud(shopId) {
    const cloud = cloudFor(shopId);
    if (!cloud || env.CHAT_IMPORT_SQL_HISTORY !== 'true') return cloud;
    if (!imports.has(shopId)) {
      imports.set(shopId, cloud.importSqlHistory(store, shopId).then(count => {
        console.log(`Chat Firebase: đã chuyển ${count} tin SQL của ${shopId}.`);
      }).catch(error => { imports.delete(shopId); throw error; }));
    }
    await imports.get(shopId);
    return cloud;
  }

  app.get("/api/chat/messages", async (req, res) => {
    requirePermission(req.user, "chat");
    const cloud = await readyCloud(req.user.shopId);
    const page = await (cloud ?? store).listChatMessages(req.user.shopId, {
      cursor: decodeCursor(req.query.before),
      limit: pageSize(req.query.limit),
    });
    const oldest = page.messages[0];
    res.json({
      messages: page.messages,
      chatMode: cloud ? "firebase" : "local",
      hasMore: page.hasMore,
      nextCursor: oldest ? encodeCursor(oldest) : null,
      serverTime: new Date().toISOString(),
    });
  });

  app.post("/api/chat/messages", async (req, res) => {
    requirePermission(req.user, "chat");
    const body = req.body?.body;
    if (typeof body !== "string" || !body.trim() || body.trim().length > 1000) {
      throw new AppError(422, "Tin nhắn cần từ 1 đến 1000 ký tự.");
    }
    const message = {
      id: randomUUID(),
      shopId: req.user.shopId,
      userId: req.user.id,
      senderName: req.user.name,
      body: body.trim(),
      createdAt: new Date().toISOString(),
    };
    const cloud = await readyCloud(message.shopId);
    if (cloud) {
      await cloud.appendChatMessage(message);
      // Dedicated chat SSE: do not modify the SQL business revision/outbox.
    } else {
      const saved = await store.appendChatMessage(message, randomUUID());
      realtime.notify(saved.revision, message.shopId);
    }
    res.status(201).json(message);
    void sendChatPush(store, realtime, message, cloud);
  });

  app.get("/api/chat/events", async (req, res) => {
    requirePermission(req.user, "chat");
    const cloud = await readyCloud(req.user.shopId);
    if (!cloud) return res.status(204).end();
    res.set({"Content-Type": "text/event-stream", "Cache-Control": "no-cache", Connection: "keep-alive", "X-Accel-Buffering": "no"});
    res.flushHeaders();
    let closed = false, unsubscribe = () => {}, revision = 0;
    // Short-lived stream: reconnect through the normal authenticated API.
    // Every message fetch also revalidates permissions; SSE carries no content.
    const timer = setInterval(() => { if (!closed) res.write(": heartbeat\n\n"); }, 15000);
    const expiry = setTimeout(() => res.end(), 60000);
    const cleanup = () => {
      if (closed) return;
      closed = true;
      clearInterval(timer);
      clearTimeout(expiry);
      unsubscribe();
    };
    res.once("close", cleanup);
    try {
      unsubscribe = cloud.subscribe(req.user.shopId, () => {
        if (!closed) res.write(`data: ${JSON.stringify({revision: ++revision})}\n\n`);
      }, () => res.end());
      if (closed) unsubscribe();
    } catch { res.end(); cleanup(); }
  });

  app.post("/api/chat/device", async (req, res) => {
    requirePermission(req.user, "chat");
    const token = req.body?.token;
    if (typeof token !== "string" || token.length < 30 || token.length > 512) {
      throw new AppError(422, "Mã thiết bị không hợp lệ.");
    }
    const device = {
      id: randomUUID(),
      shopId: req.user.shopId,
      userId: req.user.id,
      token,
      updatedAt: new Date().toISOString(),
    };
    await store.saveChatDevice(device); // Business FCM still reads SQL.
    const cloud = cloudFor(req.user.shopId);
    if (cloud) await cloud.saveChatDevice(device);
    res.json({ ok: true });
  });

  app.delete("/api/chat/device", async (req, res) => {
    requirePermission(req.user, "chat");
    const token = req.body?.token;
    if (typeof token !== "string" || token.length < 30 || token.length > 512) {
      throw new AppError(422, "Mã thiết bị không hợp lệ.");
    }
    await store.removeChatDevice(req.user.id, token);
    const cloud = cloudFor(req.user.shopId);
    if (cloud) await cloud.removeChatDevice(req.user.shopId, req.user.id, token);
    res.json({ ok: true });
  });
}
