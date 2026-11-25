import test from "node:test";
import assert from "node:assert/strict";
import { MemoryStore } from "../src/store.js";
import { emptyState, sampleCatalogState, sampleState } from "../src/data.js";
import {
  registerOwner,
  registerShop,
  createShop,
  updateShop,
} from "../src/onboarding.js";
import { checkPassword, permissions } from "../src/security.js";
import { execute, cashbook } from "../src/domain.js";

test("Hai gian hàng dùng trùng username nhưng dữ liệu vẫn tách biệt", async () => {
  const store = new MemoryStore(emptyState());
  const first = await registerShop(store, {
    shopCode: "CAFE-A",
    shopName: "Cà phê A",
    shopType: "cafe",
    shopPassword: "ShopA@2026!",
    ownerName: "Chủ A",
    username: "quanly",
    password: "OwnerA@2026!",
  });
  const second = await registerShop(store, {
    shopCode: "CAFE-B",
    shopName: "Cà phê B",
    shopType: "cafe",
    shopPassword: "ShopB@2026!",
    ownerName: "Chủ B",
    username: "quanly",
    password: "OwnerB@2026!",
  });

  await execute(
    store,
    first.owner,
    "catalog.save",
    { kind: "categories", data: { name: "Món quán A" } },
    "category-shop-a",
  );
  await execute(
    store,
    second.owner,
    "catalog.save",
    { kind: "categories", data: { name: "Món quán B" } },
    "category-shop-b",
  );

  const state = await store.read();
  const firstRows = state.categories.filter(
    (row) => row.shopId === first.shop.id,
  );
  const secondRows = state.categories.filter(
    (row) => row.shopId === second.shop.id,
  );
  assert.deepEqual(
    firstRows.map((row) => row.name),
    ["Món quán A"],
  );
  assert.deepEqual(
    secondRows.map((row) => row.name),
    ["Món quán B"],
  );
});

test("First owner registers once, logs in with distinct password and creates one shop", async () => {
  const store = new MemoryStore(emptyState());
  const owner = await registerOwner(store, {
    name: "Lan",
    username: "LAN",
    password: "Owner@2026!",
  });
  assert.equal(owner.role, "manager");
  assert.ok(checkPassword("Owner@2026!", owner.passwordHash));
  await assert.rejects(
    registerOwner(store, {
      name: "Fake",
      username: "fake",
      password: "Other@2026!",
    }),
    (e) => e.status === 409,
  );
  const shop = await createShop(store, owner, {
    name: "Quán Lan",
    type: "cafe",
    password: "Shop@2026!",
  });
  assert.equal(shop.name, "Quán Lan");
  assert.notEqual((await store.read()).shops[0].passwordHash, "Shop@2026!");
  await assert.rejects(
    createShop(store, owner, {
      name: "Other",
      type: "restaurant",
      password: "Shop@2026!",
    }),
    (e) => e.status === 409,
  );
  await assert.rejects(
    updateShop(store, owner, {
      currentPassword: "wrong",
      name: "New",
      type: "restaurant",
    }),
    (e) => e.status === 403,
  );
  const updated = await updateShop(store, owner, {
    currentPassword: "Shop@2026!",
    name: "Nhà hàng Lan",
    type: "restaurant",
  });
  assert.equal(updated.type, "restaurant");
  assert.equal((await store.read()).outbox.length, 2);
});

test("New owner can run a full sale using demo catalog without precreated accounts", async () => {
  const initial = sampleCatalogState();
  assert.equal(initial.users.length, 0);
  assert.equal(initial.shops.length, 0);
  assert.equal(initial.categories.length, 3);
  assert.equal(initial.products.length, 8);
  assert.equal(initial.tables.length, 12);
  assert.equal(sampleState().users.length, 7); // Chế độ tài khoản mẫu cũ vẫn hoạt động.

  const store = new MemoryStore(initial);
  const owner = await registerOwner(store, {
    name: "Chủ quán",
    username: "chuquan",
    password: "Owner@2026!",
  });
  await createShop(store, owner, {
    name: "Quán thử nghiệp vụ",
    type: "cafe",
    password: "Shop@2026!",
  });
  let order = await execute(
    store,
    owner,
    "order.create",
    { tableId: "t1", items: [{ productId: "p1", quantity: 1 }] },
    "demo-order",
  );
  for (const status of ["preparing", "ready", "served"])
    order = await execute(
      store,
      owner,
      "item.status",
      {
        orderId: order.id,
        itemId: order.items[0].id,
        version: order.version,
        status,
      },
      `demo-${status}`,
    );
  const invoice = await execute(
    store,
    owner,
    "order.pay",
    {
      orderId: order.id,
      version: order.version,
      method: "cash",
      received: 50000,
    },
    "demo-pay",
  );
  assert.equal(invoice.total, 32000);
  assert.equal((await store.read()).ingredients[0].stock, 4980);
  assert.equal((await store.read()).invoices.length, 1);
});

