import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";
import { AppError, checkPassword, requirePermission } from "./security.js";

function encryptionKey(env) {
  const raw = env.PAYMENT_ENCRYPTION_KEY ?? "";
  if (!/^[0-9a-fA-F]{64}$/.test(raw)) {
    throw new AppError(
      503,
      "Backend cần PAYMENT_ENCRYPTION_KEY gồm 64 ký tự hex để lưu khóa webhook.",
    );
  }
  return Buffer.from(raw, "hex");
}

export function encryptCredential(value, env) {
  const iv = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", encryptionKey(env), iv);
  const encrypted = Buffer.concat([
    cipher.update(value, "utf8"),
    cipher.final(),
  ]);
  return [iv, cipher.getAuthTag(), encrypted]
    .map((v) => v.toString("base64url"))
    .join(".");
}

export function decryptCredential(value, env) {
  const [iv, tag, data] = value
    .split(".")
    .map((part) => Buffer.from(part, "base64url"));
  const decipher = createDecipheriv("aes-256-gcm", encryptionKey(env), iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(data), decipher.final()]).toString(
    "utf8",
  );
}

export function liveBase(env) {
  let url;
  try {
    url = new URL(env.PUBLIC_API_URL ?? "https://localhost");
  } catch {
    throw new AppError(503, "PUBLIC_API_URL không hợp lệ.");
  }
  if (
    url.protocol !== "https:" ||
    ["localhost", "127.0.0.1"].includes(url.hostname) ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    url.pathname !== "/"
  ) {
    throw new AppError(
      503,
      "PAYMENT_MODE=sepay_live cần PUBLIC_API_URL là HTTPS công khai.",
    );
  }
  return url.origin;
}

export function publicSource(row, env) {
  if (!row) return { configured: false, mode: env.PAYMENT_MODE ?? "demo" };
  let webhookUrl = null;
  if (env.PUBLIC_API_URL) {
    try {
      webhookUrl = `${liveBase(env)}/webhooks/sepay/${encodeURIComponent(row.shopId)}`;
    } catch {
      // Chưa có HTTPS công khai thì không đưa một URL dễ gây nhầm lẫn cho người quản lý.
    }
  }
  return {
    configured: Boolean(row.credential),
    mode: env.PAYMENT_MODE ?? "demo",
    bankCode: row.bankCode,
    accountNumber: row.accountNumber,
    accountName: row.accountName,
    authType: row.credentialType,
    updatedAt: row.updatedAt,
    webhookUrl,
  };
}

export async function savePaymentSource(store, env, user, body) {
  requirePermission(user, "users");
  const bankCode = String(body.bankCode ?? "")
    .trim()
    .toUpperCase();
  const accountNumber = String(body.accountNumber ?? "").trim();
  const accountName = String(body.accountName ?? "")
    .trim()
    .toUpperCase();
  const credential = body.credential;
  const credentialType = body.authType ?? "hmac";
  if (
    !/^[A-Z0-9]{2,20}$/.test(bankCode) ||
    !/^[0-9]{6,19}$/.test(accountNumber) ||
    !/^[\p{L}0-9 .'-]{3,100}$/u.test(accountName) ||
    !["hmac", "api_key"].includes(credentialType) ||
    (credential != null &&
      (typeof credential !== "string" ||
        credential.length < 32 ||
        credential.length > 256))
  ) {
    throw new AppError(
      422,
      "Kiểm tra mã ngân hàng, số tài khoản, tên chủ tài khoản và khóa webhook (ít nhất 32 ký tự).",
    );
  }
  if (typeof body.password !== "string" || body.password.length > 128) {
    throw new AppError(422, "Nhập mật khẩu nhân viên để xác nhận thay đổi.");
  }
  if (credential && (env.STORAGE ?? "demo") !== "sql") {
    throw new AppError(503, "Khóa webhook thật chỉ được lưu khi STORAGE=sql.");
  }
  return store.transact((state) => {
    const current = state.users.find(
      (u) => u.id === user.id && u.shopId === user.shopId,
    );
    if (
      !current?.active ||
      current.tokenVersion !== user.tokenVersion ||
      !checkPassword(body.password, current.passwordHash)
    ) {
      throw new AppError(401, "Mật khẩu xác nhận không đúng.");
    }
    requirePermission(current, "users");
    const previous = state.paymentSettings.find(
      (row) => row.shopId === user.shopId,
    );
    const changeBank =
      previous &&
      (previous.bankCode !== bankCode ||
        previous.accountNumber !== accountNumber);
    if (changeBank && !credential) {
      throw new AppError(
        422,
        "Đổi tài khoản nhận tiền cần nhập lại khóa webhook của tài khoản mới.",
      );
    }
    const changeWebhook =
      previous && (credential || previous.credentialType !== credentialType);
    if (
      (changeBank || changeWebhook) &&
      state.paymentIntents.some(
        (p) =>
          p.shopId === user.shopId &&
          p.status === "pending" &&
          Date.parse(p.expiresAt) > Date.now(),
      )
    ) {
      throw new AppError(
        409,
        "Hủy hoặc hoàn tất phiên QR đang mở trước khi đổi tài khoản nhận tiền.",
      );
    }
    const updated = {
      id: previous?.id ?? user.shopId,
      shopId: user.shopId,
      bankCode,
      accountNumber,
      accountName,
      credentialType,
      credential: credential
        ? encryptCredential(credential, env)
        : (previous?.credential ?? ""),
      updatedAt: new Date().toISOString(),
    };
    if (previous) Object.assign(previous, updated);
    else state.paymentSettings.push(updated);
    return publicSource(updated, env);
  });
}
