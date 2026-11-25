import { createHmac, timingSafeEqual } from "node:crypto";
import { AppError } from "./security.js";

const sign = (algorithm, key, text) =>
  createHmac(algorithm, key).update(text, "utf8").digest("hex");

function sameHex(first, second) {
  if (!/^[a-f0-9]+$/i.test(String(first))) return false;
  const left = Buffer.from(String(first), "hex");
  const right = Buffer.from(String(second), "hex");
  return left.length === right.length && timingSafeEqual(left, right);
}

export function momoRequest(env, payment) {
  const {
    MOMO_PARTNER_CODE: partnerCode,
    MOMO_ACCESS_KEY: accessKey,
    MOMO_SECRET_KEY: secretKey,
    PUBLIC_API_URL: publicUrl,
  } = env;
  if (![partnerCode, accessKey, secretKey].every(Boolean)) {
    throw new AppError(503, "Chưa cấu hình tài khoản MoMo của quán.");
  }
  const origin = new URL(publicUrl);
  if (origin.protocol !== "https:")
    throw new AppError(503, "MoMo cần API HTTPS công khai.");
  const ipnUrl = `${origin.origin}/webhooks/momo`;
  const redirectUrl = `${origin.origin}/payment-return/momo`;
  const data = {
    partnerCode,
    requestType: "captureWallet",
    ipnUrl,
    redirectUrl,
    orderId: payment.memo,
    amount: payment.amount,
    orderInfo: `KAVORA ${payment.number}`,
    requestId: payment.memo,
    extraData: "",
    lang: "vi",
  };
  const raw =
    `accessKey=${accessKey}&amount=${data.amount}` +
    `&extraData=${data.extraData}&ipnUrl=${ipnUrl}&orderId=${data.orderId}` +
    `&orderInfo=${data.orderInfo}&partnerCode=${partnerCode}` +
    `&redirectUrl=${redirectUrl}&requestId=${data.requestId}` +
    `&requestType=${data.requestType}`;
  return { ...data, signature: sign("sha256", secretKey, raw) };
}

export function verifyMomoIpn(env, body) {
  const fields = [
    "amount",
    "extraData",
    "message",
    "orderId",
    "orderInfo",
    "orderType",
    "partnerCode",
    "payType",
    "requestId",
    "responseTime",
    "resultCode",
    "transId",
  ];
  if (
    fields.some((field) => body?.[field] == null) ||
    body.partnerCode !== env.MOMO_PARTNER_CODE
  ) {
    throw new AppError(422, "Thông báo MoMo thiếu trường bắt buộc.");
  }
  const raw = [
    `accessKey=${env.MOMO_ACCESS_KEY}`,
    ...fields.map((field) => `${field}=${body[field]}`),
  ].join("&");
  const expected = sign("sha256", env.MOMO_SECRET_KEY, raw);
  if (!sameHex(body.signature, expected))
    throw new AppError(403, "Sai chữ ký MoMo.");
  return body;
}

// VNPAY dùng application/x-www-form-urlencoded, sắp xếp key trước khi HMAC SHA512.
function vnpPayload(data) {
  const entries = Object.entries(data)
    .filter(
      ([key, value]) =>
        key.startsWith("vnp_") &&
        !["vnp_SecureHash", "vnp_SecureHashType"].includes(key) &&
        typeof value === "string" &&
        value.length > 0,
    )
    .sort(([a], [b]) => a.localeCompare(b, "en"));
  return new URLSearchParams(entries).toString();
}

function vietnamTime(date) {
  return new Intl.DateTimeFormat("en-GB", {
    timeZone: "Asia/Ho_Chi_Minh",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  })
    .format(date)
    .replace(/\D/g, "")
    .replace(/^(\d{2})(\d{2})(\d{4})/, "$3$2$1");
}

export function vnpayUrl(env, payment, ip = "127.0.0.1", now = new Date()) {
  if (!env.VNPAY_TMN_CODE || !env.VNPAY_HASH_SECRET) {
    throw new AppError(503, "Chưa cấu hình tài khoản VNPay của quán.");
  }
  const publicUrl = new URL(env.PUBLIC_API_URL);
  if (publicUrl.protocol !== "https:")
    throw new AppError(503, "VNPay cần API HTTPS công khai.");
  const base =
    env.VNPAY_MODE === "live"
      ? "https://pay.vnpay.vn/vpcpay.html"
      : "https://sandbox.vnpayment.vn/paymentv2/vpcpay.html";
  const params = {
    vnp_Version: "2.1.0",
    vnp_Command: "pay",
    vnp_TmnCode: env.VNPAY_TMN_CODE,
    vnp_Amount: String(payment.amount * 100),
    vnp_CurrCode: "VND",
    vnp_TxnRef: payment.memo,
    vnp_OrderInfo: `KAVORA ${payment.number}`,
    vnp_OrderType: "other",
    vnp_Locale: "vn",
    vnp_IpAddr: ip,
    vnp_CreateDate: vietnamTime(now),
    vnp_ExpireDate: vietnamTime(new Date(now.getTime() + 15 * 60000)),
    vnp_ReturnUrl: `${publicUrl.origin}/payment-return/vnpay`,
  };
  const query = vnpPayload(params);
  const hash = sign("sha512", env.VNPAY_HASH_SECRET, query);
  return `${base}?${query}&vnp_SecureHash=${hash}`;
}

export function verifyVnpayIpn(env, query) {
  const fields = Object.fromEntries(
    Object.entries(query ?? {}).filter(
      ([, value]) => typeof value === "string",
    ),
  );
  const expected = sign("sha512", env.VNPAY_HASH_SECRET, vnpPayload(fields));
  if (!sameHex(fields.vnp_SecureHash, expected))
    throw new AppError(403, "Sai chữ ký VNPay.");
  if (fields.vnp_TmnCode !== env.VNPAY_TMN_CODE) {
    throw new AppError(403, "Sai mã gian hàng VNPay.");
  }
  return fields;
}
