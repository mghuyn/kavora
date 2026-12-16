import { withBusinessPush } from "./business-push.js";
import { voucherQuote } from "./loyalty-service.js";
import { mountChatRoutes } from "./chat-routes.js";
import { GatewayService } from "./gateway-service.js";
import { mountOperationsRoutes } from "./operations-routes.js";
import express from "express";
import helmet from "helmet";
import cors from "cors";
import { rateLimit } from "express-rate-limit";
import { randomUUID } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import {
  AppError,
  checkPassword,
  signToken,
  signShopToken,
  verifyShopToken,
  verifyUserToken,
  publicUser,
  requirePermission,
} from "./security.js";
import { execute, view, report, cashbook, subtotal, number } from "./domain.js";
import {
  loginShop,
  publicShop,
  registerShop,
  updateShop,
  shopImagePrefix,
} from "./onboarding.js";
import { stateForUser } from "./tenancy.js";
import {
  createIntegrationServices,
  mountIntegrationRoutes,
  mountIntegrationWebhook,
} from "./integration-routes.js";
export function createApp(store, realtime, env = process.env, fetcher = fetch) {
  store = withBusinessPush(store, realtime);
  const secret = env.JWT_SECRET;
  if (!secret || secret.length < 32)
    throw Error("JWT_SECRET cần ít nhất 32 ký tự.");
  const app = express();
  // Cloudflare Tunnel chuyển tiếp request từ loopback và thêm X-Forwarded-For.
  // Tin proxy gần nhất để rate-limit nhận đúng IP từ SePay.
  app.set("trust proxy", 1);
  app.disable("x-powered-by");
  app.use(helmet());
  const uploadDir = resolve(env.UPLOAD_DIR ?? "uploads");
  app.use(
    "/media",
    (_req, res, next) => {
      res.set("Cross-Origin-Resource-Policy", "cross-origin");
      next();
    },
    express.static(uploadDir, { fallthrough: false }),
  );
  const origins = (env.CORS_ORIGINS ?? "http://localhost:8080").split(",");
  app.use(
    cors({
      origin(origin, cb) {
        cb(null, !origin || origins.includes(origin));
      },
    }),
  );
  // Base64 lớn hơn tệp gốc khoảng một phần ba. Chỉ tuyến ảnh được nới giới hạn.
  app.use("/api/uploads/images", express.json({ limit: "28mb" }));
  app.use(
    express.json({
      limit: "128kb",
      verify(req, _res, buffer) {
        if (
          /^\/webhooks\/sepay(?:-test|\/[A-Za-z0-9_-]{1,100})$/.test(
            req.originalUrl.split("?")[0],
          )
        ) {
          req.rawBody = buffer;
        }
      },
    }),
  );
  const integrations = createIntegrationServices(store, env, fetcher);
  const gateways = new GatewayService(store, env, fetcher);
  app.locals.integrations = integrations;
  mountIntegrationWebhook(app, integrations, realtime);
  app.post(
    "/webhooks/momo",
    rateLimit({ windowMs: 60000, limit: 120 }),
    async (req, res) => {
      const result = await gateways.receive("momo", req.body);
      if (result.status === "paid") {
        realtime.notify(
          (await store.read()).revision,
          env.PAYMENT_PARTNER_SHOP_ID,
        );
      }
      res.status(result.code === "01" ? 404 : 204).end();
    },
  );
  app.get(
    "/webhooks/vnpay",
    rateLimit({ windowMs: 60000, limit: 120 }),
    async (req, res) => {
      try {
        const result = await gateways.receive("vnpay", req.query);
        if (result.status === "paid") {
          realtime.notify(
            (await store.read()).revision,
            env.PAYMENT_PARTNER_SHOP_ID,
          );
        }
        res.json({ RspCode: result.code, Message: result.status });
      } catch (error) {
        if (error instanceof AppError && error.status === 403) {
          res.json({ RspCode: "97", Message: "Invalid signature" });
          return;
        }
        throw error;
      }
    },
  );
  app.get("/payment-return/:provider", (req, res) => {
    if (!["momo", "vnpay"].includes(req.params.provider))
      throw new AppError(404, "Không có trang này.");
    res
      .type("html")
      .send(
        '<!doctype html><meta charset="utf-8"><title>KAVORA</title>' +
          "<p>Đã nhận chuyển hướng thanh toán. Hãy quay lại KAVORA để xem kết quả do máy chủ xác nhận.</p>",
      );
  });
  app.get("/health", (_req, res) =>
    res.json({
      ok: true,
      storage: env.STORAGE ?? "demo",
      realtime: realtime.mode,
      syncError: realtime.lastError,
      lastPublished: realtime.lastPublished,
    }),
  );
  const authLimit = rateLimit({
    windowMs: 60000,
    limit: 10,
    standardHeaders: true,
    legacyHeaders: false,
  });
  app.get("/api/auth/status", (_req, res) => {
    res.json({ canRegister: true, multiShop: true });
  });
  app.post("/api/auth/register-shop", authLimit, async (req, res) => {
    const { shop } = await registerShop(store, req.body);
    const current = (await store.read()).shops.find(
      (item) => item.id === shop.id,
    );
    res.status(201).json({
      shop: publicShop(current),
      shopToken: signShopToken(current, secret),
    });
  });
  app.post("/api/auth/shop", authLimit, async (req, res) => {
    const shop = await loginShop(store, req.body);
    res.json({
      shop: publicShop(shop),
      shopToken: signShopToken(shop, secret),
    });
  });
  app.post(
    "/api/auth/login",
    rateLimit({
      windowMs: 60000,
      limit: 15,
      standardHeaders: true,
      legacyHeaders: false,
    }),
    async (req, res) => {
      const { shopToken, username, password } = req.body ?? {};
      if (
        typeof shopToken !== "string" ||
        typeof username !== "string" ||
        typeof password !== "string" ||
        password.length > 128
      )
        throw new AppError(422, "Nhập tên đăng nhập và mật khẩu.");
      const claims = verifyShopToken(shopToken, secret);
      const state = await store.read();
      const shop = state.shops.find((item) => item.id === claims.sub);
      if (!shop?.active || (shop.tokenVersion ?? 0) !== claims.ver) {
        throw new AppError(
          401,
          "Phiên gian hàng đã hết hạn. Hãy đăng nhập lại gian hàng.",
        );
      }
      const user = state.users.find(
        (item) =>
          item.shopId === shop.id &&
          item.username === username.trim().toLowerCase(),
      );
      if (!user?.active || !checkPassword(password, user.passwordHash))
        throw new AppError(401, "Sai tài khoản hoặc mật khẩu.");
      res.json({ token: signToken(user, secret), user: publicUser(user) });
    },
  );
  app.post("/api/auth/admin-login", authLimit, async (req, res) => {
    const { username, password } = req.body ?? {};
    if (typeof username !== "string" || typeof password !== "string") {
      throw new AppError(422, "Nhập tài khoản quản trị và mật khẩu.");
    }
    const state = await store.read();
    const user = state.users.find(
      (item) =>
        item.role === "admin" &&
        item.username === username.trim().toLowerCase(),
    );
    if (!user?.active || !checkPassword(password, user.passwordHash)) {
      throw new AppError(401, "Sai tài khoản quản trị hoặc mật khẩu.");
    }
    res.json({ token: signToken(user, secret), user: publicUser(user) });
  });
  async function authenticate(req, _res, next) {
    try {
      const raw = req.headers.authorization;
      if (!raw?.startsWith("Bearer "))
        throw new AppError(401, "Cần đăng nhập.");

     const claims = verifyUserToken(raw.slice(7), secret);
      const state = await store.read();
      const user = state.users.find((item) => item.id === claims.sub);

      if (!user?.active || user.tokenVersion !== claims.ver) {
        throw new AppError(401, "Phiên đăng nhập bị thu hồi.");
      }

      // Check the shop on the same fresh snapshot used to authenticate the user.
      // Logout must remain possible even if the shop has been suspended.
      if (user.role !== "admin" && req.path !== "/auth/logout") {
        const shop = state.shops.find((item) => item.id === user.shopId);
        if (!shop?.active) {
          throw new AppError(403, "Gian hàng không tồn tại hoặc đang bị khóa.");
        }
      }
      req.user = user;
      req.state = state;
      next();
    } catch (error) {
      next(error);
    }
  }
  app.use("/api", authenticate);
  app.post("/api/gateways/:provider", async (req, res) => {
    const result = await gateways.create(
      req.user,
      req.params.provider,
      req.body ?? {},
      req.headers["idempotency-key"],
      req.ip,
    );
    realtime.notify((await store.read()).revision, req.user.shopId);
    res.status(201).json(result);
  });
  app.get("/api/gateways/payment/:id", async (req, res) => {
    res.json(await gateways.get(req.user, req.params.id));
  });
  app.post("/api/gateways/payment/:id/cancel", async (req, res) => {
    const result = await gateways.cancel(req.user, req.params.id);
    realtime.notify((await store.read()).revision, req.user.shopId);
    res.json(result);
  });
  app.get("/api/gateways/order/:orderId/current", async (req, res) => {
    res.json({ payment: await gateways.current(req.user, req.params.orderId) });
  });
  mountChatRoutes(app, store, realtime, env);
  mountIntegrationRoutes(app, integrations, realtime);
  mountOperationsRoutes(app, store, realtime, integrations, env, fetcher);
  app.post("/api/uploads/images", async (req, res) => {
    const { scope, mimeType, data } = req.body ?? {};
    if (!["product", "ingredient", "shop"].includes(scope))
      throw new AppError(422, "Loại ảnh không hợp lệ.");
    if (scope === "shop") {
      const shop = (await store.read()).shops.find(s => s.id === req.user.shopId);
      if (!shop?.active || shop.ownerId !== req.user.id) throw new AppError(403, "Chỉ chủ gian hàng được tải ảnh thương hiệu.");
    } else {
      requirePermission(req.user, scope === "ingredient" ? "stock" : "catalog");
    }

    const extensions = {
      "image/jpeg": "jpg",
      "image/png": "png",
      "image/webp": "webp",
    };
    const extension = extensions[mimeType];
    if (
      !extension ||
      typeof data !== "string" ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(data)
    )
      throw new AppError(422, "Chỉ nhận ảnh JPG, PNG hoặc WEBP.");

    const bytes = Buffer.from(data, "base64");
    if (!bytes.length || bytes.length > 20 * 1024 * 1024)
      throw new AppError(422, "Ảnh tối đa 20 MB.");
    const signature =
      (mimeType === "image/jpeg" && bytes[0] === 0xff && bytes[1] === 0xd8) ||
      (mimeType === "image/png" &&
        bytes
          .subarray(0, 8)
          .equals(
            Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
          )) ||
      (mimeType === "image/webp" &&
        bytes.subarray(0, 4).toString() === "RIFF" &&
        bytes.subarray(8, 12).toString() === "WEBP");
    if (!signature)
      throw new AppError(422, "Nội dung tệp không phải ảnh hợp lệ.");

    await mkdir(uploadDir, { recursive: true });
    const fileName = `${scope === "shop" ? shopImagePrefix(req.user.shopId) : ""}${randomUUID()}.${extension}`;
    await writeFile(resolve(uploadDir, fileName), bytes, { flag: "wx" });
    res.status(201).json({ path: `/media/${fileName}` });
  });
  app.post("/api/shops/current", async (req, res) => {
    const shop = await updateShop(store, req.user, req.body);
    const updatedState = await store.read();
    const current = updatedState.shops.find(item => item.id === shop.id);
    realtime.notify(updatedState.revision, shop.id);
    res.json({
      shop,
      // Nếu chủ quán vừa đổi mật khẩu, token cũ đã bị thu hồi.
      // Trả token mới để thiết bị không bị văng khỏi gian hàng.
      shopToken: signShopToken(current, secret),
    });
  });
  app.get("/api/bootstrap", async (req, res) => {
    const s = req.state;
    if (req.user.role === "admin") {
      res.json({
        systemAdmin: true,
        revision: s.revision,
        user: publicUser(req.user),
        permissions: ["system_admin"],
      });
      return;
    }
    res.json({
      ...view(s, req.user),
      paymentMode: env.PAYMENT_MODE ?? "demo",
      gateways: {
        momo:
          env.PAYMENT_PARTNER_SHOP_ID === req.user.shopId &&
          Boolean(
            env.MOMO_PARTNER_CODE &&
              env.MOMO_ACCESS_KEY &&
              env.MOMO_SECRET_KEY &&
              env.PUBLIC_API_URL?.startsWith("https://"),
          ),
        vnpay:
          env.PAYMENT_PARTNER_SHOP_ID === req.user.shopId &&
          Boolean(
            env.VNPAY_TMN_CODE &&
              env.VNPAY_HASH_SECRET &&
              env.PUBLIC_API_URL?.startsWith("https://"),
          ),
      },
      sync: { mode: realtime.mode, error: realtime.lastError },
    });
  });
  // Trang này chỉ tổng hợp tình trạng hệ thống; không trả về dữ liệu bán hàng.
  app.get("/api/admin/overview", async (req, res) => {
    requirePermission(req.user, "system_admin");
    const s = req.state;
    res.json({
      storage: env.STORAGE ?? "demo",
      realtime: {
        mode: realtime.mode,
        error: realtime.lastError,
        lastPublished: realtime.lastPublished,
      },
      shops: s.shops.map((shop) => {
        const owner = s.users.find((user) => user.id === shop.ownerId);
        const staff = s.users.filter(
          (user) => user.id !== shop.ownerId && user.role !== "admin",
        );
        return {
          id: shop.id,
          code: shop.code,
          name: shop.name,
          type: shop.type,
          active: shop.active,
          ownerName: owner?.name ?? "Chưa có chủ gian hàng",
          staffCount: staff.filter((user) => user.shopId === shop.id).length,
          createdAt: shop.createdAt,
        };
      }),
      accountCount: s.users.filter((user) => user.role !== "admin").length,
      platformAdminCount: s.users.filter(
        (user) => user.role === "admin" && user.active,
      ).length,
    });
  });
  app.post("/api/admin/shops/:id/status", async (req, res) => {
    requirePermission(req.user, "system_admin");
    if (typeof req.body?.active !== "boolean") {
      throw new AppError(422, "Trạng thái gian hàng không hợp lệ.");
    }
    const result = await store.transact((state) => {
      const shop = state.shops.find((item) => item.id === req.params.id);
      if (!shop) throw new AppError(404, "Gian hàng không tồn tại.");
      shop.active = req.body.active;
      shop.tokenVersion = (shop.tokenVersion ?? 0) + 1;
      for (const user of state.users) {
        if (user.shopId === shop.id) {
          user.tokenVersion = (user.tokenVersion ?? 0) + 1;
        }
      }
      state.revision++;
      state.outbox.push({
        id: randomUUID(),
        shopId: shop.id,
        revision: state.revision,
        createdAt: new Date().toISOString(),
        published: false,
      });
      return publicShop(shop);
    });
    realtime.notify((await store.read()).revision, result.id);
    res.json(result);
  });
  app.get("/api/database-review", async (req, res) => {
    requirePermission(req.user, "report");
    const state = req.state;
    const shop = state.shops.find((item) => item.id === req.user.shopId);
    if (shop?.id !== "gian-hang") {
      res.json({ available: false, issues: [], invoices: [] });
      return;
    }
    res.json(
      store.sourceReview
        ? await store.sourceReview()
        : { available: false, issues: [], invoices: [] },
    );
  });
  app.post("/api/auth/logout", async (req, res) => {
    await store.transact((s) => {
      s.users.find((u) => u.id === req.user.id).tokenVersion++;
    });
    res.json({ ok: true });
  });
  app.post("/api/commands/:command", async (req, res) => {
    // Chế độ nhận tiền thật chỉ cho phép webhook đã xác thực đóng hóa đơn chuyển khoản.
    if (
      req.params.command === "order.pay" &&
      req.body?.method === "bank_transfer" &&
      (env.PAYMENT_MODE === "sepay_live" ||
        env.MOMO_MODE === "live" ||
        env.VNPAY_MODE === "live")
    ) {
      throw new AppError(
        409,
        "Chờ webhook đối tác xác nhận; không thể tự đánh dấu đã nhận tiền.",
      );
    }
    const result = await execute(
      store,
      req.user,
      req.params.command,
      req.body,
      req.headers["idempotency-key"],
    );
    const s = await store.read();
    const home = s.shops.find((shop) => shop.id === req.user.shopId);
    const affected =
      req.params.command === "order.pay" && home?.chainId
        ? s.shops
            .filter((shop) => shop.chainId === home.chainId)
            .map((shop) => shop.id)
        : [req.user.shopId];
    for (const shopId of affected) {
      realtime.notify(s.revision, shopId);
    }
    integrations.notifications.kick();
    res.json(result);
  });
  app.get("/api/invoices", async (req, res) => {
    requirePermission(req.user, "invoices");
    const today = new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Ho_Chi_Minh",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date());
    res.json(
      report(
        stateForUser(req.state, req.user),
        String(req.query.from ?? today),
        String(req.query.to ?? today),
      ).invoices,
    );
  });
  app.get("/api/reports", async (req, res) => {
    requirePermission(req.user, "report");
    res.json(
      report(
        stateForUser(req.state, req.user),
        String(req.query.from ?? ""),
        String(req.query.to ?? ""),
      ),
    );
  });
  app.get("/api/cashbook", async (req, res) => {
    requirePermission(req.user, "cashbook");
    const today = new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Ho_Chi_Minh",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date());
    res.json(
      cashbook(
        stateForUser(req.state, req.user),
        String(req.query.from ?? today),
        String(req.query.to ?? today),
      ),
    );
  });
  app.get("/api/qr/:orderId", async (req, res) => {
    requirePermission(req.user, "pay");
    if (env.INTEGRATION_SHOP_ID !== req.user.shopId) {
      throw new AppError(
        503,
        "Gian hàng này chưa được cấu hình tài khoản nhận tiền.",
      );
    }
    const s = stateForUser(req.state, req.user);
    const o = s.orders.find(
      (x) => x.id === req.params.orderId && x.status === "active",
    );
    if (!o) throw new AppError(404, "Order không tồn tại hoặc đã đóng.");
    const discount = number(
      Number(req.query.discount ?? 0),
      "Giảm giá",
      0,
      subtotal(o),
      true,
    );
    if (discount) requirePermission(req.user, "discount");
    const bank = env.VIETQR_BANK_BIN,
      account = env.VIETQR_ACCOUNT_NO;
    if (!/^\d{6}$/.test(bank ?? "") || !/^\d{4,30}$/.test(account ?? ""))
      throw new AppError(503, "Chưa cấu hình tài khoản ngân hàng.");
    const customer = s.customers.find(
      (x) => x.id === req.query.customerId && x.active,
    );
    const voucher = voucherQuote(
      s,
      customer,
      { orderId: o.id, voucherCode: req.query.voucherCode },
      subtotal(o),
    );
    const amount = number(
      subtotal(o) - discount - (voucher?.amount ?? 0),
      "Cần thu",
      0,
      1000000000,
      true,
    );
    const memo = `KV ${o.id.replaceAll("-", "").slice(0, 16)}`;
    const url = new URL(
      `https://img.vietqr.io/image/${bank}-${account}-compact2.png`,
    );
    url.search = new URLSearchParams({
      amount: String(amount),
      addInfo: memo,
      accountName: env.VIETQR_ACCOUNT_NAME ?? "",
    }).toString();
    res.json({ url: url.toString(), amount, memo, confirmation: "manual" });
  });
  app.get("/api/events", async (req, res) => {
    res.set({
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache",
      Connection: "keep-alive",
    });
    res.flushHeaders();
    const eventName = req.user.shopId ? `change:${req.user.shopId}` : "change";
    const send = (revision) =>
      res.write(`data: ${JSON.stringify({ revision })}\n\n`);
    send((await store.read()).revision);
    realtime.on(eventName, send);
    const timer = setInterval(async () => {
      try {
        verifyUserToken(req.headers.authorization.slice(7), secret);
        const s = await store.read();
        const u = s.users.find((x) => x.id === req.user.id);
        if (!u?.active || u.tokenVersion !== req.user.tokenVersion) {
          res.end();
          return;
        }
        res.write(": heartbeat\n\n");
      } catch {
        res.end();
      }
    }, 15000);
    res.on("close", () => {
      clearInterval(timer);
      realtime.off(eventName, send);
    });
  });
  app.use((err, _req, res, _next) => {
    const status = err.status ?? 500;
    if (status >= 500) console.error(err.message);
    res.status(status).json({
      error:
        status >= 500 && !(err instanceof AppError)
          ? "Máy chủ chưa xử lý được yêu cầu. Hãy thử lại."
          : err.message,
    });
  });
  return app;
}
