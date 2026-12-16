import { EventEmitter } from "node:events";

export class Realtime extends EventEmitter {
  constructor(store, env = process.env) {
    super();

    this.store = store;
    this.env = env;
    this.requestedFirebase = env.FIREBASE_ENABLED === "true";
    // A second independent SQL install may share chat/FCM, but must not
    // overwrite the primary shop's business snapshots on Firebase.
    this.businessSync = env.FIREBASE_BUSINESS_SYNC !== "false";

    this.mode = this.requestedFirebase ? "firebase_starting" : "local";

    this.lastError = null;
    this.lastPublished = 0;
    this.busy = false;
    this.flushAgain = false;
    this.needsSnapshot = false;
    this.timer = null;
    this.app = null;
    this.ref = null;
  }

  async start() {
    if (this.requestedFirebase) {
      await this.startFirebase();
    }

    if (!this.requestedFirebase) {
      this.mode = "local";
    }

    // notify() đã flush ngay sau mọi thay đổi. Chỉ retry nền khi lần đồng bộ
    // trước thực sự lỗi; không đọc toàn bộ SQL đều đặn khi hệ thống đang yên.
    this.timer = setInterval(() => {
      const retryable = this.lastError && (!this.requestedFirebase || this.ref);
      if (retryable) void this.flush();
    }, 15000);
    this.timer.unref();

    await this.flush();
  }

  async startFirebase() {
    if (!this.env.FIREBASE_DATABASE_URL) {
      this.mode = "firebase_error";
      this.lastError = "Thiếu FIREBASE_DATABASE_URL trong file .env.";
      return;
    }

    if (!this.env.GOOGLE_APPLICATION_CREDENTIALS) {
      this.mode = "firebase_error";
      this.lastError =
        "Thiếu GOOGLE_APPLICATION_CREDENTIALS trỏ đến JSON service account.";
      return;
    }

    try {
      const { initializeApp, applicationDefault } = await import(
        "firebase-admin/app"
      );
      const { getDatabase } = await import("firebase-admin/database");

      this.app = initializeApp({
        credential: applicationDefault(),
        databaseURL: this.env.FIREBASE_DATABASE_URL,
      });

      this.ref = getDatabase(this.app).ref("shops");

      const changed = (snapshot) => {
        const revision = snapshot.child("live/revision").val();

        if (Number.isSafeInteger(revision)) {
          this.emitChange(revision, snapshot.key);
        }
      };

      const failed = () => {
        this.lastError = "Firebase listener gặp lỗi.";
      };

      if (this.businessSync) {
        this.ref.on("child_added", changed, failed);
        this.ref.on("child_changed", changed, failed);
      }

      this.needsSnapshot = this.businessSync;
      this.mode = "firebase";
      this.lastError = null;
    } catch (error) {
      this.mode = "firebase_error";
      this.lastError =
        "Không khởi tạo được Firebase. Kiểm tra URL và service account.";

      console.error("Firebase Realtime không sẵn sàng:", error.message);
    }
  }

  emitChange(revision, shopId) {
    this.emit("change", revision);

    if (shopId) {
      this.emit(`change:${shopId}`, revision);
    }
  }

  notify(revision, shopId) {
    this.emitChange(revision, shopId);
    void this.flush();
  }

  async flush() {
    if (this.busy) {
      this.flushAgain = true;
      return;
    }

    this.busy = true;

    try {
      const state = await this.store.read();
      const pending = (state.outbox ?? []).filter((row) => !row.published);

      if (!pending.length && !this.needsSnapshot) {
        // Không còn việc cần đồng bộ: xóa lỗi tạm thời cũ nếu backend realtime
        // hiện đã hoạt động. Lỗi cấu hình Firebase (không có ref) vẫn được giữ.
        if (!this.requestedFirebase || this.ref) this.lastError = null;
        return;
      }

      // Firebase được bật nhưng lỗi cấu hình:
      // giữ outbox để có thể đồng bộ bù sau khi sửa .env.
      if (this.requestedFirebase && this.businessSync && !this.ref) return;

      if (this.ref && this.businessSync) {
        const shopIds = new Set(
          pending.map((row) => row.shopId).filter(Boolean),
        );

        if (this.needsSnapshot) {
          for (const shop of state.shops ?? []) shopIds.add(shop.id);
        }

        for (const shopId of shopIds) {
          const orders = Object.fromEntries(
            state.orders
              .filter(
                (order) => order.shopId === shopId && order.status === "active",
              )
              .map((order) => [
                order.id,
                {
                  id: order.id,
                  tableId: order.tableId,
                  tableName: order.tableName,
                  version: order.version,
                  createdAt: order.createdAt,
                  items: Object.fromEntries(
                    order.items.map((item) => [
                      item.id,
                      {
                        id: item.id,
                        name: item.name,
                        quantity: item.quantity,
                        note: item.note,
                        status: item.status,
                      },
                    ]),
                  ),
                },
              ]),
          );

          const tables = Object.fromEntries(
            state.tables
              .filter((table) => table.shopId === shopId && table.active)
              .map((table) => [
                table.id,
                {
                  id: table.id,
                  name: table.name,
                  area: table.area,
                  status: table.status,
                },
              ]),
          );

          const chat = Object.fromEntries(
            (state.chatMessages ?? [])
              .filter((message) => message.shopId === shopId)
              .slice(-50)
              .map(({ id, senderName, body, createdAt }) => [
                id,
                { senderName, body, createdAt },
              ]),
          );

          await this.ref.child(`${shopId}/live`).set({
            revision: state.revision,
            updatedAt: new Date().toISOString(),
            orders,
            tables,
            chat,
          });
        }
      }

      const ids = new Set(pending.map((row) => row.id));

      // A startup snapshot with no pending outbox needs no SQL write transaction.
      if (ids.size) {
        await this.store.transact((state) => {
          for (const row of state.outbox ?? []) {
            if (ids.has(row.id)) {
              row.published = true;
            }
          }
        });
      }

      this.needsSnapshot = false;
      this.lastPublished = state.revision;

      if (!this.requestedFirebase || this.ref) this.lastError = null;
    } catch (error) {
      this.lastError = "Đồng bộ đang lỗi; hệ thống sẽ thử lại.";
      console.error("Không đồng bộ được realtime:", error.message);
    } finally {
      this.busy = false;
      if (this.flushAgain) {
        this.flushAgain = false;
        // Một thay đổi có thể đến khi lần ghi trước đang chờ Firebase.
        await this.flush();
      }
    }
  }

  async stop() {
    clearInterval(this.timer);

    if (this.ref) {
      this.ref.off();
    }

    if (this.app) {
      const { deleteApp } = await import("firebase-admin/app");
      await deleteApp(this.app);
    }
  }
}
