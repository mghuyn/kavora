import test from "node:test";
import assert from "node:assert/strict";
import { createHmac, randomUUID } from "node:crypto";
import { MemoryStore } from "../src/store.js";
import { sampleState } from "../src/data.js";
import { execute } from "../src/domain.js";
import { PaymentService } from "../src/payment-service.js";
import { NotificationService } from "../src/notification-service.js";
import {
  createVietQr,
  sendTelegram,
  sendGoogleChat,
  verifySepay,
} from "../src/integration-providers.js";
import { createApp } from "../src/app.js";
import { signToken } from "../src/security.js";

const baseEnv = {
  STORAGE: "demo",
  PAYMENT_MODE: "demo",
  JWT_SECRET: "integration-test-secret-long-enough-2026",
};
async function fixture(env = baseEnv, clock) {
  const state = sampleState();
  const store = new MemoryStore(state);
  const user = (role) => state.users.find((row) => row.role === role);
  const run = (command, body, role = "manager", key = randomUUID()) =>
    execute(store, user(role), command, body, key);
  let order = await run("order.create", {
    tableId: "t1",
    items: [{ productId: "p1", quantity: 2 }],
  });
  for (const status of ["preparing", "ready", "served"]) {
    order = await run("item.status", {
      orderId: order.id,
      version: order.version,
      itemId: order.items[0].id,
      status,
    });
  }
  const body = { orderId: order.id, version: order.version };
  return {
    store,
    user,
    run,
    order,
    body,
    payments: new PaymentService(store, env, clock),
  };
}
const payload = (payment, changes = {}) => ({
  id: randomUUID(),
  accountNumber: "KAVORA-DEMO",
  transferAmount: payment.amount,
  transferType: "in",
  content: `chuyen tien ${payment.memo}`,
  ...changes,
});

test("Phiên QR giữ số tiền, thử thiếu/sai rồi nhận đủ; chỉ tạo một hóa đơn", async () => {
  const c = await fixture();
  const key = randomUUID();
  const p = await c.payments.create(
    c.user("cashier"),
    { ...c.body, amount: 1 },
    key,
  );
  assert.equal(p.amount, 64000);
  assert.equal(p.number, "TT000001");
  assert.equal(
    (await c.payments.create(c.user("cashier"), c.body, key)).id,
    p.id,
  );
  const copies = await Promise.all(
    [1, 2].map(() =>
      c.payments.create(c.user("cashier"), c.body, randomUUID()),
    ),
  );
  assert.ok(copies.every((row) => row.id === p.id));
  await assert.rejects(
    c.run("order.pay", { ...c.body, method: "cash", received: 64000 }),
    { status: 409 },
  );
  await assert.rejects(
    c.run("order.add", {
      ...c.body,
      items: [{ productId: "p1", quantity: 1 }],
    }),
    { status: 409 },
  );
  for (const scenario of ["underpaid", "wrong_memo"]) {
    const result = await c.payments.simulate(
      c.user("cashier"),
      p.id,
      scenario,
      randomUUID(),
    );
    assert.equal(result.event.status, "needs_review");
    assert.equal(result.payment.status, "pending");
    assert.equal((await c.store.read()).invoices.length, 0);
  }
  const result = await c.payments.simulate(
    c.user("cashier"),
    p.id,
    "matched",
    randomUUID(),
  );
  assert.equal(result.payment.status, "paid");
  assert.equal(result.payment.invoice.total, 64000);
  assert.equal((await c.store.read()).tables[0].status, "dirty");
  const again = await c.payments.simulate(
    c.user("cashier"),
    p.id,
    "duplicate",
    randomUUID(),
  );
  assert.equal(again.event.duplicate, true);
  assert.equal((await c.store.read()).invoices.length, 1);
  assert.equal((await c.store.read()).ingredients[0].stock, 4960);
});

test("Webhook đồng thời và gửi lại không nhân đôi hóa đơn, điểm hay thông báo", async () => {
  const c = await fixture();
  const customer = await c.run("customer.save", {
    name: "Khách thử",
    phone: "0901234567",
  });
  const p = await c.payments.create(
    c.user("manager"),
    { ...c.body, customerId: customer.id },
    randomUUID(),
  );
  const input = payload(p);
  const results = await Promise.all(
    [1, 2, 3].map(() => c.payments.receiveTransfer(input, "demo", "gian-hang")),
  );
  assert.equal(results.filter((row) => !row.duplicate).length, 1);
  let state = await c.store.read();
  assert.equal(state.invoices.length, 1);
  assert.equal(state.customers[0].points, 6);
  assert.equal(state.customers[0].totalSpent, 64000);
  assert.equal(
    state.notifications.filter((row) => row.message.includes("Đã thanh toán"))
      .length,
    1,
  );
  await assert.rejects(
    c.payments.receiveTransfer(
      { ...input, transferAmount: 1 },
      "demo",
      "gian-hang",
    ),
    { status: 409 },
  );
  const extra = await c.payments.receiveTransfer(
    payload(p),
    "demo",
    "gian-hang",
  );
  assert.equal(extra.status, "needs_review");
  state = await c.store.read();
  assert.equal(state.invoices.length, 1);
  assert.equal(state.customers[0].points, 6);
});

