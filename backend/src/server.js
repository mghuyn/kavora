import { MemoryStore } from "./store.js";
import { emptyState } from "./data.js";
import { demoShowcaseState } from "./demo-showcase.js";
import { SqlStore } from "./sql-store.js";
import { Realtime } from "./realtime.js";
import { createApp } from "./app.js";
import { startSepayInbox } from "./sepay-inbox.js";

const storage = process.env.STORAGE ?? "demo";
if (!["demo", "sql"].includes(storage)) {
  throw new Error("STORAGE phải là demo hoặc sql.");
}
if (process.env.PAYMENT_MODE === "sepay_live" && storage !== "sql") {
  throw new Error(
    "SePay Live cần STORAGE=sql; dữ liệu RAM không được dùng để nhận tiền thật.",
  );
}

let store;
if (storage === "sql") {
  store = await SqlStore.connect();
} else if (process.env.DEMO_SAMPLE === "true") {
  store = new MemoryStore(demoShowcaseState(true));
} else if (process.env.DEMO_CATALOG === "false") {
  store = new MemoryStore(emptyState());
} else {
  store = new MemoryStore(demoShowcaseState());
}

const realtime = new Realtime(store);
await realtime.start();

const app = createApp(store, realtime);
const stopSepayInbox = startSepayInbox(app.locals.integrations, realtime);
const port = Number(process.env.PORT ?? 3000);
const host = process.env.HOST ?? "0.0.0.0";
const server = app.listen(port, host, () => {
  console.log(`KAVORA API :${port} | ${storage} | ${realtime.mode}`);

  if (
    storage === "demo" &&
    (process.env.DEMO_SAMPLE === "true" || process.env.DEMO_CATALOG !== "false")
  ) {
    console.log("Demo có món, bàn, hóa đơn và một order chờ bếp.");
    console.log("Dữ liệu demo sẽ mất khi tắt API.");
  }
});

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    stopSepayInbox();
    server.close(async () => {
      await realtime.stop();
      await store.close?.();
      process.exit(0);
    });
  });
}
