import {
  randomBytes,
  scryptSync,
  timingSafeEqual,
  createHmac,
} from "node:crypto";
export const roles = [
  "admin",
  "manager",
  "cashier",
  "waiter",
  "kitchen",
  "stock",
  "accountant",
];
export const permissions = {
  // Quản trị hệ thống không xem chat nội bộ của từng quán.
  admin: ["system_admin"],

  manager: [
    "catalog",
    "tables",
    "order",
    "prepare",
    "serve",
    "pay",
    "invoices",
    "report",
    "stock",
    "users",
    "cancel",
    "discount",
    "cashbook",
    "cashbook_write",
    "chat",
  ],

  cashier: ["order", "serve", "pay", "invoices", "chat"],

  waiter: ["order", "serve", "chat"],

  kitchen: ["prepare", "chat"],

  stock: ["stock", "chat"],

  accountant: ["report", "invoices", "cashbook", "chat"],
};
export class AppError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
export function requirePermission(user, p) {
  if (!permissions[user.role]?.includes(p))
    throw new AppError(403, "Bạn không có quyền thực hiện thao tác này.");
}
export function hashPassword(password) {
  const salt = randomBytes(16).toString("hex");
  return `${salt}:${scryptSync(password, salt, 64).toString("hex")}`;
}
export function checkPassword(password, hash) {
  try {
    const [salt, key] = hash.split(":");
    const a = Buffer.from(key, "hex");
    const b = scryptSync(password, salt, 64);
    return a.length === b.length && timingSafeEqual(a, b);
  } catch {
    return false;
  }
}
function signPayload(payload, secret) {
  const enc = (x) => Buffer.from(JSON.stringify(x)).toString("base64url");
  const s = `${enc({ alg: "HS256", typ: "JWT" })}.${enc(payload)}`;
  return `${s}.${createHmac("sha256", secret).update(s).digest("base64url")}`;
}

export function signToken(user, secret) {
  return signPayload(
    {
      kind: "user",
      sub: user.id,
      sid: user.shopId ?? null,
      ver: user.tokenVersion,
      exp: Math.floor(Date.now() / 1000) + 28800,
    },
    secret,
  );
}

export function signShopToken(shop, secret) {
  return signPayload(
    {
      kind: "shop",
      sub: shop.id,
      ver: shop.tokenVersion ?? 0,
      // Thiết bị nhớ gian hàng tối đa 90 ngày, vẫn cần mật khẩu nhân viên.
      exp: Math.floor(Date.now() / 1000) + 90 * 86400,
    },
    secret,
  );
}
export function verifyToken(token, secret) {
  try {
    const [h, p, s, ...extra] = token.split(".");
    const expected = createHmac("sha256", secret).update(`${h}.${p}`).digest();
    const given = Buffer.from(s, "base64url");
    if (
      extra.length ||
      given.length !== expected.length ||
      !timingSafeEqual(given, expected)
    )
      throw Error();
    const header = JSON.parse(Buffer.from(h, "base64url"));
    const payload = JSON.parse(Buffer.from(p, "base64url"));
    if (header.alg !== "HS256" || payload.exp <= Date.now() / 1000)
      throw Error();
    return payload;
  } catch {
    throw new AppError(401, "Phiên đăng nhập hết hạn. Vui lòng đăng nhập lại.");
  }
}

export function verifyUserToken(token, secret) {
  const claims = verifyToken(token, secret);
  if (claims.kind && claims.kind !== "user") {
    throw new AppError(401, "Phiên đăng nhập tài khoản không hợp lệ.");
  }
  return claims;
}

export function verifyShopToken(token, secret) {
  const claims = verifyToken(token, secret);
  if (claims.kind !== "shop") {
    throw new AppError(401, "Phiên gian hàng không hợp lệ.");
  }
  return claims;
}
export const publicUser = (u) => ({
  id: u.id,
  username: u.username,
  name: u.name,
  role: u.role,
  active: u.active,
  shopId: u.shopId ?? null,
});
