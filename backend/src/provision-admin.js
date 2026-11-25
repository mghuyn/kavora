import { randomUUID } from "node:crypto";
import { SqlStore } from "./sql-store.js";
import { hashPassword } from "./security.js";

const username = process.env.ADMIN_USERNAME?.trim().toLowerCase();
const name = process.env.ADMIN_NAME?.trim();
const password = process.env.ADMIN_PASSWORD;
if (
  !username ||
  !/^[a-z0-9_.-]{3,50}$/.test(username) ||
  !name ||
  name.length > 120 ||
  !password ||
  password.length < 12 ||
  password.length > 128
)
  throw Error(
    "Cấu hình ADMIN_USERNAME, ADMIN_NAME, ADMIN_PASSWORD (ít nhất 12 ký tự) trong .env.",
  );

const store = await SqlStore.connect();
try {
  await store.transact((s) => {
    if (s.users.some((u) => u.role === "admin"))
      throw Error("Đã có quản trị viên. Không tạo thêm bằng lệnh khởi tạo.");
    if (s.users.some((u) => !u.shopId && u.username === username))
      throw Error("Tên đăng nhập quản trị đã được sử dụng.");
    s.users.push({
      id: randomUUID(),
      shopId: null,
      username,
      name,
      role: "admin",
      passwordHash: hashPassword(password),
      active: true,
      tokenVersion: 0,
    });
    s.revision++;
  });
  console.log("Đã tạo tài khoản quản trị viên hệ thống.");
} finally {
  await store.close();
}
