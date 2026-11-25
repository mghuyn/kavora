import { randomUUID } from "node:crypto";

import { AppError, requirePermission } from "./security.js";
import { OperationsService } from "./operations-service.js";
import {
  createAhaMoveConnector,
  estimateAhamove,
  exportBigQuery,
} from "./partner-connectors.js";

function findDelivery(state, user, id) {
  requirePermission(user, "order");

  const delivery = state.deliveries.find((row) => row.id === id);

  if (!delivery) {
    throw new AppError(404, "Không tìm thấy đơn giao hàng.");
  }
  if (delivery.shopId !== user.shopId) {
    throw new AppError(
      403,
      "Đơn giao hàng không thuộc gian hàng đang đăng nhập.",
    );
  }

  return delivery;
}

export function mountOperationsRoutes(
  app,
  store,
  realtime,
  integrations,
  env,
  fetcher = fetch,
) {
  const operations = new OperationsService(store, env);
  const ahamove = createAhaMoveConnector(env);

  app.locals.operations = operations;

  app.get("/api/operations", async (req, res) => {
    const snapshot = await operations.snapshot(req.user);

    res.json({
      ...snapshot,
      connectors: {
        ahamove: ahamove.enabled,
        ahamoveMode: ahamove.mode,
      },
    });
  });

  app.post("/api/operations/commands/:command", async (req, res) => {
    const result = await operations.execute(
      req.user,
      req.params.command,
      req.body,
      req.headers["idempotency-key"],
    );

    const state = await store.read();
    const home = state.shops.find((shop) => shop.id === req.user.shopId);

    for (const shop of state.shops.filter((item) => {
      return item.chainId && item.chainId === home?.chainId;
    })) {
      realtime.notify(state.revision, shop.id);
    }

    integrations.notifications.kick();
    res.json(result);
  });

  const estimateDelivery = async (req, res) => {
    const delivery = findDelivery(req.state, req.user, req.params.id);

    if (delivery.status !== "accepted") {
      throw new AppError(409, "Chỉ báo giá trước khi gọi tài xế.");
    }

    const quote = await estimateAhamove(env, delivery, fetcher);

    res.json({
      ...quote,
      note: "Đây chỉ là báo giá; chưa gọi tài xế và chưa thu phí.",
    });
  };
  // GET là API hiện tại của Flutter; giữ POST để tương thích client/test cũ.
  app.get("/api/operations/deliveries/:id/estimate", estimateDelivery);
  app.post("/api/operations/deliveries/:id/estimate", estimateDelivery);

  app.post(
    "/api/operations/deliveries/:id/dispatch-ahamove",
    async (req, res) => {
      requirePermission(req.user, "order");

      if (req.body?.confirm !== true) {
        throw new AppError(422, "Cần xác nhận trước khi gửi đơn sang AhaMove.");
      }

      const delivery = findDelivery(req.state, req.user, req.params.id);

      if (delivery.status !== "accepted") {
        throw new AppError(409, "Đơn đã gọi tài xế.");
      }

      // AhaMove nhận đơn trước, sau đó app mới ghi trạng thái.
      const partnerOrder = await ahamove.create(delivery);

      const result = await operations.execute(
        req.user,
        "delivery.dispatch_ahamove",
        {
          id: delivery.id,
          version: delivery.version,
          ...partnerOrder,
        },
        req.headers["idempotency-key"] ?? randomUUID(),
      );

      const state = await store.read();
      realtime.notify(state.revision, req.user.shopId);

      res.json(result);
    },
  );

  app.get("/api/operations/payroll", async (req, res) => {
    res.json(await operations.payroll(req.user, req.query.month));
  });

  app.get("/api/operations/analytics", async (req, res) => {
    res.json(
      await operations.analytics(req.user, req.query.from, req.query.to),
    );
  });

  app.post("/api/operations/analytics/export", async (req, res) => {
    requirePermission(req.user, "report");
    if (
      !env.INTEGRATION_SHOP_ID ||
      env.INTEGRATION_SHOP_ID !== req.user.shopId
    ) {
      throw new AppError(
        403,
        "Gian hàng này chưa được gắn cấu hình BigQuery ở backend.",
      );
    }
    const data = await operations.analytics(
      req.user,
      req.body?.from,
      req.body?.to,
    );
    const result = await exportBigQuery(
      env,
      { shopId: req.user.shopId, ...data },
      fetch,
    );
    res.status(202).json(result);
  });

  app.get("/api/operations/caller", async (req, res) => {
    res.json(await operations.lookup(req.user, req.query.phone));
  });
}
