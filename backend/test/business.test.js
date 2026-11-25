import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { MemoryStore } from "../src/store.js";
import { sampleState } from "../src/data.js";
import { execute, report } from "../src/domain.js";
import { signToken, verifyToken } from "../src/security.js";
import { Realtime } from "../src/realtime.js";
import { createApp } from "../src/app.js";
const setup = () => {
  const s = sampleState();
  const store = new MemoryStore(s);
  const user = (role) => s.users.find((x) => x.role === role);
  const run = (command, b, role = "manager", key = randomUUID()) =>
    execute(store, user(role), command, b, key);
  return { store, run, user };
};
async function ordered(ctx) {
  return ctx.run(
    "order.create",
    { tableId: "t1", items: [{ productId: "p1", quantity: 2, note: "Ít đá" }] },
    "waiter",
  );
}
async function serve(ctx, o) {
  for (const status of ["preparing", "ready", "served"])
    o = await ctx.run(
      "item.status",
      { orderId: o.id, itemId: o.items[0].id, version: o.version, status },
      status === "served" ? "waiter" : "kitchen",
    );
  return o;
}
test("Full sale: immutable price, ingredient consumption, invoice and dirty table", async () => {
  const c = setup();
  let o = await ordered(c);
  await c.run("catalog.save", {
    kind: "products",
    id: "p1",
    data: { name: "Cà phê sữa đá", categoryId: "c1", price: 99000 },
  });
  o = await serve(c, o);
  const bill = await c.run(
    "order.pay",
    { orderId: o.id, version: o.version, method: "cash", received: 100000 },
    "cashier",
  );
  assert.equal(bill.total, 64000);
  assert.equal(bill.change, 36000);
  const s = await c.store.read();
  assert.equal(s.ingredients[0].stock, 4960);
  assert.equal(s.tables[0].status, "dirty");
  assert.equal(s.invoices.length, 1);
  await c.run("table.clean", { tableId: "t1" }, "waiter");
  assert.equal((await c.store.read()).tables[0].status, "available");
});
test("Concurrent create on one table yields exactly one order", async () => {
  const c = setup();
  const r = await Promise.allSettled([ordered(c), ordered(c)]);
  assert.equal(r.filter((x) => x.status === "fulfilled").length, 1);
  assert.equal((await c.store.read()).orders.length, 1);
});
test("Same request retry returns same ID; different body with same key is rejected", async () => {
  const c = setup();
  const key = randomUUID(),
    b = { tableId: "t1", items: [{ productId: "p1", quantity: 1 }] };
  const a = await c.run("order.create", b, "waiter", key),
    d = await c.run("order.create", b, "waiter", key);
  assert.equal(a.id, d.id);
  assert.equal((await c.store.read()).revision, 1);
  await assert.rejects(
    c.run("order.create", { ...b, tableId: "t2" }, "waiter", key),
    (e) => e.status === 409,
  );
});
test("Payment retries are idempotent and a second independent payment is rejected", async () => {
  const c = setup();
  const o = await serve(c, await ordered(c)),
    key = randomUUID(),
    b = { orderId: o.id, version: o.version, method: "cash", received: 64000 };
  const a = await c.run("order.pay", b, "cashier", key);
  const d = await c.run("order.pay", b, "cashier", key);
  assert.equal(a.id, d.id);
  await assert.rejects(
    c.run("order.pay", b, "cashier"),
    (e) => e.status === 409,
  );
  assert.equal((await c.store.read()).invoices.length, 1);
});
test("Role denial, premature payment, skipped status and stale revision", async () => {
  const c = setup();
  const o = await ordered(c);
  await assert.rejects(
    c.run(
      "order.pay",
      { orderId: o.id, version: 1, method: "cash", received: 64000 },
      "waiter",
    ),
    (e) => e.status === 403,
  );
  await assert.rejects(
    c.run(
      "order.pay",
      { orderId: o.id, version: 1, method: "cash", received: 64000 },
      "cashier",
    ),
    (e) => e.status === 409,
  );
  await assert.rejects(
    c.run(
      "item.status",
      { orderId: o.id, itemId: o.items[0].id, version: 1, status: "served" },
      "waiter",
    ),
    (e) => e.status === 409,
  );
  await c.run(
    "order.add",
    { orderId: o.id, version: 1, items: [{ productId: "p2", quantity: 1 }] },
    "waiter",
  );
  await assert.rejects(
    c.run(
      "order.add",
      { orderId: o.id, version: 1, items: [{ productId: "p2", quantity: 1 }] },
      "waiter",
    ),
    (e) => e.status === 409,
  );
});
test("Insufficient stock rolls back order, movement and outbox", async () => {
  const c = setup();
  await c.run(
    "stock.adjust",
    { ingredientId: "g2", delta: -2990, reason: "Kiểm kê" },
    "stock",
  );
  const before = await c.store.read();
  await assert.rejects(ordered(c), (e) => e.status === 409);
  assert.deepEqual(await c.store.read(), before);
});
test("Invalid quantity and sold out item are rejected", async () => {
  const c = setup();
  for (const quantity of [0, -1, 1.5, 101])
    await assert.rejects(
      c.run(
        "order.create",
        { tableId: "t1", items: [{ productId: "p1", quantity }] },
        "waiter",
      ),
      (e) => e.status === 422,
    );
  await c.run("catalog.save", {
    kind: "products",
    id: "p1",
    data: { name: "Cà phê", price: 32000, categoryId: "c1", available: false },
  });
  await assert.rejects(ordered(c), (e) => e.status === 409);
});
test("Discount requires manager, transfer needs confirmation, locked user cannot write", async () => {
  const c = setup();
  const o = await serve(c, await ordered(c));
  await assert.rejects(
    c.run(
      "order.pay",
      {
        orderId: o.id,
        version: o.version,
        method: "cash",
        discount: 1000,
        received: 64000,
      },
      "cashier",
    ),
    (e) => e.status === 403,
  );
  await assert.rejects(
    c.run(
      "order.pay",
      { orderId: o.id, version: o.version, method: "bank_transfer" },
      "cashier",
    ),
    (e) => e.status === 422,
  );
  await c.run("user.save", {
    id: "u4",
    name: "Phục vụ",
    username: "waiter",
    role: "waiter",
    active: false,
  });
  await assert.rejects(
    c.run("table.clean", { tableId: "t1" }, "waiter"),
    (e) => e.status === 401,
  );
});
test("Firebase failure preserves pending outbox and retry publishes", async () => {
  const c = setup();
  await ordered(c);
  const rt = new Realtime(c.store, {});
  rt.ref = {
    child: () => ({
      set: async () => {
        throw Error("offline");
      },
    }),
  };
  await rt.flush();
  assert.ok(rt.lastError);
  assert.equal((await c.store.read()).outbox[0].published, false);
  let payload;
  rt.ref = {
    child: () => ({
      set: async (x) => {
        payload = x;
      },
    }),
  };
  await rt.flush();
  assert.equal((await c.store.read()).outbox[0].published, true);
  assert.equal(payload.revision, 1);
  assert.equal(JSON.stringify(payload).includes("passwordHash"), false);
  assert.equal(JSON.stringify(payload).includes("price"), false);
});
test("Report uses Vietnam calendar boundaries", () => {
  const s = sampleState();
  s.invoices = [
    { createdAt: "2026-10-04T17:00:00Z", total: 500, discount: 0, items: [] },
    { createdAt: "2026-10-05T17:00:00Z", total: 900, discount: 0, items: [] },
  ];
  assert.equal(report(s, "2026-10-05", "2026-10-05").revenue, 500);
});
test("Tampered JWT rejected", () => {
  const c = setup(),
    secret = "x".repeat(32);
  const token = signToken(c.user("admin"), secret);
  assert.equal(verifyToken(token, secret).sub, "u1");
  assert.throws(
    () => verifyToken(token + "A", secret),
    (e) => e.status === 401,
  );
});
test("Editing a pending item changes amount, and is blocked once preparing", async () => {
  const c = setup();
  let o = await ordered(c);
  o = await c.run(
    "item.edit",
    {
      orderId: o.id,
      itemId: o.items[0].id,
      version: o.version,
      quantity: 3,
      note: "Không đá",
    },
    "waiter",
  );
  assert.equal(o.items[0].quantity, 3);
  o = await c.run(
    "item.status",
    {
      orderId: o.id,
      itemId: o.items[0].id,
      version: o.version,
      status: "preparing",
    },
    "kitchen",
  );
  await assert.rejects(
    c.run(
      "item.edit",
      { orderId: o.id, itemId: o.items[0].id, version: o.version, quantity: 1 },
      "waiter",
    ),
    (e) => e.status === 409,
  );
});
test("Order total limit prevents SQL integer overflow and leaves table available", async () => {
  const c = setup();
  await c.run("catalog.save", {
    kind: "products",
    id: "p1",
    data: { name: "Món giá cao", categoryId: "c1", price: 100000000 },
  });
  await assert.rejects(
    c.run(
      "order.create",
      { tableId: "t1", items: [{ productId: "p1", quantity: 100 }] },
      "waiter",
    ),
    (e) => e.status === 422,
  );
  const s = await c.store.read();
  assert.equal(s.tables[0].status, "available");
  assert.equal(s.orders.length, 0);
});
test("HTTP authentication and role authorization", async () => {
  const c = setup(),
    rt = new Realtime(c.store, {});
  const app = createApp(c.store, rt, { JWT_SECRET: "x".repeat(32) });
  const server = app.listen(0, "127.0.0.1");
  await new Promise((r) => server.once("listening", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    assert.equal((await fetch(base + "/api/bootstrap")).status, 401);
    const shopLogin = await fetch(base + "/api/auth/shop", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ shopCode: "BEANFLOW", password: "BeanFlow@123" }),
    });
    const shopSession = await shopLogin.json();
    assert.equal(shopLogin.status, 200);
    const login = await fetch(base + "/api/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        shopToken: shopSession.shopToken,
        username: "waiter",
        password: "BeanFlow@123",
      }),
    });
    const { token } = await login.json();
    assert.equal(login.status, 200);
    const headers = { Authorization: `Bearer ${token}` };
    assert.equal(
      (await fetch(base + "/api/bootstrap", { headers })).status,
      200,
    );
    assert.equal(
      (
        await fetch(base + "/api/reports?from=2026-10-01&to=2026-10-31", {
          headers,
        })
      ).status,
      403,
    );
    assert.equal(
      (await fetch(base + "/api/database-review", { headers })).status,
      403,
    );

    // Tài khoản quản trị hệ thống không được dùng API nghiệp vụ của quán.
    const adminLogin = await fetch(base + "/api/auth/admin-login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        username: "admin",
        password: "BeanFlow@123",
      }),
    });
    const admin = await adminLogin.json();
    const adminHeaders = { Authorization: `Bearer ${admin.token}` };
    const adminBootstrap = await fetch(base + "/api/bootstrap", {
      headers: adminHeaders,
    });
    assert.deepEqual((await adminBootstrap.json()).permissions, [
      "system_admin",
    ]);
    assert.equal(
      (await fetch(base + "/api/admin/overview", { headers: adminHeaders }))
        .status,
      200,
    );
    assert.equal(
      (
        await fetch(base + "/api/reports?from=2026-10-01&to=2026-10-31", {
          headers: adminHeaders,
        })
      ).status,
      403,
    );
    assert.equal(
      (await fetch(base + "/api/admin/overview", { headers })).status,
      403,
    );

    const accountantLogin = await fetch(base + "/api/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        shopToken: shopSession.shopToken,
        username: "accountant",
        password: "BeanFlow@123",
      }),
    });
    const accountant = await accountantLogin.json();
    const readHeaders = { Authorization: `Bearer ${accountant.token}` };
    assert.equal(
      (await fetch(base + "/api/database-review", { headers: readHeaders }))
        .status,
      200,
    );
    const forbidden = await fetch(base + "/api/commands/stock.adjust", {
      method: "POST",
      headers: {
        ...readHeaders,
        "Content-Type": "application/json",
        "Idempotency-Key": "accountant-test",
      },
      body: JSON.stringify({ ingredientId: "i1", delta: 1, reason: "test" }),
    });
    assert.equal(forbidden.status, 403);
    await fetch(base + "/api/auth/logout", { method: "POST", headers });
    assert.equal(
      (await fetch(base + "/api/bootstrap", { headers })).status,
      401,
    );
  } finally {
    server.closeAllConnections();
    await new Promise((r) => server.close(r));
  }
});
test("Table transfer preserves items, price, kitchen progress and consumption; prevents occupied target", async () => {
  const c = setup();
  let o = await c.run(
    "order.create",
    { tableId: "t1", items: [{ productId: "p1", quantity: 1 }] },
    "waiter",
  );
  o = await c.run(
    "item.status",
    {
      orderId: o.id,
      itemId: o.items[0].id,
      version: o.version,
      status: "preparing",
    },
    "kitchen",
  );
  const before = await c.store.read();
  const other = await c.run(
    "order.create",
    { tableId: "t3", items: [{ productId: "p2", quantity: 1 }] },
    "waiter",
  );
  await assert.rejects(
    c.run(
      "order.transfer",
      {
        orderId: o.id,
        version: o.version,
        tableId: other.tableId,
        reason: "Đổi chỗ",
      },
      "waiter",
    ),
    (e) => e.status === 409,
  );
  const moved = await c.run(
    "order.transfer",
    {
      orderId: o.id,
      version: o.version,
      tableId: "t2",
      reason: "Khách đổi chỗ",
    },
    "waiter",
  );
  assert.equal(moved.tableId, "t2");
  assert.deepEqual(moved.items, o.items);
  const after = await c.store.read();
  assert.deepEqual(after.ingredients, before.ingredients);
  assert.equal(after.movements.length, before.movements.length);
  assert.equal(after.tables.find((t) => t.id === "t1").status, "dirty");
  assert.equal(after.tables.find((t) => t.id === "t2").status, "occupied");
  await assert.rejects(
    c.run(
      "order.transfer",
      {
        orderId: o.id,
        version: o.version,
        tableId: "t4",
        reason: "Version cũ",
      },
      "waiter",
    ),
    (e) => e.status === 409,
  );
});
