import { randomUUID } from "node:crypto";
import { AppError } from "./security.js";
import { sendGoogleChat, sendTelegram } from "./integration-providers.js";

export function queueNotification(state, shopId, source, message) {
  if (!state.integrationDemo) return null;
  const old = state.notifications.find(
    (row) => row.shopId === shopId && row.source === source,
  );
  if (old) {
    if (old.message !== message)
      throw new AppError(409, "Mã gửi tin đã dùng cho nội dung khác.");
    return old;
  }
  const row = {
    id: randomUUID(),
    shopId,
    source,
    message,
    status: "pending",
    channel: "demo",
    attempts: 0,
    createdAt: new Date().toISOString(),
    error: null,
  };
  state.notifications.push(row);
  return row;
}

// Đưa tin vào hàng đợi cùng transaction; lỗi gửi tin không hủy hóa đơn.
export function queueBusinessNotification(
  state,
  user,
  command,
  body,
  result,
  key,
) {
  const shopName = state.shops[0]?.name ?? "KAVORA";
  let detail;
  if (command === "order.create" || command === "order.add") {
    const lines =
      command === "order.add"
        ? result.items.slice(-body.items.length)
        : result.items;
    detail =
      `${command === "order.create" ? "Đơn mới" : "Thêm món"} · ${result.tableName}\n` +
      lines
        .filter((item) => item.status !== "cancelled")
        .map((item) => `${item.quantity} × ${item.name}`)
        .join("\n");
  } else if (
    command === "order.cancel" ||
    (command === "item.status" && body.status === "cancelled")
  ) {
    detail = `Hủy ${command === "order.cancel" ? "đơn" : "món"} · ${result.tableName}\nLý do: ${body.reason}`;
  } else if (command === "order.pay") {
    detail =
      `Đã thanh toán ${result.number} · ${result.tableName}\n` +
      `Tổng thu: ${result.total.toLocaleString("vi-VN")} đ\nThu ngân: ${user.name}`;
  }
  if (detail)
    queueNotification(
      state,
      user.shopId,
      `${user.id}:${key}`,
      `${shopName}\n${detail}`,
    );
}

export class NotificationService {
  constructor(store, env, fetcher = fetch) {
    this.store = store;
    this.env = env;
    this.fetcher = fetcher;
    this.running = null;
    this.requested = false;
  }

  kick() {
    // Chạy sau khi giao dịch bán hàng đã commit, không giữ màn hình POS chờ mạng.
    void this.flush().catch(() => {});
  }

  flush() {
    this.requested = true;
    if (this.running) return this.running;
    this.running = (async () => {
      do {
        this.requested = false;
        await this.drain();
      } while (this.requested);
    })().finally(() => {
      this.running = null;
      if (this.requested) this.kick();
    });
    return this.running;
  }

  async drain() {
    // SQL does not persist this legacy demo queue. FCM is a separate service.
    if (this.store.supportsNotificationQueue === false) return;
    while (true) {
      const job = await this.store.transact((state) => {
        const row = state.notifications?.find(
          (item) => item.status === "pending",
        );
        if (!row) return null;
        row.status = "sending";
        row.attempts++;
        return structuredClone(row);
      });
      if (!job) return;
      const channel = this.env.NOTIFICATION_PROVIDER ?? "demo";
      let status = "demo",
        providerId = null,
        error = null;
      try {
        if (channel !== "demo") {
          if (this.env.INTEGRATION_SHOP_ID !== job.shopId) {
            throw new AppError(
              403,
              "Gian hàng này chưa được gắn với kênh thông báo.",
            );
          }
          if (channel === "telegram")
            providerId = await sendTelegram(
              this.env,
              job.message,
              this.fetcher,
            );
          else if (channel === "google_chat")
            providerId = await sendGoogleChat(
              this.env,
              job.message,
              this.fetcher,
            );
          else throw new AppError(422, "Kênh thông báo không hợp lệ.");
          status = "sent";
        }
      } catch (e) {
        status = "failed";
        error =
          e instanceof AppError
            ? e.message
            : "Chưa biết kết quả gửi tin. Kiểm tra nhóm trước khi thử lại.";
      }
      await this.store.transact((state) => {
        const row = state.notifications.find((item) => item.id === job.id);
        Object.assign(row, {
          channel,
          status,
          providerId,
          error,
          updatedAt: new Date().toISOString(),
        });
      });
    }
  }
}
