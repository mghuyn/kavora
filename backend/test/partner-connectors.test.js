import test from "node:test";
import assert from "node:assert/strict";

import { estimateAhamove, exportBigQuery } from "../src/partner-connectors.js";
import { createApp } from "../src/app.js";
import { demoShowcaseState } from "../src/demo-showcase.js";
import { MemoryStore } from "../src/store.js";
import { OperationsService } from "../src/operations-service.js";
import { signToken } from "../src/security.js";

const ahamove = {
  AHAMOVE_STAGING_TOKEN: "sandbox-token-only",
  AHAMOVE_SERVICE_ID: "SGN-BIKE",
  AHAMOVE_PICKUP_ADDRESS: "25 Nguyen Van Cu, Phuong Cau Kho, TP HCM",
  AHAMOVE_PICKUP_NAME: "KAVORA",
  AHAMOVE_PICKUP_MOBILE: "0901000001",
};

test("AhaMove chỉ gọi STG, báo cước từ đối tác mà không đặt xe", async () => {
  const quote = await estimateAhamove(
    ahamove,
    {
      address: "12 Tran Hung Dao, Phuong 1, TP HCM",
      customerName: "Minh Anh",
      phone: "0901000002",
    },
    async (url, request) => {
      assert.equal(
        url,
        "https://partner-apistg.ahamove.com/v3/orders/estimates",
      );
      assert.equal(request.headers.Authorization, "Bearer sandbox-token-only");
      const body = JSON.parse(request.body);
      assert.equal(body.path.length, 2);
      assert.equal(body.services[0]._id, "SGN-BIKE");
      return {
        ok: true,
        json: async () => [
          { service_id: "SGN-BIKE", data: { total_fee: 26000, distance: 3.1 } },
        ],
      };
    },
  );
  assert.equal(quote.amount, 26000);
  assert.equal(quote.provider, "ahamove_staging");
});

test("AhaMove không có token hoặc báo cước sai thì từ chối", async () => {
  const destination = {
    address: "12 Tran Hung Dao, Phuong 1, TP HCM",
    customerName: "Minh Anh",
    phone: "0901000002",
  };
  await assert.rejects(estimateAhamove({}, destination), { status: 503 });
  await assert.rejects(
    estimateAhamove(ahamove, destination, async () => ({
      ok: true,
      json: async () => [
        { service_id: "SGN-BIKE", data: { total_fee: "free" } },
      ],
    })),
    { status: 502 },
  );
});

test("BigQuery ghi báo cáo đúng chi nhánh, kiểm tra lỗi từng dòng", async () => {
  const env = {
    GOOGLE_APPLICATION_CREDENTIALS: "./secrets/reporting.json",
    BIGQUERY_PROJECT_ID: "kavora-demo",
    BIGQUERY_DATASET_ID: "pos",
    BIGQUERY_TABLE_ID: "branch_reports",
  };
  const report = {
    shopId: "shop-1",
    from: "2026-10-01",
    to: "2026-10-07",
    revenue: 100000,
    branches: [{ shopId: "shop-1", revenue: 100000 }],
  };
  const fetcher = async (url, request) => {
    assert.match(
      url,
      /bigquery\.googleapis\.com\/bigquery\/v2\/projects\/kavora-demo/,
    );
    assert.equal(request.headers.Authorization, "Bearer short-lived-token");
    const body = JSON.parse(request.body);
    assert.equal(body.rows[0].json.shop_id, "shop-1");
    assert.equal(JSON.parse(body.rows[0].json.payload).revenue, 100000);
    return {
      ok: true,
      json: async () => ({ kind: "bigquery#tableDataInsertAllResponse" }),
    };
  };
  const result = await exportBigQuery(
    env,
    report,
    fetcher,
    async () => "short-lived-token",
  );
  assert.equal(result.rows, 1);

  await assert.rejects(
    exportBigQuery(
      env,
      report,
      async () => ({
        ok: true,
        json: async () => ({ insertErrors: [{ index: 0 }] }),
      }),
      async () => "short-lived-token",
    ),
    { status: 502 },
  );
  await assert.rejects(exportBigQuery({}, report), { status: 503 });
});

test("Tuyến báo cước kiểm tra đăng nhập, quyền và đúng gian hàng", async () => {
  const state = demoShowcaseState(true);
  const store = new MemoryStore(state);
  const env = {
    ...ahamove,
    STORAGE: "demo",
    JWT_SECRET: "test-only-a-long-enough-secret-for-jwt",
    INTEGRATION_SHOP_ID: "gian-hang",
  };
  const manager = state.users.find(
    (u) => u.username === "manager" && u.shopId === "gian-hang",
  );
  const kitchen = state.users.find((u) => u.username === "kitchen");
  const garden = state.users.find(
    (u) => u.username === "manager" && u.shopId === "kavora-garden",
  );
  const delivery = await new OperationsService(store, env).execute(
    manager,
    "delivery.import",
    {
      provider: "phone_demo",
      externalId: "TEST-QUOTE-001",
      customerName: "Minh Anh",
      phone: "0901000001",
      address: "25 Nguyen Van Cu, Phuong Cau Kho, TP HCM",
      items: [{ productId: "p1", quantity: 1 }],
    },
    "delivery-quote-test",
  );
  let calls = 0;
  const partnerFetch = async () => {
    calls++;
    return {
      ok: true,
      json: async () => [
        { service_id: "SGN-BIKE", data: { total_fee: 25000 } },
      ],
    };
  };
  const app = createApp(store, { mode: "sse", notify() {} }, env, partnerFetch);
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const url = `${base}/api/operations/deliveries/${delivery.id}/estimate`;
  const request = (user, target = url) =>
    fetch(target, {
      method: "POST",
      headers: user
        ? {
            Authorization: `Bearer ${signToken(user, env.JWT_SECRET)}`,
            "Content-Type": "application/json",
          }
        : {},
      body: "{}",
    });
  try {
    assert.equal((await request(null)).status, 401);
    assert.equal((await request(kitchen)).status, 403);
    assert.equal((await request(garden)).status, 403);
    assert.equal(
      (
        await request(
          manager,
          `${base}/api/operations/deliveries/no-such-id/estimate`,
        )
      ).status,
      404,
    );
    assert.equal(calls, 0);
    const quoted = await request(manager);
    assert.equal(quoted.status, 200);
    assert.equal((await quoted.json()).amount, 25000);
    assert.equal(calls, 1);
    const exportUrl = `${base}/api/operations/analytics/export`;
    assert.equal((await request(kitchen, exportUrl)).status, 403);
    assert.equal((await request(garden, exportUrl)).status, 403);
    assert.equal(
      (
        await fetch(exportUrl, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${signToken(manager, env.JWT_SECRET)}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ from: "2026-10-14", to: "2026-10-01" }),
        })
      ).status,
      422,
    );
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