test("Manager can issue staff accounts but cannot grant platform administrator", async () => {
  const store = new MemoryStore(emptyState());
  const owner = await registerOwner(store, {
    name: "Lan",
    username: "lan",
    password: "Owner@2026!",
  });
  await createShop(store, owner, {
    name: "Quán Lan",
    type: "cafe",
    password: "Shop@2026!",
  });
  assert.ok(permissions.manager.includes("users"));
  await assert.rejects(
    execute(
      store,
      owner,
      "user.save",
      {
        username: "hacker",
        name: "Hacker",
        role: "admin",
        password: "Strong@2026!",
      },
      "create-admin",
    ),
    (e) => e.status === 403,
  );
  const cashier = await execute(
    store,
    owner,
    "user.save",
    {
      username: "thu.ngan",
      name: "Thu ngân",
      role: "cashier",
      password: "Strong@2026!",
    },
    "create-cashier",
  );
  assert.equal(cashier.role, "cashier");
  assert.ok(
    checkPassword("Strong@2026!", (await store.read()).users[1].passwordHash),
  );
  const secondManager = await execute(
    store,
    owner,
    "user.save",
    {
      username: "manager2",
      name: "Quản lý ca",
      role: "manager",
      password: "Strong@2026!",
    },
    "manager-two",
  );
  const other = (await store.read()).users.find(
    (u) => u.id === secondManager.id,
  );
  await assert.rejects(
    execute(
      store,
      other,
      "user.save",
      {
        id: owner.id,
        username: "lan",
        name: "Lan",
        role: "manager",
        password: "TakeOver@2026!",
      },
      "change-owner-pw",
    ),
    (e) => e.status === 403,
  );
  await assert.rejects(
    execute(
      store,
      owner,
      "user.save",
      {
        id: owner.id,
        username: "lan",
        name: "Lan",
        role: "waiter",
      },
      "change-owner",
    ),
    (e) => e.status === 409,
  );
});

test("Customer is linked to settled invoice and receives points once", async () => {
  const store = new MemoryStore(emptyState());
  const owner = await registerOwner(store, {
    name: "Lan",
    username: "lan",
    password: "Owner@2026!",
  });
  await createShop(store, owner, {
    name: "Quán Lan",
    type: "cafe",
    password: "Shop@2026!",
  });
  await execute(
    store,
    owner,
    "catalog.save",
    {
      kind: "categories",
      data: { name: "Cà phê" },
    },
    "category-1",
  );
  const categoryId = (await store.read()).categories[0].id;
  const p = await execute(
    store,
    owner,
    "catalog.save",
    {
      kind: "products",
      data: { name: "Latte", categoryId, price: 30000 },
    },
    "product-1",
  );
  const ingredient = await execute(
    store,
    owner,
    "catalog.save",
    {
      kind: "ingredients",
      data: { name: "Sữa tươi", unit: "ml", stock: 1000, threshold: 0 },
    },
    "ingredient-1",
  );
  await execute(
    store,
    owner,
    "stock.adjust",
    { ingredientId: ingredient.id, delta: 1000, reason: "Nhập kho ban đầu" },
    "stock-initial",
  );
  await execute(
    store,
    owner,
    "recipe.save",
    { productId: p.id, ingredientId: ingredient.id, quantity: 100 },
    "recipe-1",
  );
  const t = await execute(
    store,
    owner,
    "catalog.save",
    {
      kind: "tables",
      data: { name: "Bàn 01", area: "Tầng trệt", capacity: 4 },
    },
    "table-01",
  );
  const customer = await execute(
    store,
    owner,
    "customer.save",
    {
      name: "Khách A",
      phone: "0912345678",
    },
    "customer-1",
  );
  let order = await execute(
    store,
    owner,
    "order.create",
    {
      tableId: t.id,
      items: [{ productId: p.id, quantity: 2 }],
    },
    "order-01",
  );
  for (const status of ["preparing", "ready", "served"])
    order = await execute(
      store,
      owner,
      "item.status",
      {
        orderId: order.id,
        itemId: order.items[0].id,
        version: order.version,
        status,
      },
      `step-${status}`,
    );
  const invoice = await execute(
    store,
    owner,
    "order.pay",
    {
      orderId: order.id,
      version: order.version,
      customerId: customer.id,
      method: "cash",
      received: 60000,
    },
    "payment-1",
  );
  assert.equal(invoice.customerId, customer.id);
  assert.equal((await store.read()).customers[0].points, 6);
  assert.equal((await store.read()).customers[0].totalSpent, 60000);
  await assert.rejects(
    execute(
      store,
      owner,
      "order.pay",
      {
        orderId: order.id,
        version: order.version,
        customerId: customer.id,
        method: "cash",
        received: 60000,
      },
      "payment-2",
    ),
    (e) => e.status === 409,
  );
  assert.equal((await store.read()).customers[0].points, 6);
});

