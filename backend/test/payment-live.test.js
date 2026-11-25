import test from "node:test";
import assert from "node:assert/strict";
import { createHmac, randomUUID } from "node:crypto";
import { sampleState } from "../src/data.js";
import { MemoryStore } from "../src/store.js";
import { execute } from "../src/domain.js";
import { createApp } from "../src/app.js";
import { signToken } from "../src/security.js";

// Chạy contract trên kho RAM để không cần tài khoản SePay/SQL thật trong CI.
// Bản SQL vẫn phải được thử riêng trên SQL Server trước khi nhận tiền thật.
test("Nguồn nhận tiền thuộc gian hàng, webhook HMAC đóng đúng một bill", async (t) => {
  const env = {
    STORAGE: "sql",
    PAYMENT_MODE: "sepay_live",
    PUBLIC_API_URL: "https://api.kavora.example",
    PAYMENT_ENCRYPTION_KEY: "ab".repeat(32),
    JWT_SECRET: "payment-live-test-secret-at-least-32-chars",
  };
  const store = new MemoryStore(sampleState());
  const state = await store.read();
  const manager = state.users.find((u) => u.role === "manager");
  const cashier = state.users.find((u) => u.role === "cashier");
  const run = (command, body) =>
    execute(store, manager, command, body, randomUUID());
  let order = await run("order.create", {
    tableId: "t1",
    items: [{ productId: "p1", quantity: 1 }],
  });
  for (const status of ["preparing", "ready", "served"]) {
    order = await run("item.status", {
      orderId: order.id,
      version: order.version,
      itemId: order.items[0].id,
      status,
    });
  }
  const app = createApp(store, { mode: "local-sse", notify() {} }, env);
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  t.after(() => {
    server.closeAllConnections();
    server.close();
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  const auth = {
    Authorization: `Bearer ${signToken(manager, env.JWT_SECRET)}`,
  };
  const send = (url, body, extra = {}) =>
    fetch(`${base}${url}`, {
      method: "POST",
      headers: { "Content-Type": "application/json", ...extra },
      body: JSON.stringify(body),
    });
  const setup = await send(
    "/api/payment-source",
    {
      bankCode: "VCB",
      accountNumber: "0123456789",
      accountName: "NGUYEN MONG HUYEN",
      authType: "hmac",
      credential: "real-secret-for-this-test-only-1234567890",
      password: "BeanFlow@123",
    },
    auth,
  );
  assert.equal(setup.status, 200);
  assert.equal(
    (await setup.json()).webhookUrl,
    "https://api.kavora.example/webhooks/sepay/gian-hang",
  );
  const view = await (
    await fetch(`${base}/api/payment-source`, { headers: auth })
  ).json();
  assert.equal(view.accountNumber, "0123456789");
  assert.ok(!JSON.stringify(view).includes("real-secret-for-this-test"));
  assert.equal(
    (
      await send(
        "/api/payment-source",
        {
          bankCode: "MB",
          accountNumber: "9988776655",
          accountName: "NGUYEN MONG HUYEN",
          credential: "real-secret-for-this-test-only-1234567890",
          password: "BeanFlow@123",
        },
        { Authorization: `Bearer ${signToken(cashier, env.JWT_SECRET)}` },
      )
    ).status,
    403,
  );

  const invoiceRequest = { orderId: order.id, version: order.version };
  const manual = await send(
    "/api/commands/order.pay",
    {
      ...invoiceRequest,
      method: "bank_transfer",
      transferConfirmed: true,
    },
    { ...auth, "Idempotency-Key": randomUUID() },
  );
  assert.equal(manual.status, 409);

  const created = await send("/api/payments", invoiceRequest, {
    ...auth,
    "Idempotency-Key": randomUUID(),
  });
  assert.equal(created.status, 201);
  const payment = await created.json();
  assert.match(payment.qrImageUrl, /^https:\/\/vietqr\.app\/img\?/);
  assert.equal(payment.canSimulate, false);
  const webhook = (payload, signed = true) => {
    const raw = JSON.stringify(payload);
    const timestamp = String(Math.floor(Date.now() / 1000));
    const signature = createHmac(
      "sha256",
      "real-secret-for-this-test-only-1234567890",
    )
      .update(`${timestamp}.${raw}`)
      .digest("hex");
    return fetch(`${base}/webhooks/sepay/gian-hang`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-sepay-timestamp": timestamp,
        "x-sepay-signature": `sha256=${signed ? signature : "0".repeat(64)}`,
      },
      body: raw,
    });
  };
  const transfer = {
    id: 998821,
    accountNumber: "0123456789",
    transferAmount: payment.amount,
    transferType: "in",
    content: `chuyen tien ${payment.memo}`,
  };
  assert.equal((await webhook(transfer, false)).status, 401);
  assert.equal((await store.read()).invoices.length, 0);
  const wrong = await webhook({
    ...transfer,
    id: 998822,
    transferAmount: payment.amount - 1,
  });
  assert.equal((await wrong.json()).status, "needs_review");
  assert.equal((await store.read()).invoices.length, 0);
  const received = await webhook(transfer);
  assert.equal((await received.json()).status, "paid");
  assert.equal((await webhook(transfer)).status, 200);
  const finished = await store.read();
  assert.equal(finished.invoices.length, 1);
  assert.equal(finished.paymentEvents.length, 2);
  assert.equal(finished.paymentIntents[0].status, "paid");
});
