import { randomUUID } from "node:crypto";
import { AppError } from "./security.js";

export function voucherQuote(state, customer, body, total) {
  if (!body.voucherCode) {
    return null;
  }
  const chainId = state.shops[0]?.chainId;
  const voucher = (state.vouchers ?? []).find(
    (v) => v.chainId === chainId && v.code === body.voucherCode,
  );
  if (
    !state.integrationDemo ||
    !voucher ||
    !customer?.memberId ||
    voucher.memberId !== customer.memberId
  ) {
    throw new AppError(422, "Chọn đúng thành viên sở hữu voucher.");
  }
  if (
    voucher.status !== "available" ||
    Date.parse(voucher.expiresAt) <= Date.now()
  ) {
    throw new AppError(409, "Voucher đã dùng hoặc hết hạn.");
  }
  // Danh sách phiên truyền từ state toàn cục, nên giữ voucher được cả giữa hai chi nhánh.
  const held = (state.allPaymentIntents ?? state.paymentIntents ?? []).some(
    (p) =>
      p.status === "pending" &&
      Date.parse(p.expiresAt) > Date.now() &&
      p.request?.voucherCode === voucher.code &&
      p.chainId === chainId &&
      p.orderId !== body.orderId,
  );
  if (held) {
    throw new AppError(409, "Voucher đang dùng cho phiên QR khác.");
  }
  if (voucher.amount > total) {
    throw new AppError(422, "Giá trị đơn nhỏ hơn voucher.");
  }
  return voucher;
}

export function syncMemberCustomers(state, member) {
  for (const customer of state.customers) {
    if (customer.memberId !== member.id) {
      continue;
    }
    customer.points = member.points;
    customer.totalSpent = member.totalSpent;
  }
}

// Chạy trong cùng transaction đóng bill. Hóa đơn lặp không được cộng điểm lần nữa.
export function recordChainSale(state, invoice) {
  if (!state.integrationDemo) {
    return;
  }
  const customer = state.customers.find(
    (c) => c.id === invoice.customerId && c.shopId === invoice.shopId,
  );
  const shop = state.shops.find((s) => s.id === invoice.shopId);
  const member = (state.members ?? []).find(
    (m) =>
      m.id === customer?.memberId && m.chainId === shop?.chainId && m.active,
  );
  if (!member) {
    return;
  }
  if (state.loyaltyEntries.some((e) => e.invoiceId === invoice.id)) {
    return;
  }
  const points = Math.floor(invoice.total / 10000);
  if (
    !Number.isSafeInteger(member.points + points) ||
    member.points + points > 2147483647 ||
    !Number.isSafeInteger(member.totalSpent + invoice.total)
  ) {
    throw new AppError(409, "Số dư thành viên vượt giới hạn.");
  }
  if (invoice.voucherCode) {
    const voucher = state.vouchers.find(
      (v) => v.code === invoice.voucherCode && v.chainId === member.chainId,
    );
    if (
      !voucher ||
      voucher.status !== "available" ||
      voucher.memberId !== member.id
    ) {
      throw new AppError(409, "Voucher không còn khả dụng.");
    }
    Object.assign(voucher, {
      status: "used",
      invoiceId: invoice.id,
      usedAt: invoice.createdAt,
    });
  }
  member.points += points;
  member.totalSpent += invoice.total;
  state.loyaltyEntries.push({
    id: randomUUID(),
    chainId: member.chainId,
    shopId: invoice.shopId,
    memberId: member.id,
    invoiceId: invoice.id,
    delta: points,
    kind: "earn",
    createdAt: invoice.createdAt,
  });
  syncMemberCustomers(state, member);
}
