import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { demoShowcaseState } from "../src/demo-showcase.js";
import { MemoryStore } from "../src/store.js";
import { OperationsService } from "../src/operations-service.js";
import { execute, view } from "../src/domain.js";
import { PaymentService } from "../src/payment-service.js";
import { createApp } from "../src/app.js";
import { signToken } from "../src/security.js";

const env = {
  STORAGE: "demo",
  PAYMENT_MODE: "demo",
  JWT_SECRET: "operations-test-secret-long-enough-2026",
};
function fixture() {
  const state = demoShowcaseState(true),
    store = new MemoryStore(state);
  const user = (role = "manager", branch = "gian-hang") =>
    state.users.find((u) => u.shopId === branch && u.role === role);
  const operations = new OperationsService(store, env);
  const op = (command, body, who = user(), key = randomUUID()) =>
    operations.execute(who, command, body, key);
  const run = (command, body, who = user(), key = randomUUID()) =>
    execute(store, who, command, body, key);
  return {
    store,
    state,
    user,
    operations,
    op,
    run,
    payments: new PaymentService(store, env),
  };
}
async function served(c, branch = "gian-hang", table = "t4") {
  const user = c.user("manager", branch),
    prefix = branch === "gian-hang" ? "" : "garden-";
  let order = await c.run(
    "order.create",
    {
      tableId: prefix + table,
      items: [{ productId: prefix + "p1", quantity: 1 }],
    },
    user,
  );
  for (const status of ["preparing", "ready", "served"]) {
    order = await c.run(
      "item.status",
      {
        orderId: order.id,
        version: order.version,
        itemId: order.items[0].id,
        status,
      },
      user,
    );
  }
  return { orderId: order.id, version: order.version };
}

test("Chuỗi demo tách ID chi nhánh, SKU dùng chung và phân quyền giới hạn", async () => {
  const c = fixture(),
    owner = await c.operations.snapshot(c.user());
  assert.equal(owner.role, "owner");
  assert.equal(owner.branches.length, 2);
  const regional = await c.operations.snapshot(
    c.user("manager", "kavora-garden"),
  );
  assert.equal(regional.ingredients.length, 40);
  assert.ok(regional.ingredients.every((g) => g.shopId === "kavora-garden"));
  assert.equal(regional.invoices.length, 0);
  const waiter = await c.operations.snapshot(c.user("waiter"));
  assert.equal(waiter.ingredients.length, 0);
  assert.equal(waiter.users.length, 1);
  await assert.rejects(
    c.op(
      "grant.save",
      { userId: "u3", role: "regional", shopIds: ["gian-hang"] },
      c.user("cashier"),
    ),
    { status: 403 },
  );
  await assert.rejects(
    c.operations.snapshot(c.state.users.find((u) => u.role === "admin")),
    {
      status: 403,
    },
  );
});

test("Cấp quyền vùng chỉ từ chủ, không vượt chuỗi; thu hồi phạm vi có hiệu lực ngay", async () => {
  const c = fixture(),
    garden = c.user("manager", "kavora-garden");
  await c.op("grant.save", {
    userId: garden.id,
    role: "regional",
    shopIds: ["gian-hang", "kavora-garden"],
  });
  assert.equal((await c.operations.snapshot(garden)).ingredients.length, 80);
  await assert.rejects(
    c.op("grant.save", {
      userId: garden.id,
      role: "regional",
      shopIds: ["another-tenant"],
    }),
    { status: 422 },
  );
  await c.op("grant.save", {
    userId: garden.id,
    role: "regional",
    shopIds: ["kavora-garden"],
  });
  assert.equal((await c.operations.snapshot(garden)).ingredients.length, 40);
  await c.store.transact((s) => {
    s.users.find((u) => u.id === garden.id).tokenVersion++;
  });
  await assert.rejects(c.operations.snapshot(garden), { status: 401 });
});

