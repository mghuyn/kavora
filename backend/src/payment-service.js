import { createHash, randomBytes, randomUUID } from "node:crypto";
import { AppError, requirePermission } from "./security.js";
import { execute, paymentQuote } from "./domain.js";
import { shopState } from "./tenancy.js";
import { decryptCredential, liveBase } from "./payment-source.js";

const hash = (value) =>
  createHash("sha256").update(JSON.stringify(value)).digest("hex");
const validKey = (key) => {
  if (typeof key !== "string" || !/^[A-Za-z0-9_-]{16,100}$/.test(key)) {
    throw new AppError(422, "Thiếu mã yêu cầu thanh toán hợp lệ.");
  }
};

function authorized(state, user) {
  const current = state.users.find((row) => row.id === user.id);
  if (
    !current?.active ||
    current.tokenVersion !== user.tokenVersion ||
    current.shopId !== user.shopId
  ) {
    throw new AppError(401, "Phiên đăng nhập đã bị thu hồi.");
  }
  requirePermission(current, "pay");
  if (!state.shops.some((shop) => shop.id === current.shopId && shop.active)) {
    throw new AppError(403, "Gian hàng đang bị khóa.");
  }
  return current;
}

function changed(state, shopId, command, entityId, userId = null) {
  state.revision++;
  const createdAt = new Date().toISOString();
  state.audit.push({
    id: randomUUID(),
    shopId,
    userId,
    command,
    entityId,
    reason: "",
    createdAt,
  });
  state.outbox.push({
    id: randomUUID(),
    shopId,
    revision: state.revision,
    createdAt,
    published: false,
  });
}
// Payload SePay đôi khi trả id hoặc số tiền dưới dạng chuỗi.
// Chỉ chuẩn hóa kiểu dữ liệu, không tự thay đổi số tiền hay mã thanh toán.
function normalizeSepayPayload(payload) {
  const data = { ...payload };

  if (typeof data.id === "string" && /^\d+$/.test(data.id.trim())) {
    data.id = Number(data.id);
  }

  if (
    typeof data.transferAmount === "string" &&
    /^\d+$/.test(data.transferAmount.trim())
  ) {
    data.transferAmount = Number(data.transferAmount);
  }

  if (typeof data.accountNumber === "number") {
    data.accountNumber = String(data.accountNumber);
  }

  if (typeof data.transferType === "string") {
    data.transferType = data.transferType.toLowerCase().trim();
  }

  return data;
}
export class PaymentService {
  constructor(store, env, clock = () => Date.now()) {
    this.store = store;
    this.env = env;
    this.clock = clock;
  }

  get mode() {
    return this.env.PAYMENT_MODE ?? "demo";
  }

  requireDemo() {
    if (
      (this.env.STORAGE ?? "demo") !== "demo" ||
      !["demo", "sepay_test"].includes(this.mode)
    ) {
      throw new AppError(
        503,
        "Phiên QR hiện dành cho demo/Test mode. Chưa bật nhận tiền thật hoặc lưu SQL.",
      );
    }
  }

  requirePaymentStore() {
    if (this.mode === "sepay_live" && this.env.STORAGE === "sql") {
      liveBase(this.env);
      return;
    }
    this.requireDemo();
  }

  publicPayment(state, payment) {
    const source = state.paymentSettings.find(
      (row) => row.shopId === payment.shopId,
    );
    const live = payment.mode === "sepay_live" && source;
    const qrImageUrl = live ? new URL("https://vietqr.app/img") : null;
    if (qrImageUrl) {
      qrImageUrl.search = new URLSearchParams({
        acc: payment.accountNumber,
        bank: source.bankCode,
        amount: String(payment.amount),
        des: payment.memo,
        template: "compact",
      }).toString();
    }
    const status =
      payment.status === "pending" &&
      Date.parse(payment.expiresAt) <= this.clock()
        ? "expired"
        : payment.status;
    return {
      id: payment.id,
      number: payment.number,
      orderId: payment.orderId,
      tableName: payment.tableName,
      amount: payment.amount,
      memo: payment.memo,
      status,
      mode: payment.mode,
      gateway: payment.request.gateway ?? "qr",
      createdAt: payment.createdAt,
      expiresAt: payment.expiresAt,
      canSimulate: payment.mode === "demo",
      // QR chỉ chứa văn bản thử nghiệm, không thể dùng để chuyển tiền ngân hàng.
      qrText:
        payment.mode === "sepay_live"
          ? null
          : `KAVORA DEMO | ${payment.number} | ${payment.memo} | ${payment.amount} VND`,
      qrImageUrl: qrImageUrl?.toString() ?? null,
      bankCode: live ? source.bankCode : null,
      accountNumber: live ? payment.accountNumber : null,
      accountName: live ? source.accountName : null,
      invoice: payment.invoiceId
        ? state.invoices.find((row) => row.id === payment.invoiceId)
        : null,
      events: state.paymentEvents
        .filter((row) => row.paymentId === payment.id)
        .map((row) => ({
          id: row.id,
          status: row.status,
          message: row.message,
          amount: row.payload.transferAmount,
          createdAt: row.createdAt,
        }))
        .slice(-10)
        .reverse(),
    };
  }

