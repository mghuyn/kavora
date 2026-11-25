import { MemoryStore } from "./store.js";
import { emptyState } from "./data.js";
import { demoShowcaseState } from "./demo-showcase.js";
import { SqlStore } from "./sql-store.js";
import { Realtime } from "./realtime.js";
import { createApp } from "./app.js";

const storage = process.env.STORAGE ?? "demo";
if (storage !== "demo" && storage !== "sql") {
  throw new Error("STORAGE chỉ nhận demo hoặc sql.");
}

// SQL là dữ liệu thật; demo chỉ dùng khi muốn xem giao diện mà chưa nối SQL.
let store;
if (storage === "sql") {
  store = await SqlStore.connect();
} else {
  const showCatalog = process.env.DEMO_CATALOG !== "false";
  const sampleAccounts = process.env.DEMO_SAMPLE === "true";
  const data = showCatalog ? demoShowcaseState(sampleAccounts) : emptyState();
  store = new MemoryStore(data);
}

const realtime = new Realtime(store);
await realtime.start();

const app = createApp(store, realtime);
const port = Number(process.env.PORT ?? 3000);
const host = process.env.HOST ?? "0.0.0.0";

const server = app.listen(port, host, () => {
  console.log(`KAVORA API chạy tại http://localhost:${port}`);
  console.log(`Lưu trữ: ${storage} | Đồng bộ: ${realtime.mode}`);

  if (storage === "demo") {
    console.log("Dữ liệu demo sẽ mất khi tắt backend.");
  }
});

// Đóng kết nối gọn khi dừng backend bằng Ctrl+C.
async function shutdown() {
  server.close(async () => {
    await realtime.stop();
    await store.close?.();
    process.exit(0);
  });
}

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);
