import { SqlStore } from "./sql-store.js";
import { sampleState } from "./data.js";
const password = process.env.SEED_PASSWORD;
if (!password || password.length < 10)
  throw Error("Đặt SEED_PASSWORD ít nhất 10 ký tự trong .env.");
const store = await SqlStore.connect();
try {
  await store.transact((s) => {
    if (s.users.length)
      throw Error("Database đã có tài khoản. Seed không ghi đè dữ liệu.");
    const sample = sampleState(password);
    // BACPAC import already populated catalog: create accounts without overwriting it.
    if (s.products.length || s.tables.length || s.ingredients.length) {
      s.users = sample.users;
      s.shops = sample.shops;
      s.revision++;
    } else Object.assign(s, sample);
  });
  console.log(
    "Seed thành công: admin, manager, cashier, waiter, kitchen, stock, accountant.",
  );
} finally {
  await store.close();
}