  async create(user, body, key) {
    this.requirePaymentStore();
    validKey(key);
    const request = {
      orderId: body.orderId,
      version: body.version,
      discount: body.discount ?? 0,
      discountReason: body.discountReason ?? "",
      customerId: body.customerId || null,
      voucherCode: body.voucherCode || null,
      gateway: body.gateway ?? "qr",
    };
    if (
      !["qr", "momo_demo", "zalopay_demo", "vnpay_demo", "casso_demo"].includes(
        request.gateway,
      )
    ) {
      throw new AppError(422, "Kênh thanh toán thử không hợp lệ.");
    }
    if (this.mode !== "demo" && request.gateway !== "qr") {
      throw new AppError(422, "Ví mô phỏng chỉ dùng trong PAYMENT_MODE=demo.");
    }
    const fingerprint = hash(request);
    return this.store.transact((state) => {
      user = authorized(state, user);
      if (this.mode !== "sepay_live" && !state.integrationDemo)
        throw new AppError(503, "Kho lưu trữ này chưa hỗ trợ phiên QR demo.");
      const old = state.paymentIntents.find(
        (row) => row.userId === user.id && row.key === key,
      );
      if (old) {
        if (old.fingerprint !== fingerprint)
          throw new AppError(409, "Mã yêu cầu đã dùng cho thanh toán khác.");
        return this.publicPayment(state, old);
      }
      const quote = paymentQuote(shopState(state, user.shopId), user, request);
      if (quote.due <= 0)
        throw new AppError(
          422,
          "Đơn 0 đồng không cần tạo phiên QR; dùng thanh toán tiền mặt.",
        );
      const active = state.paymentIntents.find(
        (row) =>
          row.shopId === user.shopId &&
          row.orderId === request.orderId &&
          row.status === "pending" &&
          Date.parse(row.expiresAt) > this.clock(),
      );
      if (active) {
        if (active.fingerprint !== fingerprint)
          throw new AppError(
            409,
            "Hủy phiên QR đang mở trước khi đổi thông tin thanh toán.",
          );
        return this.publicPayment(state, active);
      }
      if (
        this.mode === "sepay_test" &&
        (this.env.INTEGRATION_SHOP_ID !== user.shopId ||
          !this.env.SEPAY_TEST_ACCOUNT_NO ||
          !(this.env.SEPAY_WEBHOOK_SECRET || this.env.SEPAY_WEBHOOK_API_KEY))
      ) {
        throw new AppError(
          503,
          "Chưa gắn gian hàng và tài khoản Test mode SePay trong backend.",
        );
      }
      const source = state.paymentSettings.find(
        (row) => row.shopId === user.shopId,
      );
      if (
        this.mode === "sepay_live" &&
        (!source?.credential || !source.accountNumber)
      ) {
        throw new AppError(
          503,
          "Quản lý cần khai báo tài khoản nhận tiền và khóa webhook SePay.",
        );
      }
      if (this.mode === "sepay_live") {
        try {
          decryptCredential(source.credential, this.env);
        } catch {
          throw new AppError(
            503,
            "Không đọc được khóa webhook; kiểm tra PAYMENT_ENCRYPTION_KEY.",
          );
        }
      }
      const count = state.paymentIntents.filter(
        (row) => row.shopId === user.shopId,
      ).length;
      const payment = {
        id: randomUUID(),
        number: `TT${String(count + 1).padStart(6, "0")}`,
        shopId: user.shopId,
        chainId: state.shops.find((s) => s.id === user.shopId)?.chainId ?? null,
        userId: user.id,
        key,
        fingerprint,
        request,
        orderId: quote.order.id,
        tableName: quote.order.tableName,
        amount: quote.due,
        // Mã đối soát khác mã phiếu; ngẫu nhiên để webhook cũ không khớp nhầm sau khi reset demo.
        memo: `KV${randomBytes(6).toString("hex").toUpperCase()}`,
        accountNumber:
          this.mode === "sepay_live"
            ? source.accountNumber
            : this.mode === "demo"
              ? "KAVORA-DEMO"
              : this.env.SEPAY_TEST_ACCOUNT_NO,
        mode: this.mode,
        status: "pending",
        invoiceId: null,
        createdAt: new Date(this.clock()).toISOString(),
        expiresAt: new Date(this.clock() + 15 * 60000).toISOString(),
      };
      state.paymentIntents.push(payment);
      changed(state, user.shopId, "payment.create", payment.id, user.id);
      return this.publicPayment(state, payment);
    });
  }

