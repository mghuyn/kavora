import { createHmac, timingSafeEqual } from "node:crypto";
import { AppError } from "./security.js";

// Chỉ gọi địa chỉ chính thức. Không nhận URL tùy ý từ ứng dụng nhân viên.
async function postJson(url, body, headers, fetcher = fetch) {
  try {
    const response = await fetcher(url, {
      method: "POST",
      headers: { "Content-Type": "application/json", ...headers },
      body: JSON.stringify(body),
      redirect: "error",
      signal: AbortSignal.timeout(8000),
    });

    if (!response.ok) {
      throw new Error("provider-response");
    }

    return await response.json();
  } catch {
    // Không đưa URL chứa token hoặc phản hồi riêng của nhà cung cấp vào log.
    throw new AppError(
      502,
      "Dịch vụ bên ngoài chưa phản hồi thành công. Kiểm tra cấu hình hoặc thử lại.",
    );
  }
}

export function sameSecret(given, expected) {
  const a = Buffer.from(String(given ?? ""));
  const b = Buffer.from(String(expected ?? ""));
  return b.length > 0 && a.length === b.length && timingSafeEqual(a, b);
}

// SePay tài liệu dùng "Apikey", nhưng HTTP scheme không phân biệt hoa/thường.
// Một số proxy cũng chuyển API Key sang header riêng, nên đọc các dạng an toàn đó.
function readSepayApiKey(headers) {
  const authorization = String(headers.authorization ?? "").trim();
  const match = /^apikey\s+(.+)$/i.exec(authorization);

  if (match) {
    return match[1].trim();
  }

  return String(
    headers["x-sepay-api-key"] ?? headers["x-api-key"] ?? "",
  ).trim();
}

export function verifySepay(headers, rawBody, env, now = Date.now()) {
  const secret = env.SEPAY_WEBHOOK_SECRET;

  if (secret) {
    const timestamp = headers["x-sepay-timestamp"] ?? "";

    if (
      !/^\d{10}$/.test(timestamp) ||
      Math.abs(now / 1000 - Number(timestamp)) > 300
    ) {
      throw new AppError(401, "Chữ ký webhook đã hết hạn.");
    }

    const signature = createHmac("sha256", secret)
      .update(`${timestamp}.`)
      .update(rawBody)
      .digest("hex");

    if (!sameSecret(headers["x-sepay-signature"], `sha256=${signature}`)) {
      throw new AppError(401, "Chữ ký webhook không hợp lệ.");
    }

    return;
  }

  const expectedKey = String(env.SEPAY_WEBHOOK_API_KEY ?? "").trim();
  const receivedKey = readSepayApiKey(headers);

  if (!sameSecret(receivedKey, expectedKey)) {
    // Chỉ log dạng header và độ dài để dò lỗi; không in khóa thật.
    console.warn("SePay từ chối API Key webhook", {
      coAuthorization: Boolean(headers.authorization),
      kieuAuthorization:
        String(headers.authorization ?? "").split(/\s+/)[0] ?? "",
      doDaiNhan: receivedKey.length,
      doDaiDaLuu: expectedKey.length,
    });

    throw new AppError(401, "Khóa webhook không hợp lệ.");
  }
}

export async function createVietQr(env, amount, memo, fetcher = fetch) {
  if (
    !env.VIETQR_CLIENT_ID ||
    !env.VIETQR_API_KEY ||
    !/^\d{6}$/.test(env.VIETQR_BANK_BIN ?? "") ||
    !/^\d{6,19}$/.test(env.VIETQR_ACCOUNT_NO ?? "")
  ) {
    throw new AppError(503, "Chưa cấu hình VietQR ở backend.");
  }

  if (
    !Number.isSafeInteger(amount) ||
    amount < 1 ||
    amount > 1000000000 ||
    !/^[A-Z0-9 ]{1,25}$/.test(memo)
  ) {
    throw new AppError(422, "Số tiền hoặc nội dung VietQR không hợp lệ.");
  }

  const result = await postJson(
    "https://api.vietqr.io/v2/generate",
    {
      accountNo: env.VIETQR_ACCOUNT_NO,
      accountName: env.VIETQR_ACCOUNT_NAME ?? "",
      acqId: Number(env.VIETQR_BANK_BIN),
      amount,
      addInfo: memo,
      template: "compact2",
    },
    {
      "x-client-id": env.VIETQR_CLIENT_ID,
      "x-api-key": env.VIETQR_API_KEY,
    },
    fetcher,
  );

  const image = result.data?.qrDataURL;

  if (
    result.code !== "00" ||
    typeof image !== "string" ||
    image.length > 1500000 ||
    !/^data:image\/(png|jpeg);base64,[A-Za-z0-9+/]+=*$/.test(image)
  ) {
    throw new AppError(502, "VietQR chưa trả về ảnh QR hợp lệ.");
  }

  return {
    amount,
    memo,
    qrDataUrl: image,
    confirmation: "preview_only",
  };
}

export async function sendTelegram(env, message, fetcher = fetch) {
  if (
    !/^\d+:[A-Za-z0-9_-]+$/.test(env.TELEGRAM_BOT_TOKEN ?? "") ||
    !env.TELEGRAM_CHAT_ID
  ) {
    throw new AppError(503, "Chưa cấu hình Telegram Bot ở backend.");
  }

  const result = await postJson(
    `https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`,
    {
      chat_id: env.TELEGRAM_CHAT_ID,
      text: message.slice(0, 4000),
    },
    {},
    fetcher,
  );

  if (result.ok !== true) {
    throw new AppError(502, "Telegram chưa xác nhận gửi tin thành công.");
  }

  return String(result.result?.message_id ?? "");
}

export async function sendGoogleChat(env, message, fetcher = fetch) {
  let url;

  try {
    url = new URL(env.GOOGLE_CHAT_WEBHOOK_URL);
  } catch {
    // Báo lỗi bên dưới.
  }

  if (
    !url ||
    url.protocol !== "https:" ||
    url.hostname !== "chat.googleapis.com" ||
    url.port ||
    url.username ||
    url.password ||
    !/^\/v1\/spaces\/[A-Za-z0-9_-]+\/messages$/.test(url.pathname) ||
    !url.searchParams.get("key") ||
    !url.searchParams.get("token")
  ) {
    throw new AppError(503, "Chưa cấu hình webhook Google Chat hợp lệ.");
  }

  const result = await postJson(
    url.toString(),
    { text: message.slice(0, 4000) },
    {},
    fetcher,
  );

  if (typeof result.name !== "string") {
    throw new AppError(502, "Google Chat chưa xác nhận gửi tin.");
  }

  return result.name;
}
