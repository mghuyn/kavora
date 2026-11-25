import { AppError } from "./security.js";

function getText(env, name) {
  return String(env[name] ?? "").trim();
}

function getNumber(env, name) {
  const value = Number(getText(env, name));
  return Number.isFinite(value) ? value : null;
}

async function readJson(response) {
  const text = await response.text();

  try {
    return text ? JSON.parse(text) : {};
  } catch (_) {
    return { message: text };
  }
}

function findNumber(value) {
  const options = [
    value?.total_fee,
    value?.totalFee,
    value?.fee,
    value?.price,
    value?.data?.total_fee,
    value?.data?.totalFee,
    value?.data?.fee,
    value?.data?.price,
  ];

  return options.find(
    (item) => typeof item === "number" && Number.isFinite(item),
  );
}

function findOrderId(value) {
  const options = [
    value?.order_id,
    value?.orderId,
    value?.id,
    value?.data?.order_id,
    value?.data?.orderId,
    value?.data?.id,
  ];

  return options.find(
    (item) => typeof item === "string" || typeof item === "number",
  );
}

export class AhaMoveConnector {
  constructor(env = process.env, fetcher = fetch) {
    this.env = env;
    this.fetcher = fetcher;
  }

  get mode() {
    return getText(this.env, "AHAMOVE_MODE") || "disabled";
  }

  get enabled() {
    return (
      ["staging", "live"].includes(this.mode) &&
      Boolean(getText(this.env, "AHAMOVE_TOKEN"))
    );
  }

  get baseUrl() {
    const custom = getText(this.env, "AHAMOVE_API_BASE");

    if (custom) {
      return custom.replace(/\/+$/, "");
    }

    return this.mode === "live"
      ? "https://api.ahamove.com"
      : "https://apistg.ahamove.com";
  }

  pickup() {
    const lat = getNumber(this.env, "AHAMOVE_PICKUP_LAT");
    const lng = getNumber(this.env, "AHAMOVE_PICKUP_LNG");

    if (
      !getText(this.env, "AHAMOVE_PICKUP_ADDRESS") ||
      !getText(this.env, "AHAMOVE_PICKUP_NAME") ||
      !getText(this.env, "AHAMOVE_PICKUP_MOBILE") ||
      lat == null ||
      lng == null
    ) {
      throw new AppError(
        503,
        "Chưa đủ địa chỉ và tọa độ lấy hàng AhaMove trong .env.",
      );
    }

    return {
      address: getText(this.env, "AHAMOVE_PICKUP_ADDRESS"),
      name: getText(this.env, "AHAMOVE_PICKUP_NAME"),
      mobile: getText(this.env, "AHAMOVE_PICKUP_MOBILE"),
      lat,
      lng,
    };
  }

  destination(delivery) {
    const lat = Number(delivery.destinationLat);
    const lng = Number(delivery.destinationLng);

    if (
      !Number.isFinite(lat) ||
      !Number.isFinite(lng) ||
      !delivery.address ||
      !delivery.customerName ||
      !delivery.phone
    ) {
      throw new AppError(
        422,
        "Đơn giao thiếu tọa độ hoặc thông tin người nhận.",
      );
    }

    return {
      address: delivery.address,
      name: delivery.customerName,
      mobile: delivery.phone,
      lat,
      lng,
    };
  }

  async call(path, payload) {
    if (!this.enabled) {
      throw new AppError(503, "Chưa cấu hình token AhaMove staging/live.");
    }

    const response = await this.fetcher(`${this.baseUrl}${path}`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${getText(this.env, "AHAMOVE_TOKEN")}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(payload),
    });

    const data = await readJson(response);

    if (!response.ok) {
      const message =
        data?.message ?? data?.error ?? "AhaMove chưa nhận được yêu cầu.";

      throw new AppError(502, `AhaMove: ${message}`);
    }

    return data;
  }

  async estimate(delivery) {
    const payload = {
      service_id: getText(this.env, "AHAMOVE_SERVICE_ID") || "SGN-BIKE",
      requests: [this.pickup(), this.destination(delivery)],
    };

    const path = getText(this.env, "AHAMOVE_ESTIMATE_PATH") || "/v1/estimate";

    const result = await this.call(path, payload);
    const amount = findNumber(result);

    if (!Number.isFinite(amount)) {
      throw new AppError(502, "AhaMove không trả về cước phí hợp lệ.");
    }

    return {
      amount: Math.round(amount),
      distanceKm: result?.distance ?? result?.data?.distance ?? null,
      serviceId: payload.service_id,
      raw: result,
    };
  }

  async create(delivery) {
    const quote = await this.estimate(delivery);

    const payload = {
      service_id: quote.serviceId,
      payment_method: getText(this.env, "AHAMOVE_PAYMENT_METHOD") || "BALANCE",
      requests: [this.pickup(), this.destination(delivery)],
      remarks: `KAVORA ${delivery.number}`,
    };

    const path = getText(this.env, "AHAMOVE_CREATE_PATH") || "/v1/order/create";

    const result = await this.call(path, payload);
    const externalId = findOrderId(result);

    if (!externalId) {
      throw new AppError(502, "AhaMove không trả về mã đơn giao.");
    }

    return {
      provider: `ahamove_${this.mode}`,
      externalId: String(externalId),
      fee: quote.amount,
      status: result?.status ?? result?.data?.status ?? "ASSIGNING",
      trackingUrl:
        result?.tracking_url ??
        result?.trackingUrl ??
        result?.data?.tracking_url ??
        result?.data?.trackingUrl ??
        null,
    };
  }
}