  async get(user, id, snapshot = null) {
    this.requirePaymentStore();
    const state = snapshot ?? (await this.store.read());
    authorized(state, user);
    const payment = state.paymentIntents.find(
      (row) => row.id === id && row.shopId === user.shopId,
    );
    if (!payment) throw new AppError(404, "Không tìm thấy phiên thanh toán.");
    return this.publicPayment(state, payment);
  }

  async current(user, orderId, snapshot = null) {
    this.requirePaymentStore();
    const state = snapshot ?? (await this.store.read());
    authorized(state, user);
    if (
      !state.orders.some(
        (row) => row.id === orderId && row.shopId === user.shopId,
      )
    ) {
      throw new AppError(404, "Không tìm thấy đơn hàng.");
    }
    const payment = state.paymentIntents.findLast(
      (row) =>
        row.orderId === orderId &&
        row.shopId === user.shopId &&
        ["pending", "paid"].includes(row.status),
    );
    return payment ? this.publicPayment(state, payment) : null;
  }

  async cancel(user, id) {
    this.requirePaymentStore();
    return this.store.transact((state) => {
      authorized(state, user);
      const payment = state.paymentIntents.find(
        (row) => row.id === id && row.shopId === user.shopId,
      );
      if (!payment) throw new AppError(404, "Không tìm thấy phiên thanh toán.");
      if (payment.status === "paid")
        throw new AppError(409, "Phiên đã thanh toán, không thể hủy.");
      if (payment.status !== "cancelled") {
        payment.status = "cancelled";
        changed(state, user.shopId, "payment.cancel", payment.id, user.id);
      }
      return this.publicPayment(state, payment);
    });
  }

