import { MemoryStore } from "./store.js";
import { emptyState, sampleCatalogState, sampleState } from "./data.js";
import { SqlStore } from "./sql-store.js";
import { Realtime } from "./realtime.js";
import { createApp } from "./app.js";
const env = process.env;
if (!["demo", "sql"].includes(env.STORAGE ?? "demo"))
  throw Error("STORAGE must be demo or sql");
const store =
  env.STORAGE === "sql"
    ? await SqlStore.connect()
    : new MemoryStore(
        env.DEMO_SAMPLE === "true"
          ? sampleState()
          : env.DEMO_CATALOG === "false"
            ? emptyState()
            : sampleCatalogState(),
      );
const realtime = new Realtime(store);
await realtime.start();
const app = createApp(store, realtime);
const server = app.listen(Number(env.PORT ?? 3000), env.HOST ?? "0.0.0.0", () =>
  console.log(
    `BeanFlow API :${env.PORT ?? 3000} | ${env.STORAGE ?? "demo"} | ${realtime.mode}`,
  ),
);
if (env.STORAGE !== "sql" && env.DEMO_SAMPLE === "true")
  console.log(
    "DEMO: data resets on restart. Accounts: admin/manager/cashier/waiter/kitchen/stock, password BeanFlow@123.",
  );
else if (env.STORAGE !== "sql" && env.DEMO_CATALOG !== "false")
  console.log(
    "DEMO: có món, bàn, nguyên liệu mẫu. Hãy đăng ký chủ và tạo gian hàng; dữ liệu sẽ mất khi tắt API.",
  );
for (const signal of ["SIGINT", "SIGTERM"])
  process.on(signal, () =>
    server.close(async () => {
      await realtime.stop();
      await store.close?.();
      process.exit(0);
    }),
  );