test("Sai tài khoản, tiền ra, thừa tiền và mã bị nối thêm đều không được thanh toán", async () => {
  const c = await fixture();
  const p = await c.payments.create(c.user("cashier"), c.body, randomUUID());
  for (const change of [
    { accountNumber: "KHAC" },
    { transferType: "out" },
    { transferAmount: 64001 },
    { content: `x${p.memo}y` },
  ]) {
    assert.notEqual(
      (
        await c.payments.receiveTransfer(
          payload(p, change),
          "demo",
          "gian-hang",
        )
      ).status,
      "paid",
    );
  }
  assert.equal((await c.store.read()).invoices.length, 0);
});

test("Phân quyền và gian hàng được kiểm tra trên từng thao tác thanh toán", async () => {
  const c = await fixture();
  const p = await c.payments.create(c.user("cashier"), c.body, randomUUID());
  await assert.rejects(
    c.payments.create(c.user("waiter"), c.body, randomUUID()),
    { status: 403 },
  );
  await assert.rejects(c.payments.get(c.user("waiter"), p.id), { status: 403 });
  const other = {
    ...c.user("manager"),
    id: "manager-other",
    shopId: "shop-other",
  };
  await c.store.transact((state) => {
    state.users.push(other);
    state.shops.push({ id: "shop-other", active: true });
  });
  await assert.rejects(c.payments.get(other, p.id), { status: 404 });
  await assert.rejects(c.payments.cancel(other, p.id), { status: 404 });
  await assert.rejects(c.payments.create(other, c.body, randomUUID()), {
    status: 404,
  });
  assert.equal(
    (await c.payments.receiveTransfer(payload(p), "demo", other.shopId)).status,
    "needs_review",
  );
  assert.equal((await c.store.read()).invoices.length, 0);
});

test("Hết hạn, hủy phiên và giảm giá giữ đúng số tiền cần thu", async () => {
  let now = Date.now();
  const c = await fixture(baseEnv, () => now);
  await assert.rejects(
    c.payments.create(
      c.user("cashier"),
      { ...c.body, discount: 1000 },
      randomUUID(),
    ),
    { status: 403 },
  );
  const b = { ...c.body, discount: 1000, discountReason: "Ưu đãi thử" };
  const p = await c.payments.create(c.user("manager"), b, randomUUID());
  assert.equal(p.amount, 63000);
  await assert.rejects(
    c.payments.create(c.user("manager"), c.body, randomUUID()),
    { status: 409 },
  );
  now += 16 * 60000;
  assert.equal(
    (await c.payments.get(c.user("manager"), p.id)).status,
    "expired",
  );
  assert.equal(
    (await c.payments.receiveTransfer(payload(p), "demo", "gian-hang")).status,
    "needs_review",
  );
  const next = await c.payments.create(c.user("manager"), b, randomUUID());
  assert.notEqual(next.memo, p.memo);
  await c.payments.cancel(c.user("cashier"), next.id);
  assert.equal(
    (await c.payments.receiveTransfer(payload(next), "demo", "gian-hang"))
      .status,
    "needs_review",
  );
  const bill = await c.run("order.pay", {
    ...c.body,
    method: "cash",
    received: 64000,
  });
  assert.equal(bill.total, 64000);
});

test("Lỗi khi cập nhật điểm phải rollback toàn bộ bước tạo hóa đơn", async () => {
  const c = await fixture();
  const customer = await c.run("customer.save", {
    name: "Khách thử",
    phone: "0901234567",
  });
  await c.store.transact((state) => {
    state.customers[0].totalSpent = 2147483647;
  });
  const p = await c.payments.create(
    c.user("manager"),
    { ...c.body, customerId: customer.id },
    randomUUID(),
  );
  const result = await c.payments.receiveTransfer(
    payload(p),
    "demo",
    "gian-hang",
  );
  assert.equal(result.status, "needs_review");
  const state = await c.store.read();
  assert.equal(state.invoices.length, 0);
  assert.equal(state.customers[0].points, 0);
  assert.equal(state.orders[0].status, "active");
  assert.equal(state.paymentIntents[0].status, "pending");
});