  async receiveTransfer(payload, provider, shopId) {
    this.requirePaymentStore();
    if (provider.startsWith("sepay_")) {
      payload = normalizeSepayPayload(payload ?? {});
    }
    // SePay dùng id = 0 cho nút "Gửi thử". Đây chỉ là kiểm tra đường truyền
    // đã xác thực, không phải giao dịch ngân hàng nên không được tạo hóa đơn.
    if (provider === "sepay_live" && payload.id === 0) {
      return {
        status: "webhook_ready",
        message: "Webhook SePay đã kết nối thành công.",
        duplicate: false,
      };
    }
    if (
      !["demo", "sepay_test", "sepay_live"].includes(provider) ||
      !shopId ||
      (provider.startsWith("sepay_") &&
        (!Number.isSafeInteger(payload.id) || payload.id < 1)) ||
      !/^[A-Za-z0-9_-]{1,100}$/.test(String(payload.id ?? "")) ||
      !Number.isSafeInteger(payload.transferAmount) ||
      payload.transferAmount < 1 ||
      payload.transferAmount > 1000000000 ||
      typeof payload.accountNumber !== "string" ||
      payload.accountNumber.length > 60 ||
      typeof payload.content !== "string" ||
      payload.content.length > 500 ||
      !["in", "out"].includes(payload.transferType) ||
      (payload.code != null &&
        (typeof payload.code !== "string" || payload.code.length > 100))
    ) {
      // Chỉ log kiểu dữ liệu để dò lỗi; không ghi số tài khoản hay nội dung giao dịch.
      console.warn("SePay gửi payload chưa hợp lệ", {
        id: typeof payload?.id,
        transferAmount: typeof payload?.transferAmount,
        accountNumber: typeof payload?.accountNumber,
        content: typeof payload?.content,
        transferType: typeof payload?.transferType,
      });

      throw new AppError(422, "Dữ liệu giao dịch không hợp lệ.");
    }
    const input = {
      id: payload.id,
      accountNumber: payload.accountNumber,
      content: payload.content,
      code: payload.code ?? null,
      transferAmount: payload.transferAmount,
      transferType: payload.transferType,
    };
    const fingerprint = hash(input);
    return this.store.transact(async (state) => {
      const duplicate = state.paymentEvents.find(
        (row) =>
          row.provider === provider && row.transactionId === String(input.id),
      );
      if (duplicate) {
        if (
          duplicate.fingerprint !== fingerprint ||
          duplicate.shopId !== shopId
        ) {
          throw new AppError(409, "Mã giao dịch trùng nhưng nội dung khác.");
        }
        return {
          status: duplicate.status,
          message: duplicate.message,
          duplicate: true,
        };
      }
      const matches = state.paymentIntents.filter(
        (row) =>
          row.shopId === shopId &&
          row.mode === provider &&
          (input.code?.toUpperCase() === row.memo ||
            new RegExp(`(?:^|[^A-Z0-9])${row.memo}(?=$|[^A-Z0-9])`).test(
              input.content.toUpperCase(),
            )),
      );
      let payment = matches.length === 1 ? matches[0] : null;
      let status = "needs_review",
        message = "Không tìm được một mã thanh toán duy nhất.";
      if (input.transferType === "out") {
        status = "ignored";
        message = "Giao dịch tiền ra, không đóng hóa đơn.";
      } else if (payment) {
        if (payment.accountNumber !== input.accountNumber)
          message = "Sai tài khoản nhận tiền.";
        else if (payment.status !== "pending")
          message = "Phiên đã đóng; giao dịch mới cần đối soát.";
        else if (Date.parse(payment.expiresAt) <= this.clock()) {
          payment.status = "expired";
          message = "Phiên thanh toán đã hết hạn.";
        } else if (payment.amount !== input.transferAmount)
          message = "Số tiền không khớp; chưa đóng hóa đơn.";
        else {
          // Bản nháp riêng giúp lỗi nghiệp vụ không làm lưu dở hóa đơn hoặc điểm khách hàng.
          const draft = structuredClone(state);
          draft.paymentIntents.find((row) => row.id === payment.id).status =
            "processing";
          try {
            const cashier = draft.users.find(
              (row) => row.id === payment.userId,
            );
            if (!cashier?.active)
              throw new AppError(409, "Tài khoản thu ngân đã ngừng hoạt động.");
            const invoice = await execute(
              { transact: (action) => action(draft) },
              cashier,
              "order.pay",
              {
                ...payment.request,
                method: "bank_transfer",
                transferConfirmed: true,
              },
              `payment-${payment.id}`,
            );
            Object.assign(state, draft);
            payment = state.paymentIntents.find((row) => row.id === payment.id);
            Object.assign(payment, {
              status: "paid",
              invoiceId: invoice.id,
              paidAt: new Date(this.clock()).toISOString(),
            });
            status = "paid";
            message = `Đã tạo hóa đơn ${invoice.number}.`;
          } catch (error) {
            if (!(error instanceof AppError)) throw error;
            message = `Cần đối soát: ${error.message}`;
          }
        }
      }
      const event = {
        id: randomUUID(),
        shopId,
        provider,
        transactionId: String(input.id),
        fingerprint,
        paymentId: payment?.id ?? null,
        status,
        message,
        payload: input,
        createdAt: new Date(this.clock()).toISOString(),
      };
      state.paymentEvents.push(event);
      // SQL yêu cầu mã tài khoản cho nhật ký; gắn chủ quán khi webhook không khớp phiếu.
      const ownerId = state.shops.find((shop) => shop.id === shopId)?.ownerId;
      changed(
        state,
        shopId,
        "payment.received",
        event.id,
        payment?.userId ?? ownerId,
      );
      return { status, message, duplicate: false };
    });
  }

  async simulate(user, id, scenario, key) {
    this.requireDemo();
    if (this.mode !== "demo")
      throw new AppError(403, "Giả lập chỉ dùng khi PAYMENT_MODE=demo.");
    validKey(key);
    const payment = await this.get(user, id);
    if (
      !["matched", "underpaid", "wrong_memo", "duplicate"].includes(scenario)
    ) {
      throw new AppError(422, "Tình huống thử không hợp lệ.");
    }
    let payload = {
      id: `${id}-${key}`,
      accountNumber: "KAVORA-DEMO",
      transferType: "in",
      transferAmount:
        scenario === "underpaid"
          ? Math.max(1, payment.amount - 1000)
          : payment.amount,
      content: scenario === "wrong_memo" ? "KAVORA SAI NOI DUNG" : payment.memo,
    };
    if (scenario === "underpaid" && payment.amount <= 1)
      throw new AppError(422, "Số tiền quá nhỏ để thử chuyển thiếu.");
    if (scenario === "duplicate") {
      const state = await this.store.read();
      const old = state.paymentEvents.findLast(
        (row) => row.paymentId === id && row.shopId === user.shopId,
      );
      if (!old) throw new AppError(409, "Chưa có giao dịch để gửi lặp.");
      payload = old.payload;
    }
    const event = await this.receiveTransfer(payload, "demo", user.shopId);
    return { event, payment: await this.get(user, id) };
  }
}
