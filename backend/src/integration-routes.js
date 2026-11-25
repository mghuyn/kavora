import { rateLimit } from "express-rate-limit";
import { AppError, requirePermission } from "./security.js";
import { stateForUser } from "./tenancy.js";
import { report } from "./domain.js";
import { PaymentService } from "./payment-service.js";
import {
  NotificationService,
  queueNotification,
} from "./notification-service.js";
import { createVietQr, verifySepay } from "./integration-providers.js";
import {
  decryptCredential,
  liveBase,
  publicSource,
  savePaymentSource,
} from "./payment-source.js";

export function createIntegrationServices(store, env, fetcher = fetch) {
  return {
    store,
    env,
    fetcher,
    payments: new PaymentService(store, env),
    notifications: new NotificationService(store, env, fetcher),
  };
}

async function publish(services, realtime, shopId) {
  const state = await services.store.read();
  const shop = state.shops.find((s) => s.id === shopId);
  const targets = shop?.chainId
    ? state.shops.filter((s) => s.chainId === shop.chainId).map((s) => s.id)
    : [shopId];
  for (const target of targets) {
    realtime.notify(state.revision, target);
  }
  services.notifications.kick();
}

// Tuyến riêng cho webhook Test mode, không dùng JWT của nhân viên.
export function mountIntegrationWebhook(app, services, realtime) {
  const { env, payments, store } = services;
  app.post(
    "/webhooks/sepay-test",
    rateLimit({ windowMs: 60000, limit: 120 }),
    async (req, res) => {
      if (
        (env.STORAGE ?? "demo") !== "demo" ||
        env.PAYMENT_MODE !== "sepay_test"
      ) {
        throw new AppError(404, "Webhook Test mode chưa bật.");
      }
      if (
        !env.INTEGRATION_SHOP_ID ||
        !env.SEPAY_TEST_ACCOUNT_NO ||
        (env.SEPAY_WEBHOOK_SECRET ?? env.SEPAY_WEBHOOK_API_KEY ?? "").length <
          16
      ) {
        throw new AppError(503, "Chưa cấu hình webhook Test mode.");
      }
      verifySepay(req.headers, req.rawBody ?? Buffer.alloc(0), env);
      await payments.receiveTransfer(
        req.body ?? {},
        "sepay_test",
        env.INTEGRATION_SHOP_ID,
      );
      await publish(services, realtime, env.INTEGRATION_SHOP_ID);
      res.json({ success: true });
    },
  );
  app.post(
    "/webhooks/sepay/:shopId",
    rateLimit({ windowMs: 60000, limit: 120 }),
    async (req, res) => {
      if (env.STORAGE !== "sql" || env.PAYMENT_MODE !== "sepay_live") {
        throw new AppError(404, "Webhook nhận tiền thật chưa bật.");
      }
      liveBase(env);
      const shopId = req.params.shopId;
      if (!/^[A-Za-z0-9_-]{1,100}$/.test(shopId))
        throw new AppError(404, "Gian hàng không hợp lệ.");
      const state = await store.read();
      const source = state.paymentSettings.find((row) => row.shopId === shopId);
      if (
        !source?.credential ||
        !state.shops.some((shop) => shop.id === shopId && shop.active)
      ) {
        throw new AppError(404, "Gian hàng chưa cấu hình SePay.");
      }
      const secret = decryptCredential(source.credential, env);
      const credential =
        source.credentialType === "hmac"
          ? { SEPAY_WEBHOOK_SECRET: secret }
          : { SEPAY_WEBHOOK_API_KEY: secret };
      verifySepay(req.headers, req.rawBody ?? Buffer.alloc(0), credential);
      const outcome = await payments.receiveTransfer(
        req.body ?? {},
        "sepay_live",
        shopId,
      );
      await publish(services, realtime, shopId);
      res.json({ success: true, status: outcome.status });
    },
  );
}