test("API nhà cung cấp gửi đúng hợp đồng, che khóa khi lỗi và từ chối URL lạ", async () => {
  const calls = [];
  const fake = async (url, options) => {
    calls.push({ url, ...options, body: JSON.parse(options.body) });
    return {
      ok: true,
      json: async () =>
        url.includes("vietqr")
          ? { code: "00", data: { qrDataURL: "data:image/png;base64,AAAA" } }
          : url.includes("telegram")
            ? { ok: true, result: { message_id: 12 } }
            : { name: "spaces/test/messages/one" },
    };
  };
  const env = {
    VIETQR_CLIENT_ID: "client",
    VIETQR_API_KEY: "secret",
    VIETQR_BANK_BIN: "970415",
    VIETQR_ACCOUNT_NO: "0123456789",
    TELEGRAM_BOT_TOKEN: "123456:TEST_TOKEN",
    TELEGRAM_CHAT_ID: "-100123",
    GOOGLE_CHAT_WEBHOOK_URL:
      "https://chat.googleapis.com/v1/spaces/abc/messages?key=demo&token=demo",
  };
  await createVietQr(env, 64000, "KV123456", fake);
  await sendTelegram(env, "KAVORA thử", fake);
  await sendGoogleChat(env, "KAVORA thử", fake);
  assert.equal(calls[0].body.amount, 64000);
  assert.equal(calls[0].body.addInfo, "KV123456");
  assert.equal(calls[0].headers["x-api-key"], "secret");
  assert.equal(calls[1].body.chat_id, "-100123");
  assert.ok(calls.every((call) => call.redirect === "error" && call.signal));
  await assert.rejects(
    sendGoogleChat(
      { ...env, GOOGLE_CHAT_WEBHOOK_URL: "https://evil.example/messages" },
      "x",
      fake,
    ),
    { status: 503 },
  );
  await assert.rejects(
    sendTelegram(env, "x", async () => {
      throw new Error(env.TELEGRAM_BOT_TOKEN);
    }),
    (error) => error.status === 502 && !error.message.includes("TEST_TOKEN"),
  );
});

test("Thông báo chạy demo, lỗi gửi không hủy đơn và không gửi nhầm gian hàng", async () => {
  const c = await fixture();
  let calls = 0;
  const fetcher = async () => {
    calls++;
    throw Error("network");
  };
  await new NotificationService(c.store, baseEnv, fetcher).flush();
  assert.equal(calls, 0);
  assert.equal((await c.store.read()).notifications[0].status, "demo");
  await c.store.transact((state) => {
    state.notifications[0].status = "pending";
  });
  const env = {
    ...baseEnv,
    NOTIFICATION_PROVIDER: "telegram",
    INTEGRATION_SHOP_ID: "another-shop",
    TELEGRAM_BOT_TOKEN: "123:TEST",
    TELEGRAM_CHAT_ID: "1",
  };
  await new NotificationService(c.store, env, fetcher).flush();
  assert.equal(calls, 0);
  assert.equal((await c.store.read()).notifications[0].status, "failed");
  await c.store.transact((state) => {
    state.notifications[0].status = "pending";
  });
  await new NotificationService(
    c.store,
    { ...env, INTEGRATION_SHOP_ID: "gian-hang" },
    fetcher,
  ).flush();
  assert.equal(calls, 1);
  assert.equal((await c.store.read()).orders[0].status, "active");
});

test("HMAC SePay kiểm tra bytes gốc, thời gian và không hạ xuống API key khi chữ ký sai", () => {
  const env = {
    SEPAY_WEBHOOK_SECRET: "secret-at-least-sixteen",
    SEPAY_WEBHOOK_API_KEY: "other-key",
  };
  const raw = Buffer.from('{ "id": 1 }');
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = createHmac("sha256", env.SEPAY_WEBHOOK_SECRET)
    .update(`${timestamp}.`)
    .update(raw)
    .digest("hex");
  const headers = {
    "x-sepay-timestamp": timestamp,
    "x-sepay-signature": `sha256=${signature}`,
    authorization: "Apikey other-key",
  };
  verifySepay(headers, raw, env);
  assert.throws(() => verifySepay(headers, Buffer.from('{"id":1}'), env), {
    status: 401,
  });
  assert.throws(() => verifySepay(headers, raw, env, Date.now() + 600000), {
    status: 401,
  });
  assert.throws(
    () => verifySepay({ authorization: "Apikey other-key" }, raw, env),
    { status: 401 },
  );
  verifySepay({ authorization: "Apikey other-key" }, raw, {
    SEPAY_WEBHOOK_API_KEY: "other-key",
  });
});