export function createAhaMoveConnector(env, fetcher) {
  return new AhaMoveConnector(env, fetcher);
}

// API tương thích với luồng vận hành cũ đang được Flutter và bộ test sử dụng.
// Chỉ gọi môi trường staging để báo cước; không tạo đơn giao hàng.
export async function estimateAhamove(
  env = process.env,
  destination,
  fetcher = fetch,
) {
  const token =
    getText(env, "AHAMOVE_STAGING_TOKEN") || getText(env, "AHAMOVE_TOKEN");
  const pickupAddress = getText(env, "AHAMOVE_PICKUP_ADDRESS");
  const pickupName = getText(env, "AHAMOVE_PICKUP_NAME");
  const pickupMobile = getText(env, "AHAMOVE_PICKUP_MOBILE");
  const serviceId = getText(env, "AHAMOVE_SERVICE_ID") || "SGN-BIKE";

  if (!token || !pickupAddress || !pickupName || !pickupMobile) {
    throw new AppError(503, "Chưa cấu hình AhaMove staging đầy đủ.");
  }
  if (
    !destination?.address ||
    !destination?.customerName ||
    !destination?.phone
  ) {
    throw new AppError(422, "Thiếu thông tin người nhận để báo cước AhaMove.");
  }

  const response = await fetcher(
    "https://partner-apistg.ahamove.com/v3/orders/estimates",
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        path: [
          { address: pickupAddress, name: pickupName, mobile: pickupMobile },
          {
            address: destination.address,
            name: destination.customerName,
            mobile: destination.phone,
          },
        ],
        services: [{ _id: serviceId }],
      }),
    },
  );

  const data = response.json ? await response.json() : await readJson(response);
  if (!response.ok) {
    throw new AppError(
      502,
      `AhaMove: ${data?.message ?? data?.error ?? "không phản hồi hợp lệ"}`,
    );
  }

  const rows = Array.isArray(data)
    ? data
    : Array.isArray(data?.data)
      ? data.data
      : [data];
  const quote = rows.find((row) => row?.service_id === serviceId) ?? rows[0];
  const amount = findNumber(quote);
  if (!Number.isFinite(amount)) {
    throw new AppError(502, "AhaMove không trả về cước phí hợp lệ.");
  }

  return {
    amount: Math.round(amount),
    distanceKm: quote?.data?.distance ?? quote?.distance ?? null,
    provider: "ahamove_staging",
    serviceId,
  };
}

async function defaultGoogleAccessToken(env) {
  const { GoogleAuth } = await import("google-auth-library");
  const auth = new GoogleAuth({
    keyFile: env.GOOGLE_APPLICATION_CREDENTIALS,
    scopes: ["https://www.googleapis.com/auth/bigquery.insertdata"],
  });
  const client = await auth.getClient();
  const result = await client.getAccessToken();
  const token = typeof result === "string" ? result : result?.token;
  if (!token) throw new AppError(502, "Không lấy được access token BigQuery.");
  return token;
}

export async function exportBigQuery(
  env = process.env,
  report,
  fetcher = fetch,
  tokenProvider = () => defaultGoogleAccessToken(env),
) {
  const project = getText(env, "BIGQUERY_PROJECT_ID");
  const dataset = getText(env, "BIGQUERY_DATASET_ID");
  const table = getText(env, "BIGQUERY_TABLE_ID");
  if (
    !getText(env, "GOOGLE_APPLICATION_CREDENTIALS") ||
    !project ||
    !dataset ||
    !table
  ) {
    throw new AppError(503, "Chưa cấu hình BigQuery cho báo cáo.");
  }
  if (!report || typeof report !== "object" || !report.shopId) {
    throw new AppError(422, "Báo cáo xuất BigQuery không hợp lệ.");
  }

  const token = await tokenProvider();
  const url =
    `https://bigquery.googleapis.com/bigquery/v2/projects/${encodeURIComponent(project)}` +
    `/datasets/${encodeURIComponent(dataset)}/tables/${encodeURIComponent(table)}/insertAll`;
  const response = await fetcher(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      rows: [
        {
          insertId: `${report.shopId}:${report.from ?? ""}:${report.to ?? ""}`,
          json: {
            shop_id: report.shopId,
            from_date: report.from ?? null,
            to_date: report.to ?? null,
            payload: JSON.stringify(report),
            created_at: new Date().toISOString(),
          },
        },
      ],
    }),
  });
  const data = response.json ? await response.json() : await readJson(response);
  if (
    !response.ok ||
    (Array.isArray(data?.insertErrors) && data.insertErrors.length)
  ) {
    throw new AppError(502, "BigQuery chưa ghi được báo cáo.");
  }
  return { rows: 1 };
}
