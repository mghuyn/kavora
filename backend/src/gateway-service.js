import { createHash, randomBytes, randomUUID } from "node:crypto";
import { AppError, requirePermission } from "./security.js";
import { execute, paymentQuote } from "./domain.js";
import { shopState } from "./tenancy.js";
import {
  momoRequest,
  vnpayUrl,
  verifyMomoIpn,
  verifyVnpayIpn,
} from "./gateway-providers.js";

const digest = (data) =>
  createHash("sha256").update(JSON.stringify(data)).digest("hex");

function publish(state, shopId) {
  state.revision++;
  state.outbox.push({
    id: randomUUID(),
    shopId,
    revision: state.revision,
    createdAt: new Date().toISOString(),
    published: false,
  });
}

export class GatewayService {
  constructor(store, env, fetcher = fetch) {
    this.store = store;
    this.env = env;
    this.fetcher = fetcher;
  }

  config(provider, user) {
    if (!["momo", "vnpay"].includes(provider))
      throw new AppError(404, "Cổng thanh toán không tồn tại.");
    if (this.env.PAYMENT_PARTNER_SHOP_ID !== user.shopId) {
      throw new AppError(
        503,
        "Gian hàng này chưa liên kết đối tác thanh toán.",
      );
    }
    const mode = this.env[`${provider.toUpperCase()}_MODE`] ?? "sandbox";
    if (
      !["sandbox", "live"].includes(mode) ||
      (mode === "live" && this.env.STORAGE !== "sql")
    ) {
      throw new AppError(503, "Thu tiền thật cần SQL Server và cấu hình live.");
    }
    if (!this.env.PUBLIC_API_URL?.startsWith("https://")) {
      throw new AppError(
        503,
        "Cần địa chỉ backend HTTPS công khai để nhận IPN.",
      );
    }
    return mode;
  }

  present(row, state) {
    return {
      id: row.id,
      number: row.number,
      tableName: row.tableName,
      memo: row.memo,
      provider: row.mode.split("_")[0],
      mode: row.mode,
      amount: row.amount,
      status: row.status,
      checkoutUrl: row.request.checkoutUrl ?? null,
      qrText: row.request.qrText ?? null,
      expiresAt: row.expiresAt,
      invoice: row.invoiceId
        ? state.invoices.find((item) => item.id === row.invoiceId)
        : null,
    };
  }