test("HTTP SePay Test mode: không khóa bị từ chối, webhook hợp lệ đóng bill, retry trả 200", async (t) => {
  const env = {
    ...baseEnv,
    PAYMENT_MODE: "sepay_test",
    INTEGRATION_SHOP_ID: "gian-hang",
    SEPAY_TEST_ACCOUNT_NO: "0123456789",
    SEPAY_WEBHOOK_SECRET: "test-webhook-secret-at-least-32-chars",
  };
  const c = await fixture(env);
  const app = createApp(c.store, { mode: "local-sse", notify() {} }, env);
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  t.after(() => {
    server.closeAllConnections();
    server.close();
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  const auth = {
    Authorization: `Bearer ${signToken(c.user("manager"), env.JWT_SECRET)}`,
    "Content-Type": "application/json",
    "Idempotency-Key": randomUUID(),
  };
  const response = await fetch(`${base}/api/payments`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify(c.body),
  });
  assert.equal(response.status, 201);
  const p = await response.json();
  const raw = JSON.stringify(
    payload(p, { id: 92704, accountNumber: env.SEPAY_TEST_ACCOUNT_NO }),
  );
  assert.equal(
    (
      await fetch(`${base}/webhooks/sepay-test`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: raw,
      })
    ).status,
    401,
  );
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = createHmac("sha256", env.SEPAY_WEBHOOK_SECRET)
    .update(`${timestamp}.${raw}`)
    .digest("hex");
  const headers = {
    "Content-Type": "application/json",
    "X-SePay-Timestamp": timestamp,
    "X-SePay-Signature": `sha256=${signature}`,
  };
  for (let i = 0; i < 2; i++) {
    const r = await fetch(`${base}/webhooks/sepay-test`, {
      method: "POST",
      headers,
      body: raw,
    });
    assert.equal(r.status, 200);
    assert.deepEqual(await r.json(), { success: true });
  }
  assert.equal((await c.store.read()).invoices.length, 1);
  const data = await (
    await fetch(`${base}/api/integrations`, { headers: auth })
  ).json();
  assert.equal(data.payments[0].status, "paid");
  assert.ok(!JSON.stringify(data).includes(env.SEPAY_WEBHOOK_SECRET));
  await app.locals.integrations.notifications.flush();
});

test("Module QR chưa bật với SQL hoặc chế độ live và nút demo không chạy trong SePay Test mode", async () => {
  const c = await fixture();
  for (const env of [
    { ...baseEnv, STORAGE: "sql" },
    { ...baseEnv, PAYMENT_MODE: "live" },
  ]) {
    await assert.rejects(
      new PaymentService(c.store, env).create(
        c.user("cashier"),
        c.body,
        randomUUID(),
      ),
      { status: 503 },
    );
  }
  const service = new PaymentService(c.store, {
    ...baseEnv,
    PAYMENT_MODE: "sepay_test",
  });
  await assert.rejects(
    service.simulate(c.user("cashier"), "missing", "matched", randomUUID()),
    { status: 403 },
  );
});

test("HTTP: màn hình trung tâm chỉ cho quản lý, gửi tin demo và tổng kết ngày hoạt động", async (t) => {
  const c = await fixture();
  let externalCalls = 0;
  const app = createApp(
    c.store,
    { mode: "local-sse", notify() {} },
    baseEnv,
    async () => {
      externalCalls++;
      throw Error("Không được gọi dịch vụ thật trong test demo");
    },
  );
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  t.after(() => {
    server.closeAllConnections();
    server.close();
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = (path, body, role = "manager", key = randomUUID()) =>
    fetch(`${base}${path}`, {
      method: body ? "POST" : "GET",
      headers: {
        "Content-Type": "application/json",
        "Idempotency-Key": key,
        Authorization: `Bearer ${signToken(c.user(role), baseEnv.JWT_SECRET)}`,
      },
      body: body ? JSON.stringify(body) : undefined,
    });
  assert.equal((await call("/api/integrations", null, "cashier")).status, 403);
  assert.deepEqual(
    await (await call(`/api/payments/order/${c.order.id}/current`)).json(),
    { payment: null },
  );
  const key = randomUUID();
  for (let i = 0; i < 2; i++) {
    assert.equal(
      (await call("/api/integrations/notifications/test", {}, "manager", key))
        .status,
      202,
    );
  }
  assert.equal(
    (await call("/api/integrations/summary", { date: "2026-01-01" })).status,
    202,
  );
  assert.equal(
    (await call("/api/integrations/summary", { date: "wrong" })).status,
    422,
  );
  await app.locals.integrations.notifications.flush();
  const response = await call("/api/integrations");
  assert.equal(response.status, 200);
  const state = await response.json();
  assert.equal(state.canPreviewVietQr, false);
  assert.equal(
    state.notifications.filter((row) => row.message.includes("tin kiểm tra"))
      .length,
    1,
  );
  assert.ok(
    state.notifications.some((row) => row.message.includes("Tổng kết ngày")),
  );
  assert.ok(state.notifications.every((row) => row.status === "demo"));
  assert.equal(externalCalls, 0);
});