test("Điều chuyển trừ lúc xuất, cộng lúc nhận; retry đồng thời không cộng hai lần", async () => {
  const c = fixture(),
    initial = await c.store.read();
  const qty = (s, sid) =>
    s.ingredients.find((g) => g.shopId === sid && g.sku === "NL001").stock;
  const input = {
    fromShopId: "gian-hang",
    toShopId: "kavora-garden",
    note: "Bổ sung nguyên liệu",
    lines: [{ sku: "NL001", quantity: 200 }],
  };
  const key = randomUUID();
  let row = await c.op("transfer.create", input, c.user(), key);
  assert.equal(
    (await c.op("transfer.create", input, c.user(), key)).id,
    row.id,
  );
  assert.equal(
    qty(await c.store.read(), "gian-hang"),
    qty(initial, "gian-hang"),
  );
  row = await c.op("transfer.dispatch", { id: row.id, version: row.version });
  assert.equal(
    qty(await c.store.read(), "gian-hang"),
    qty(initial, "gian-hang") - 200,
  );
  assert.equal(
    qty(await c.store.read(), "kavora-garden"),
    qty(initial, "kavora-garden"),
  );
  const receiveKey = randomUUID();
  const copies = await Promise.all(
    [1, 2].map(() =>
      c.op(
        "transfer.receive",
        { id: row.id, version: row.version },
        c.user(),
        receiveKey,
      ),
    ),
  );
  assert.ok(copies.every((r) => r.status === "received"));
  assert.equal(
    qty(await c.store.read(), "kavora-garden"),
    qty(initial, "kavora-garden") + 200,
  );
  await assert.rejects(c.op("transfer.receive", { id: row.id, version: 2 }), {
    status: 409,
  });
});

test("Không xuất phần kho giữ cho order; lỗi rollback phiếu và mọi dòng kho", async () => {
  const c = fixture();
  await c.run("order.create", {
    tableId: "t4",
    items: [{ productId: "p1", quantity: 1 }],
  });
  const before = await c.store.read();
  const coffee = before.ingredients.find((g) => g.id === "g1");
  const row = await c.op("transfer.create", {
    fromShopId: "gian-hang",
    toShopId: "kavora-garden",
    note: "Thử giữ chỗ",
    lines: [{ sku: "NL001", quantity: coffee.stock }],
  });
  await assert.rejects(c.op("transfer.dispatch", { id: row.id, version: 1 }), {
    status: 409,
  });
  const after = await c.store.read();
  assert.equal(
    after.ingredients.find((g) => g.id === "g1").stock,
    coffee.stock,
  );
  assert.equal(after.movements.length, before.movements.length);
  assert.equal(after.transfers[0].status, "draft");
});

test("Hủy phiếu đang chuyển hoàn đúng kho nguồn, người ngoài phạm vi không nhận hộ", async () => {
  const c = fixture(),
    before = await c.store.read();
  let row = await c.op("transfer.create", {
    fromShopId: "gian-hang",
    toShopId: "kavora-garden",
    note: "Thử hoàn kho",
    lines: [{ sku: "NL001", quantity: 100 }],
  });
  row = await c.op("transfer.dispatch", { id: row.id, version: 1 });
  await assert.rejects(
    c.op("transfer.receive", { id: row.id, version: 2 }, c.user("stock")),
    {
      status: 403,
    },
  );
  await c.op("transfer.cancel", {
    id: row.id,
    version: 2,
    reason: "Không giao nữa",
  });
  assert.deepEqual((await c.store.read()).ingredients, before.ingredients);
});

test("Công thức đồng bộ theo SKU/đơn vị; thiếu một nguyên liệu rollback tất cả chi nhánh", async () => {
  const c = fixture();
  const version = await c.op("recipe.publish", {
    productId: "p1",
    shopIds: ["gian-hang", "kavora-garden"],
  });
  assert.equal(version.version, 1);
  await c.store.transact((s) => {
    s.ingredients.find((g) => g.id === "garden-g1").unit = "kg";
  });
  const before = await c.store.read();
  await assert.rejects(
    c.op("recipe.publish", {
      productId: "p1",
      shopIds: ["gian-hang", "kavora-garden"],
    }),
    { status: 422 },
  );
  assert.deepEqual((await c.store.read()).recipes, before.recipes);
  assert.equal((await c.store.read()).recipeVersions.length, 1);
});

test("Điểm toàn chuỗi + voucher: dùng một lần, cộng điểm theo số thực thu", async () => {
  const c = fixture(),
    member = c.state.members[0],
    initial = member.points;
  const voucher = await c.op("member.redeem", {
    memberId: member.id,
    points: 50,
  });
  const body = await served(c, "kavora-garden");
  const invoice = await c.run(
    "order.pay",
    {
      ...body,
      method: "cash",
      received: 100000,
      customerId: "garden-cst001",
      voucherCode: voucher.code,
    },
    c.user("manager", "kavora-garden"),
  );
  const state = await c.store.read();
  assert.equal(invoice.total, invoice.subtotal - 5000);
  assert.equal(
    state.members[0].points,
    initial - 50 + Math.floor(invoice.total / 10000),
  );
  assert.ok(
    state.customers
      .filter((x) => x.memberId === member.id)
      .every((x) => x.points === state.members[0].points),
  );
  assert.equal(state.vouchers[0].status, "used");
  const next = await served(c);
  await assert.rejects(
    c.run("order.pay", {
      ...next,
      method: "cash",
      received: 100000,
      customerId: "cst001",
      voucherCode: voucher.code,
    }),
    { status: 409 },
  );
});

