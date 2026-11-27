import { randomUUID } from "node:crypto";
import { pushPayload } from "./push-payload.js";
import { AppError, requirePermission } from "./security.js";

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

async function sendChatPush(store, realtime, message) {
  if (!realtime.app) return;
  try {
    const tokens = await store.chatPushTokens(message.shopId, message.userId);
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
    if (invalid.length) await store.removeChatTokens(invalid);
  } catch (error) {
    // Push lỗi không được làm mất tin nhắn đã lưu trong SQL.
    console.error("Không gửi được thông báo chat:", error);
  }
}

// Mỗi gian hàng có một nhóm nội bộ riêng. Tin được lưu SQL, không mất sau refresh.
export function mountChatRoutes(app, store, realtime) {
  app.get("/api/chat/messages", async (req, res) => {
    requirePermission(req.user, "chat");
    const page = await store.listChatMessages(req.user.shopId, {
      cursor: decodeCursor(req.query.before),
      limit: pageSize(req.query.limit),
    });
    const oldest = page.messages[0];
    res.json({
      messages: page.messages,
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
    const saved = await store.appendChatMessage(message, randomUUID());
    realtime.notify(saved.revision, message.shopId);
    res.status(201).json(message);
    void sendChatPush(store, realtime, message);
  });

  app.post("/api/chat/device", async (req, res) => {
    requirePermission(req.user, "chat");
    const token = req.body?.token;
    if (typeof token !== "string" || token.length < 30 || token.length > 512) {
      throw new AppError(422, "Mã thiết bị không hợp lệ.");
    }
    await store.saveChatDevice({
      id: randomUUID(),
      shopId: req.user.shopId,
      userId: req.user.id,
      token,
      updatedAt: new Date().toISOString(),
    });
    res.json({ ok: true });
  });

  app.delete("/api/chat/device", async (req, res) => {
    requirePermission(req.user, "chat");
    const token = req.body?.token;
    if (typeof token !== "string" || token.length < 30 || token.length > 512) {
      throw new AppError(422, "Mã thiết bị không hợp lệ.");
    }
    await store.removeChatDevice(req.user.id, token);
    res.json({ ok: true });
  });
}