  async create(user, provider, body, key, ip = "127.0.0.1") {
    const mode = this.config(provider, user);
    requirePermission(user, "pay");
    if (typeof key !== "string" || !/^[A-Za-z0-9_-]{16,100}$/.test(key)) {
      throw new AppError(422, "Thiếu mã yêu cầu thanh toán.");
    }
    const request = {
      orderId: body.orderId,
      version: body.version,
      discount: body.discount ?? 0,
      discountReason: body.discountReason ?? "",
      customerId: body.customerId ?? null,
      voucherCode: body.voucherCode ?? null,
    };
    const fingerprint = digest({ provider, request });
    const intent = await this.store.transact((state) => {
      const actor = state.users.find(
        (item) =>
          item.id === user.id &&
          item.active &&
          item.shopId === user.shopId &&
          item.tokenVersion === user.tokenVersion,
      );
      if (!actor) throw new AppError(401, "Phiên nhân viên đã hết hạn.");
      if (!state.shops.some((shop) => shop.id === user.shopId && shop.active)) {
        throw new AppError(403, "Gian hàng đang tạm khóa.");
      }
      const old = state.paymentIntents.find(
        (row) => row.userId === user.id && row.key === key,
      );
      if (old) {
        if (old.fingerprint !== fingerprint)
          throw new AppError(409, "Mã yêu cầu đã dùng cho đơn khác.");
        return structuredClone(old);
      }
      const quote = paymentQuote(shopState(state, user.shopId), actor, request);
      if (quote.due < 1000)
        throw new AppError(422, "Cổng thanh toán yêu cầu ít nhất 1.000đ.");
      const active = state.paymentIntents.find(
        (row) =>
          row.shopId === user.shopId &&
          row.orderId === request.orderId &&
          row.status === "pending" &&
          Date.parse(row.expiresAt) > Date.now(),
      );
      if (active) {
        if (active.userId === user.id && active.fingerprint === fingerprint) {
          return structuredClone(active);
        }
        throw new AppError(409, "Đơn đã có phiên thanh toán đang chờ.");
      }
      const index =
        state.paymentIntents.filter((row) => row.shopId === user.shopId)
          .length + 1;
      const token = randomBytes(9).toString("hex").toUpperCase();
      const row = {
        id: randomUUID(),
        shopId: user.shopId,
        userId: user.id,
        key,
        fingerprint,
        request,
        orderId: quote.order.id,
        tableName: quote.order.tableName,
        number: `TT${String(index).padStart(6, "0")}`,
        amount: quote.due,
        memo:
          provider === "momo"
            ? `KAVORA${token}`
            : String(BigInt(`0x${token}`)).slice(0, 18),
        accountNumber: "",
        mode: `${provider}_${mode}`,
        status: "pending",
        invoiceId: null,
        createdAt: new Date().toISOString(),
        expiresAt: new Date(Date.now() + 15 * 60000).toISOString(),
        paidAt: null,
      };
      state.paymentIntents.push(row);
      publish(state, user.shopId);
      return structuredClone(row);
    });
    if (intent.request.checkoutUrl)
      return this.present(intent, await this.store.read());

    // Không giữ khóa SQL trong khi chờ nhà cung cấp trả lời.
    let checkoutUrl, qrText;
    if (provider === "momo") {
      const endpoint =
        mode === "live"
          ? "https://payment.momo.vn/v2/gateway/api/create"
          : "https://test-payment.momo.vn/v2/gateway/api/create";
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 35000);
      try {
        const response = await this.fetcher(endpoint, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(momoRequest(this.env, intent)),
          signal: controller.signal,
        });
        const result = await response.json();
        const url = URL.canParse(result.payUrl) ? new URL(result.payUrl) : null;
        if (
          !response.ok ||
          result.resultCode !== 0 ||
          result.orderId !== intent.memo ||
          Number(result.amount) !== intent.amount ||
          url?.protocol !== "https:" ||
          !url.hostname.endsWith(".momo.vn")
        ) {
          throw new AppError(
            502,
            "MoMo chưa tạo được phiên thanh toán. Kiểm tra cổng và tài khoản.",
          );
        }
        checkoutUrl = url.toString();
        qrText = typeof result.qrCodeUrl === "string" ? result.qrCodeUrl : null;
      } finally {
        clearTimeout(timer);
      }
    } else {
      checkoutUrl = vnpayUrl(this.env, intent, ip);
      qrText = checkoutUrl;
    }
    return this.store.transact((state) => {
      const row = state.paymentIntents.find((item) => item.id === intent.id);
      if (row && row.status === "pending") {
        row.request = { ...row.request, checkoutUrl, qrText };
      }
      return this.present(row, state);
    });
  }

  async get(user, id) {
    requirePermission(user, "pay");
    const state = await this.store.read();
    const row = state.paymentIntents.find(
      (item) =>
        item.id === id &&
        item.shopId === user.shopId &&
        /^(momo|vnpay)_(sandbox|live)$/.test(item.mode),
    );
    if (!row) throw new AppError(404, "Không tìm thấy phiên thanh toán.");
    return this.present(row, state);
  }

  async current(user, orderId) {
    requirePermission(user, "pay");
    const state = await this.store.read();
    const row = state.paymentIntents.findLast(
      (item) =>
        item.shopId === user.shopId &&
        item.orderId === orderId &&
        /^(momo|vnpay)_/.test(item.mode) &&
        ["pending", "paid"].includes(item.status),
    );
    return row ? this.present(row, state) : null;
  }

  async cancel(user, id) {
    requirePermission(user, "pay");
    return this.store.transact((state) => {
      const row = state.paymentIntents.find(
        (item) =>
          item.id === id &&
          item.shopId === user.shopId &&
          /^(momo|vnpay)_(sandbox|live)$/.test(item.mode),
      );
      if (!row) throw new AppError(404, "Không tìm thấy phiên thanh toán.");
      if (row.status !== "pending")
        throw new AppError(
          409,
          "Phiên đã được xử lý; kiểm tra giao dịch trước khi thao tác tiếp.",
        );
      row.status = "cancelled";
      publish(state, user.shopId);
      return this.present(row, state);
    });
  }

  async receive(provider, payload) {
    const shopId = this.env.PAYMENT_PARTNER_SHOP_ID;
    if (!shopId || !["momo", "vnpay"].includes(provider))
      throw new AppError(404, "Webhook chưa bật.");
    const data =
      provider === "momo"
        ? verifyMomoIpn(this.env, payload)
        : verifyVnpayIpn(this.env, payload);
    const reference = provider === "momo" ? data.orderId : data.vnp_TxnRef;
    const amount =
      provider === "momo" ? Number(data.amount) : Number(data.vnp_Amount) / 100;
    const transactionId =
      provider === "momo" ? String(data.transId) : data.vnp_TransactionNo;
    const success =
      provider === "momo"
        ? Number(data.resultCode) === 0
        : data.vnp_ResponseCode === "00" && data.vnp_TransactionStatus === "00";
    if (
      typeof reference !== "string" ||
      !/^[A-Za-z0-9]{1,30}$/.test(reference) ||
      !Number.isSafeInteger(amount) ||
      amount <= 0 ||
      !/^[A-Za-z0-9_-]{1,100}$/.test(transactionId ?? "") ||
      (provider === "momo" && data.requestId !== reference)
    ) {
      throw new AppError(422, "Dữ liệu giao dịch không hợp lệ.");
    }
    return this.store.transact(async (state) => {
      const row = state.paymentIntents.find(
        (item) =>
          item.shopId === shopId &&
          item.memo === reference &&
          item.mode.startsWith(`${provider}_`),
      );
      if (!row) return { code: "01", status: "missing" };
      const old = state.paymentEvents.find(
        (item) =>
          item.provider === provider && item.transactionId === transactionId,
      );
      if (old) return { code: "02", status: old.status };
      if (amount !== row.amount) {
        state.paymentEvents.push({
          id: randomUUID(),
          shopId,
          provider,
          transactionId,
          fingerprint: digest(data),
          paymentId: row.id,
          status: "wrong_amount",
          message: "Sai số tiền; kiểm tra và đối soát thủ công.",
          payload: { transferAmount: amount, reference },
          createdAt: new Date().toISOString(),
        });
        publish(state, shopId);
        return { code: "04", status: "wrong_amount" };
      }
      let status = success ? "needs_review" : "failed";
      let invoice = null;
      let reason = "";
      if (
        success &&
        row.status === "pending" &&
        Date.parse(row.expiresAt) > Date.now()
      ) {
        const draft = structuredClone(state);
        try {
          draft.paymentIntents.find((item) => item.id === row.id).status =
            "processing";
          const cashier = draft.users.find((item) => item.id === row.userId);
          if (!cashier?.active)
            throw new AppError(409, "Nhân viên đã ngừng hoạt động.");
          invoice = await execute(
            { transact: (action) => action(draft) },
            cashier,
            "order.pay",
            {
              ...row.request,
              method: "bank_transfer",
              transferConfirmed: true,
            },
            `gateway-${row.id}`,
          );
          Object.assign(state, draft);
          const paid = state.paymentIntents.find((item) => item.id === row.id);
          Object.assign(paid, {
            status: "paid",
            invoiceId: invoice.id,
            paidAt: new Date().toISOString(),
          });
          status = "paid";
        } catch (error) {
          if (!(error instanceof AppError)) throw error;
          reason = error.message;
        }
      }
      state.paymentEvents.push({
        id: randomUUID(),
        shopId,
        provider,
        transactionId,
        fingerprint: digest(data),
        paymentId: row.id,
        status,
        message:
          status === "paid"
            ? `Đã tạo hóa đơn ${invoice.number}.`
            : "Chưa đóng bill; cần đối soát hoặc giao dịch thất bại.",
        payload: { transferAmount: amount, reference, reason },
        createdAt: new Date().toISOString(),
      });
      publish(state, shopId);
      return { code: status === "paid" ? "00" : "02", status };
    });
  }
}