test("Voucher giữ theo phiên QR xuyên chi nhánh; hủy phiên trả quyền sử dụng", async () => {
  const c = fixture(),
    voucher = await c.op("member.redeem", {
      memberId: c.state.members[0].id,
      points: 50,
    });
  const bodyA = {
    ...(await served(c)),
    customerId: "cst001",
    voucherCode: voucher.code,
  };
  const bodyB = {
    ...(await served(c, "kavora-garden")),
    customerId: "garden-cst001",
    voucherCode: voucher.code,
  };
  const a = await c.payments.create(c.user(), bodyA, randomUUID());
  await assert.rejects(
    c.payments.create(c.user("manager", "kavora-garden"), bodyB, randomUUID()),
    {
      status: 409,
    },
  );
  await assert.rejects(
    c.run(
      "order.pay",
      { ...bodyB, method: "cash", received: 100000 },
      c.user("manager", "kavora-garden"),
    ),
    { status: 409 },
  );
  await c.payments.cancel(c.user(), a.id);
  const b = await c.payments.create(
    c.user("manager", "kavora-garden"),
    bodyB,
    randomUUID(),
  );
  const result = await c.payments.simulate(
    c.user("manager", "kavora-garden"),
    b.id,
    "matched",
    randomUUID(),
  );
  assert.equal(result.payment.status, "paid");
  assert.equal((await c.store.read()).vouchers[0].status, "used");
});

test("Không đổi âm điểm hoặc gộp nhầm khách; dữ liệu khách của chuỗi khác không bị thay đổi", async () => {
  const c = fixture();
  const member = await c.op("member.create", {
    name: "Khách mới",
    phone: "+84901112233",
  });
  assert.equal(member.phone, "0901112233");
  assert.equal(
    (await c.store.read()).customers.filter((x) => x.memberId === member.id)
      .length,
    2,
  );
  await assert.rejects(
    c.op("member.create", { name: "Khách trùng", phone: "0901112233" }),
    {
      status: 409,
    },
  );
  await assert.rejects(
    c.op("member.redeem", { memberId: member.id, points: 50 }),
    { status: 409 },
  );
  assert.equal(
    (await c.store.read()).members.find((m) => m.id === member.id).points,
    0,
  );
});

test("Chấm công dùng giờ server, một ca mở, không tự duyệt; lương chỉ tính ca đã duyệt", async () => {
  const c = fixture(),
    cashier = c.user("cashier");
  const row = await c.op(
    "shift.in",
    { shopId: "gian-hang", inAt: "2000-01-01" },
    cashier,
  );
  assert.ok(Date.parse(row.inAt) > Date.now() - 5000);
  await assert.rejects(c.op("shift.in", { shopId: "gian-hang" }, cashier), {
    status: 409,
  });
  await assert.rejects(c.op("shift.in", { shopId: "kavora-garden" }, cashier), {
    status: 403,
  });
  await c.store.transact((s) => {
    s.shifts.find((r) => r.id === row.id).inAt = new Date(
      Date.now() - 3600000,
    ).toISOString();
  });
  const out = await c.op(
    "shift.out",
    { id: row.id, breakMinutes: 10 },
    cashier,
  );
  assert.equal(out.minutes, 50);
  await assert.rejects(c.op("shift.approve", { id: row.id }, cashier), {
    status: 403,
  });
  await c.op("shift.approve", { id: row.id });
  const month = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 7);
  const payroll = await c.operations.payroll(c.user(), month);
  assert.equal(payroll.total, 25000);
  await c.op("staff.rate", { userId: cashier.id, hourlyRate: 40000 });
  assert.equal((await c.operations.payroll(c.user(), month)).total, 25000);
});

