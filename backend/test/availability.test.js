import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";

import { sampleState } from "../src/data.js";
import { MemoryStore } from "../src/store.js";
import { execute, view } from "../src/domain.js";

test("Giữ chỗ khi nhận món, chỉ trừ kho khi bếp bắt đầu", async () => {
  const store = new MemoryStore(sampleState());
  const user = (role) => store.state.users.find((u) => u.role === role);
  const run = (name, data, role) =>
    execute(store, user(role), name, data, randomUUID());

  const order = await run(
    "order.create",
    {
      tableId: "t1",
      items: [{ productId: "p1", quantity: 100 }],
    },
    "waiter",
  );

  let state = await store.read();
  assert.equal(state.ingredients[1].stock, 3000);
  assert.equal(view(state, user("manager")).products[0].availablePortions, 0);

  await assert.rejects(
    run(
      "order.create",
      {
        tableId: "t2",
        items: [{ productId: "p1", quantity: 1 }],
      },
      "waiter",
    ),
    (error) => error.status === 409,
  );

  assert.equal((await store.read()).orders.length, 1);
  await run(
    "item.status",
    {
      orderId: order.id,
      itemId: order.items[0].id,
      version: order.version,
      status: "preparing",
    },
    "kitchen",
  );
  state = await store.read();
  assert.equal(state.ingredients[1].stock, 0);
  assert.equal(state.movements.filter((m) => m.delta < 0).length, 2);
});

test("Không cho xuất kho phần nguyên liệu đã hứa với khách", async () => {
  const store = new MemoryStore(sampleState());
  const waiter = store.state.users.find((u) => u.role === "waiter");
  const stockUser = store.state.users.find((u) => u.role === "stock");
  await execute(
    store,
    waiter,
    "order.create",
    {
      tableId: "t1",
      items: [{ productId: "p1", quantity: 2 }],
    },
    randomUUID(),
  );
  await assert.rejects(
    execute(
      store,
      stockUser,
      "stock.adjust",
      {
        ingredientId: "g2",
        delta: -2990,
        reason: "Xuất thử",
      },
      randomUUID(),
    ),
    (error) => error.status === 409,
  );
  assert.equal((await store.read()).ingredients[1].stock, 3000);
});
