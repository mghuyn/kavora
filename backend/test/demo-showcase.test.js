import test from "node:test";
import assert from "node:assert/strict";
import { demoShowcaseState } from "../src/demo-showcase.js";
import { checkReservation } from "../src/availability.js";
import { shopState } from "../src/tenancy.js";
import { checkPassword } from "../src/security.js";

test("KAVORA demo có đủ dữ liệu để thử các luồng chính", () => {
  const global = demoShowcaseState(true);
  const state = shopState(global, "gian-hang");
  assert.equal(global.shops.length, 2);
  assert.equal(shopState(global, "kavora-garden").products.length, 40);
  assert.equal(checkReservation(shopState(global, "kavora-garden")), null);

  assert.equal(state.products.length, 40);
  assert.equal(state.ingredients.length, 40);
  assert.equal(state.recipes.length, 104);
  assert.equal(state.tables.length, 20);
  assert.equal(state.customers.length, 12);
  assert.equal(state.invoices.length, 12);
  assert.equal(state.orders.length, 3);

  assert.equal(state.shops[0].code, "KAVORA-DEMO");
  assert.equal(state.shops[0].name, "KAVORA Coffee & Kitchen");
  assert.equal(checkPassword("Kavora@123", state.shops[0].passwordHash), true);
  assert.equal(
    checkPassword("wrong-password", state.shops[0].passwordHash),
    false,
  );
  assert.equal(checkReservation(state), null);

  const stockLevels = state.ingredients.map((ingredient) => {
    if (ingredient.stock < ingredient.threshold) return "low";
    if (ingredient.stock === ingredient.threshold) return "enough";
    return "extra";
  });
  assert.ok(stockLevels.includes("low"));
  assert.ok(stockLevels.includes("enough"));
  assert.ok(stockLevels.includes("extra"));
});