test("Đơn ngoài vào bếp một lần, chỉ gọi tài xế sau chuẩn bị; giao xong chưa tự thu tiền", async () => {
  const c = fixture();
  const input = {
    provider: "grabfood_demo",
    externalId: "GRAB-DEMO-001",
    customerName: "Minh Anh",
    phone: "0901000001",
    address: "25 Nguyễn Văn Cừ",
    items: [{ productId: "p1", quantity: 1 }],
  };
  const initial = await c.store.read();
  let row = await c.op("delivery.import", input);
  assert.equal((await c.op("delivery.import", input)).id, row.id);
  assert.equal((await c.store.read()).orders.length, initial.orders.length + 1);
  await assert.rejects(
    c.op("delivery.import", { ...input, address: "Địa chỉ khác" }),
    {
      status: 409,
    },
  );
  await assert.rejects(
    c.op("delivery.dispatch", {
      id: row.id,
      version: 1,
      carrier: "ahamove_demo",
      distanceKm: 3,
    }),
    { status: 409 },
  );
  let order = (await c.store.read()).orders.find((o) => o.id === row.orderId);
  for (const status of ["preparing", "ready"]) {
    order = await c.run("item.status", {
      orderId: order.id,
      version: order.version,
      itemId: order.items[0].id,
      status,
    });
  }
  row = await c.op("delivery.dispatch", {
    id: row.id,
    version: 1,
    carrier: "ahamove_demo",
    distanceKm: 3,
  });
  assert.equal(row.fee, 20000);
  row = await c.op("delivery.advance", { id: row.id, version: row.version });
  row = await c.op("delivery.advance", { id: row.id, version: row.version });
  assert.equal(row.status, "delivered");
  const state = await c.store.read();
  assert.equal(
    state.orders.find((o) => o.id === row.orderId).items[0].status,
    "served",
  );
  assert.equal(state.invoices.length, initial.invoices.length);
});

test("Hàng đợi dịch vụ retry có kiểm soát, không phát hành lại yêu cầu hoàn tất", async () => {
  const c = fixture(),
    invoice = c.state.invoices[0];
  const input = {
    kind: "einvoice",
    provider: "vnpt_demo",
    invoiceId: invoice.id,
  };
  let row = await c.op("job.enqueue", input);
  assert.equal((await c.op("job.enqueue", input)).id, row.id);
  row = await c.op("job.process", {
    id: row.id,
    version: 1,
    scenario: "failure",
  });
  row = await c.op("job.process", {
    id: row.id,
    version: 2,
    scenario: "success",
  });
  assert.equal(row.attempts, 2);
  assert.match(row.message, /mô phỏng/);
  await assert.rejects(
    c.op("job.process", { id: row.id, version: 3, scenario: "success" }),
    {
      status: 409,
    },
  );
  await assert.rejects(
    c.op("job.enqueue", input, c.user("manager", "kavora-garden")),
    {
      status: 404,
    },
  );
});

test("Gửi bù nháp chống lặp, giá thay đổi và bàn bận được giữ thành xung đột", async () => {
  const c = fixture(),
    product = c.state.products.find((p) => p.id === "p1");
  const input = {
    tableId: "t4",
    items: [{ productId: "p1", quantity: 1, expectedPrice: product.price }],
  };
  const key = randomUUID(),
    order = await c.op("edge.order", input, c.user(), key);
  assert.equal((await c.op("edge.order", input, c.user(), key)).id, order.id);
  await assert.rejects(c.op("edge.order", input), { status: 409 });
  await c.store.transact((s) => {
    s.products.find((p) => p.id === "p1").price++;
  });
  await assert.rejects(c.op("edge.order", { ...input, tableId: "t5" }), {
    status: 409,
  });
  assert.equal(
    (await c.store.read()).tables.find((t) => t.id === "t5").status,
    "available",
  );
});

test("Báo cáo, tổng đài thử và bootstrap không lộ quán ngoài phạm vi", async () => {
  const c = fixture(),
    data = await c.operations.analytics(c.user(), "2020-01-01", "2030-12-31");
  assert.equal(data.count, 12);
  assert.equal(data.branches.length, 2);
  const garden = await c.operations.analytics(
    c.user("manager", "kavora-garden"),
    "2020-01-01",
    "2030-12-31",
  );
  assert.equal(garden.count, 0);
  assert.equal(garden.branches.length, 1);
  await assert.rejects(
    c.operations.analytics(c.user("waiter"), "2020-01-01", "2030-12-31"),
    {
      status: 403,
    },
  );
  assert.equal(
    (
      await c.operations.lookup(
        c.user("manager", "kavora-garden"),
        "0901000001",
      )
    ).invoices.length,
    0,
  );
  const waiter = view(await c.store.read(), c.user("waiter"));
  assert.equal(waiter.operationsDemo, true);
  assert.equal(waiter.vouchers.length, 0);
});