export function mountIntegrationRoutes(app, services, realtime) {
  const { store, env, payments, notifications, fetcher } = services;
  const requireManager = (user) => requirePermission(user, "users");
  const configuredShop = (user) => {
    requireManager(user);
    if (!env.INTEGRATION_SHOP_ID || env.INTEGRATION_SHOP_ID !== user.shopId) {
      throw new AppError(
        403,
        "Gian hàng này chưa được gắn cấu hình dịch vụ ở backend.",
      );
    }
  };

  app.get("/api/payment-source", async (req, res) => {
    requireManager(req.user);
    const state = req.state;
    const row = state.paymentSettings.find(
      (item) => item.shopId === req.user.shopId,
    );
    res.json(publicSource(row, env));
  });
  app.post("/api/payment-source", async (req, res) => {
    const peer = req.socket.remoteAddress ?? "";
    if (
      req.body?.credential &&
      !req.secure &&
      !["127.0.0.1", "::1", "::ffff:127.0.0.1"].includes(peer)
    ) {
      throw new AppError(
        403,
        "Chỉ nhập khóa webhook qua HTTPS hoặc ngay trên máy chủ.",
      );
    }
    const source = await savePaymentSource(
      store,
      env,
      req.user,
      req.body ?? {},
    );
    await publish(services, realtime, req.user.shopId);
    res.json(source);
  });

  app.get("/api/integrations", async (req, res) => {
    requireManager(req.user);
    const state = req.state;
    const scoped = stateForUser(state, req.user);
    const supported = (env.STORAGE ?? "demo") === "demo";
    const live = env.STORAGE === "sql" && payments.mode === "sepay_live";
    const bound = env.INTEGRATION_SHOP_ID === req.user.shopId;
    const ready = (value) => bound && Boolean(value);
    const qrReady = ready(
      env.VIETQR_CLIENT_ID &&
        env.VIETQR_API_KEY &&
        env.VIETQR_BANK_BIN &&
        env.VIETQR_ACCOUNT_NO,
    );
    res.json({
      shopId: req.user.shopId,
      supported,
      paymentMode: payments.mode,
      notificationProvider: env.NOTIFICATION_PROVIDER ?? "demo",
      canPreviewVietQr: qrReady,
      services: [
        {
          name: "API vận hành chuỗi",
          status: supported ? "demo" : "disabled",
          detail:
            "Điều chuyển kho, công thức, thành viên/voucher, ca làm, phân quyền vùng và báo cáo. Mở mục Vận hành chuỗi.",
        },
        {
          name: "Ví, giao hàng và dịch vụ mô phỏng",
          status: supported ? "demo" : "disabled",
          detail:
            "Có luồng thử ví điện tử, đơn ngoài, tài xế, in cloud và hóa đơn điện tử. Chưa gọi đối tác thật.",
        },
        {
          name: "Thanh toán QR",
          status: live ? "configured" : supported ? "demo" : "disabled",
          detail: live
            ? "Phiên thanh toán lưu SQL. Chỉ đóng bill sau webhook SePay hợp lệ."
            : "Tạo phiên, đối soát số tiền, đóng hóa đơn và chống giao dịch lặp.",
        },
        {
          name: "VietQR",
          status: qrReady ? "configured" : "missing_config",
          detail:
            "Đã có code gọi API tạo QR. Cấu hình đủ chưa có nghĩa là đã kết nối thành công.",
        },
        {
          name: "SePay",
          status: live
            ? "configured"
            : supported && bound && payments.mode === "sepay_test"
              ? "test"
              : "missing_config",
          detail: live
            ? "Chế độ Live yêu cầu gian hàng liên kết tài khoản với SePay và webhook HTTPS."
            : "Nhận webhook Test mode có xác thực. Chưa bật nhận tiền thật.",
        },
        {
          name: "Telegram Bot",
          status: ready(env.TELEGRAM_BOT_TOKEN && env.TELEGRAM_CHAT_ID)
            ? "configured"
            : "missing_config",
          detail: "Thông báo đơn mới, hủy món, thanh toán và báo cáo ngày.",
        },
        {
          name: "Google Chat",
          status: ready(env.GOOGLE_CHAT_WEBHOOK_URL)
            ? "configured"
            : "missing_config",
          detail: "Gửi thông báo nội bộ qua incoming webhook.",
        },
      ],
      payments: scoped.paymentIntents
        .slice(-20)
        .reverse()
        .map((row) => payments.publicPayment(state, row)),
      events: scoped.paymentEvents
        .slice(-20)
        .reverse()
        .map((row) => ({
          id: row.id,
          status: row.status,
          message: row.message,
          amount: row.payload.transferAmount,
          createdAt: row.createdAt,
        })),
      notifications: scoped.notifications
        .slice(-20)
        .reverse()
        .map(({ source, shopId, ...row }) => row),
    });
  });

  app.post("/api/payments", async (req, res) => {
    const result = await payments.create(
      req.user,
      req.body ?? {},
      req.headers["idempotency-key"],
    );
    await publish(services, realtime, req.user.shopId);
    res.status(201).json(result);
  });
  app.get("/api/payments/order/:orderId/current", async (req, res) => {
    res.json({
      payment: await payments.current(req.user, req.params.orderId, req.state),
    });
  });
  app.get("/api/payments/:id", async (req, res) =>
    res.json(await payments.get(req.user, req.params.id, req.state)),
  );
  app.post("/api/payments/:id/cancel", async (req, res) => {
    const result = await payments.cancel(req.user, req.params.id);
    await publish(services, realtime, req.user.shopId);
    res.json(result);
  });
  app.post("/api/payments/:id/simulate", async (req, res) => {
    const result = await payments.simulate(
      req.user,
      req.params.id,
      req.body?.scenario,
      req.headers["idempotency-key"],
    );
    await publish(services, realtime, req.user.shopId);
    res.json(result);
  });

  app.post("/api/integrations/vietqr/preview", async (req, res) => {
    configuredShop(req.user);
    // QR mẫu chỉ để kiểm tra kết nối; không dùng để xác nhận một hóa đơn.
    res.json(await createVietQr(env, 1000, "KAVORA TEST", fetcher));
  });

  async function enqueue(req, message) {
    requireManager(req.user);
    payments.requireDemo();
    const key = req.headers["idempotency-key"];
    if (typeof key !== "string" || !/^[A-Za-z0-9_-]{16,100}$/.test(key)) {
      throw new AppError(422, "Thiếu mã yêu cầu gửi thông báo.");
    }
    const result = await store.transact((state) =>
      queueNotification(
        state,
        req.user.shopId,
        `manual:${req.user.id}:${key}`,
        message,
      ),
    );
    notifications.kick();
    return result;
  }
  app.post("/api/integrations/notifications/test", async (req, res) => {
    requireManager(req.user);
    const scoped = stateForUser(req.state, req.user);
    res
      .status(202)
      .json(
        await enqueue(
          req,
          `${scoped.shops[0].name}\nKAVORA: tin kiểm tra kết nối thông báo.`,
        ),
      );
  });
  app.post("/api/integrations/summary", async (req, res) => {
    requireManager(req.user);
    const scoped = stateForUser(req.state, req.user);
    const date = String(req.body?.date ?? "");
    const data = report(scoped, date, date);
    const message =
      `${scoped.shops[0].name}\nTổng kết ngày ${date}\n` +
      `${data.count} hóa đơn · ${data.quantity} phần\nDoanh thu: ${data.revenue.toLocaleString("vi-VN")} đ\n` +
      `Bán chạy: ${data.top[0]?.name ?? "Chưa có"}`;
    res.status(202).json(await enqueue(req, message));
  });
  app.post("/api/integrations/notifications/:id/retry", async (req, res) => {
    requireManager(req.user);
    payments.requireDemo();
    await store.transact((state) => {
      const row = state.notifications.find(
        (item) => item.id === req.params.id && item.shopId === req.user.shopId,
      );
      if (!row) throw new AppError(404, "Không tìm thấy thông báo.");
      if (row.status !== "failed")
        throw new AppError(409, "Chỉ thử lại thông báo báo lỗi.");
      row.status = "pending";
    });
    notifications.kick();
    res.json({ queued: true });
  });
}