test("Stock receipt and count are atomic; over-issue cannot make stock negative", async () => {
  const store = new MemoryStore(emptyState());
  const owner = await registerOwner(store, {
    name: "Lan",
    username: "lan",
    password: "Owner@2026!",
  });
  await createShop(store, owner, {
    name: "Quán Lan",
    type: "cafe",
    password: "Shop@2026!",
  });
  const ingredient = await execute(
    store,
    owner,
    "catalog.save",
    {
      kind: "ingredients",
      data: { name: "Sữa", unit: "ml", threshold: 100 },
    },
    "new-ingredient",
  );
  await execute(
    store,
    owner,
    "stock.document",
    {
      kind: "receipt",
      reference: "PNK-0001",
      note: "Nhập hàng",
      lines: [{ ingredientId: ingredient.id, quantity: 500.5 }],
    },
    "receipt-0001",
  );
  assert.equal((await store.read()).ingredients[0].stock, 500.5);
  await assert.rejects(
    execute(
      store,
      owner,
      "stock.adjust",
      {
        ingredientId: ingredient.id,
        delta: 0.0001,
        reason: "Sai độ chính xác",
      },
      "stock-decimals",
    ),
    (e) => e.status === 422,
  );
  const before = await store.read();
  await assert.rejects(
    execute(
      store,
      owner,
      "stock.document",
      {
        kind: "issue",
        reference: "PXK-0001",
        note: "Xuất hàng",
        lines: [{ ingredientId: ingredient.id, quantity: 501 }],
      },
      "issue-0001",
    ),
    (e) => e.status === 409,
  );
  assert.deepEqual(await store.read(), before);
  await execute(
    store,
    owner,
    "stock.document",
    {
      kind: "count",
      reference: "KK-00001",
      note: "Kiểm kê cuối ca",
      lines: [{ ingredientId: ingredient.id, quantity: 450 }],
    },
    "count-0001",
  );
  assert.equal((await store.read()).stockDocs.at(-1).items[0].changeQty, -50.5);
  assert.equal((await store.read()).ingredients[0].stock, 450);
});

test("Cashbook includes settled invoices once and manual expenses without changing revenue", async () => {
  const store = new MemoryStore(emptyState());
  const owner = await registerOwner(store, {
    name: "Lan",
    username: "lan",
    password: "Owner@2026!",
  });
  await createShop(store, owner, {
    name: "Quán Lan",
    type: "cafe",
    password: "Shop@2026!",
  });
  const expense = await execute(
    store,
    owner,
    "cash.record",
    {
      kind: "expense",
      category: "Điện nước",
      amount: 40000,
      method: "cash",
      note: "Tháng 10",
    },
    "expense-01",
  );
  const state = await store.read();
  state.invoices.push({
    id: "invoice-01",
    number: "BF-01",
    tableName: "Bàn 1",
    orderId: "order-01",
    userId: owner.id,
    createdAt: new Date().toISOString(),
    subtotal: 60000,
    discount: 0,
    total: 60000,
    method: "cash",
    received: 60000,
    change: 0,
    customerId: null,
    items: [],
  });
  const today = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Ho_Chi_Minh",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date());
  const book = cashbook(state, today, today);
  assert.equal(book.income, 60000);
  assert.equal(book.expense, 40000);
  assert.equal(book.balance, 20000);
  assert.equal(book.entries.find((e) => e.id === expense.id).source, "manual");
});