test("HTTP API vận hành kiểm tra đăng nhập, vai trò, idempotency và không chạy SQL", async () => {
  const c = fixture(),
    realtime = { notify() {}, mode: "sse" };
  const app = createApp(c.store, realtime, env);
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const headers = {
    Authorization: `Bearer ${signToken(c.user(), env.JWT_SECRET)}`,
    "Content-Type": "application/json",
  };
  try {
    assert.equal((await fetch(`${base}/api/operations`)).status, 401);
    const result = await fetch(`${base}/api/operations`, { headers });
    assert.equal(result.status, 200);
    assert.equal((await result.json()).mode, "demo");
    const body = JSON.stringify({
      memberId: c.state.members[0].id,
      points: 50,
    });
    const noKey = await fetch(`${base}/api/operations/commands/member.redeem`, {
      method: "POST",
      headers,
      body,
    });
    assert.equal(noKey.status, 422);
    const created = await fetch(
      `${base}/api/operations/commands/member.redeem`,
      {
        method: "POST",
        headers: { ...headers, "Idempotency-Key": randomUUID() },
        body,
      },
    );
    assert.equal(created.status, 200);
    assert.equal(
      (await fetch(`${base}/api/operations/payroll?month=2026-99`, { headers }))
        .status,
      422,
    );
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
  await assert.rejects(
    new OperationsService(c.store, { STORAGE: "sql" }).snapshot(c.user()),
    {
      status: 503,
    },
  );
});

test("Làm việc chéo chi nhánh không cấp thêm quyền dữ liệu bán hàng", async () => {
  const c = fixture(),
    cashier = c.user("cashier");
  await c.op("staff.assign", {
    userId: cashier.id,
    shopIds: ["gian-hang", "kavora-garden"],
  });
  const snapshot = await c.operations.snapshot(cashier);
  assert.equal(snapshot.workShopIds.length, 2);
  assert.equal(snapshot.branches.filter((b) => b.accessible).length, 1);
  const shift = await c.op("shift.in", { shopId: "kavora-garden" }, cashier);
  assert.equal(shift.shopId, "kavora-garden");
  await assert.rejects(
    c.op(
      "staff.assign",
      { userId: cashier.id, shopIds: ["kavora-garden"] },
      cashier,
    ),
    { status: 403 },
  );
});

test("Sửa hồ sơ thành viên đồng bộ các chi nhánh; danh mục trùng SKU chưa liên kết bị chặn", async () => {
  const c = fixture(),
    member = c.state.members[0];
  await c.op("member.update", {
    id: member.id,
    name: "Minh Anh mới",
    phone: "0901999999",
  });
  const customers = (await c.store.read()).customers.filter(
    (x) => x.memberId === member.id,
  );
  assert.equal(customers.length, 2);
  assert.ok(customers.every((x) => x.phone === "0901999999"));
  await assert.rejects(
    c.run("customer.save", {
      id: "cst001",
      name: "Tên không đồng bộ",
      phone: "0901999999",
    }),
    { status: 409 },
  );
  await c.store.transact((s) => {
    s.ingredients.find((g) => g.id === "garden-g1").catalogKey =
      "another-ingredient";
  });
  await assert.rejects(
    c.op("transfer.create", {
      fromShopId: "gian-hang",
      toShopId: "kavora-garden",
      note: "Không được ghép nhầm",
      lines: [{ sku: "NL001", quantity: 10 }],
    }),
    { status: 422 },
  );
});

test("Bốn kênh ví thử dùng cùng quy trình đối soát, trả rõ gateway giả lập", async () => {
  const c = fixture();
  for (const [index, gateway] of [
    "momo_demo",
    "zalopay_demo",
    "vnpay_demo",
    "casso_demo",
  ].entries()) {
    const body = {
      ...(await served(c, "gian-hang", `t${index + 4}`)),
      gateway,
    };
    const payment = await c.payments.create(c.user(), body, randomUUID());
    assert.equal(payment.gateway, gateway);
    assert.equal(payment.mode, "demo");
    const result = await c.payments.simulate(
      c.user(),
      payment.id,
      "matched",
      randomUUID(),
    );
    assert.equal(result.payment.status, "paid");
  }
});
