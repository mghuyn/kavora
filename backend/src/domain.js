import { voucherQuote, recordChainSale } from "./loyalty-service.js";
import { randomUUID, createHash } from "node:crypto";
import { availablePortions, checkReservation } from "./availability.js";
import { queueBusinessNotification } from "./notification-service.js";
import {
  AppError,
  requirePermission,
  roles,
  hashPassword,
  publicUser,
  permissions,
} from "./security.js";
import {
  mergeShopState,
  requireShop,
  shopState,
  stateForUser,
} from "./tenancy.js";
const id = () => randomUUID(),
  now = () => new Date().toISOString();

// Mã kho là khóa chính toàn hệ thống, không chỉ trong từng gian hàng.
// Khởi tạo trong store.transact (SQL có khóa KavoraBusiness) để không trùng
// khi nhiều thiết bị thao tác đồng thời. UUID lịch sử được giữ nguyên.
export function stockCodeAllocator(rows, prefix, width) {
  const pattern = new RegExp(`^${prefix}([0-9]+)$`, "i");
  let max = 0n;
  for (const row of rows) {
    const match = pattern.exec(String(row.id));
    if (match) {
      const value = BigInt(match[1]);
      if (value > max) max = value;
    }
  }
  return () => `${prefix}${String(++max).padStart(width, "0")}`;
}
export function text(value, label, max = 120) {
  if (typeof value !== "string" || !value.trim() || value.trim().length > max)
    throw new AppError(422, `${label} phải có từ 1 đến ${max} ký tự.`);
  return value.trim();
}
export function number(value, label, min, max, integer = false) {
  if (
    typeof value !== "number" ||
    !Number.isFinite(value) ||
    value < min ||
    value > max ||
    (integer && !Number.isSafeInteger(value))
  )
    throw new AppError(422, `${label} không hợp lệ (${min}–${max}).`);
  return value;
}
const find = (list, key, label) => {
  const v = list.find((x) => x.id === key);
  if (!v) throw new AppError(404, `${label} không tồn tại.`);
  return v;
};
const activeOrder = (s, key) => {
  const o = find(s.orders, key, "Order");
  if (o.status !== "active") throw new AppError(409, "Order đã đóng.");
  return o;
};
const version = (o, v) => {
  if (v !== o.version)
    throw new AppError(
      409,
      "Order đã được người khác cập nhật. Hãy tải lại rồi thử.",
    );
};
export const subtotal = (o) =>
  o.items
    .filter((x) => x.status !== "cancelled")
    .reduce((sum, x) => sum + x.price * x.quantity, 0);

// Dùng chung cho tiền mặt và phiên QR, để hai luồng luôn tính cùng số tiền.
export function paymentQuote(s, user, body) {
  requirePermission(user, "pay");
  if (s.invoices.some((invoice) => invoice.orderId === body.orderId)) {
    throw new AppError(409, "Order đã thanh toán.");
  }
  const order = activeOrder(s, body.orderId);
  version(order, body.version);
  const billItems = order.items.filter((item) => item.status !== "cancelled");
  if (!billItems.length || billItems.some((item) => item.status !== "served")) {
    throw new AppError(409, "Cần phục vụ tất cả món trước khi thanh toán.");
  }
  const total = subtotal(order);
  const manualDiscount = number(body.discount ?? 0, "Giảm giá", 0, total, true);
  if (manualDiscount) {
    requirePermission(user, "discount");
    text(body.discountReason, "Lý do giảm giá", 200);
  }
  const customer = body.customerId
    ? find(s.customers, body.customerId, "Khách hàng")
    : null;
  if (customer && !customer.active)
    throw new AppError(409, "Khách hàng đã ngừng hoạt động.");
  const voucher = voucherQuote(s, customer, body, total);
  const discount = number(
    manualDiscount + (voucher?.amount ?? 0),
    "Tổng giảm giá",
    0,
    total,
    true,
  );
  return {
    order,
    billItems,
    total,
    discount,
    customer,
    voucher,
    due: total - discount,
  };
}
function items(s, input) {
  if (!Array.isArray(input) || input.length === 0 || input.length > 60)
    throw new AppError(422, "Order cần từ 1 đến 60 dòng món.");
  return input.map((x) => {
    const p = find(s.products, x.productId, "Món");
    if (!p.active || !p.available)
      throw new AppError(409, `${p.name} đã hết hoặc ngừng bán.`);
    return {
      id: id(),
      productId: p.id,
      name: p.name,
      price: p.price,
      quantity: number(x.quantity, "Số lượng", 1, 100, true),
      note: typeof x.note === "string" ? x.note.trim().slice(0, 200) : "",
      status: "pending",
    };
  });
}
function consume(s, o, item, user, nextMovementCode) {
  const recipe = s.recipes.filter((r) => r.productId === item.productId);
  for (const r of recipe) {
    const g = find(s.ingredients, r.ingredientId, "Nguyên liệu");
    const qty = Math.round(r.quantity * item.quantity * 1000) / 1000;
    if (g.stock < qty)
      throw new AppError(409, `Không đủ ${g.name} để chuẩn bị món.`);
    g.stock = Math.round((g.stock - qty) * 1000) / 1000;
    s.movements.push({
      id: nextMovementCode(),
      ingredientId: g.id,
      delta: -qty,
      reason: `Pha chế ${o.id} / ${item.name}`,
      userId: user.id,
      createdAt: now(),
    });
  }
}
function verifyReservation(s) {
  const problem = checkReservation(s);
  if (problem) throw new AppError(409, problem);
}
function description(value) {
  if (value == null || value === "") return "";
  return text(value, "Mô tả", 500);
}
function image(value) {
  if (value == null || value === "") return "";
  if (
    typeof value !== "string" ||
    value.length > 1500 ||
    !(
      /^https:\/\//.test(value) ||
      /^\/media\/[0-9a-f-]{36}\.(jpg|png|webp)$/.test(value)
    )
  )
    throw new AppError(422, "Ảnh phải là ảnh tải lên hoặc URL HTTPS.");
  return value;
}
function editCatalog(s, user, kind, key, b) {
  requirePermission(
    user,
    kind === "ingredients" ? "stock" : kind === "tables" ? "tables" : "catalog",
  );
  const list = s[kind];
  let v = key ? find(list, key, "Dữ liệu") : { id: id() };
  if (kind === "categories") v = { ...v, name: text(b.name, "Tên danh mục") };
  if (kind === "products") {
    find(s.categories, b.categoryId, "Danh mục");
    v = {
      ...v,
      name: text(b.name, "Tên món"),
      price: number(b.price, "Giá", 0, 100000000, true),
      categoryId: b.categoryId,
      available: b.available !== false,
      active: b.active !== false,
      icon: b.icon === "food" ? "food" : b.icon === "tea" ? "tea" : "coffee",
      imageUrl: image(b.imageUrl ?? v.imageUrl),
      description: description(b.description ?? v.description),
    };
  }
  if (kind === "tables") {
    if (key && s.orders.some((o) => o.status === "active" && o.tableId === key))
      throw new AppError(409, "Không chỉnh bàn đang có order.");
    v = {
      ...v,
      name: text(b.name, "Tên bàn"),
      area: text(b.area, "Khu vực"),
      capacity: number(b.capacity, "Số chỗ", 1, 50, true),
      status: v.status ?? "available",
      active: b.active !== false,
    };
  }
  if (kind === "ingredients")
    v = {
      ...v,
      name: text(b.name, "Tên nguyên liệu"),
      unit: text(b.unit, "Đơn vị", 120),
      stock: v.stock ?? 0,
      threshold: number(b.threshold ?? 0, "Ngưỡng cảnh báo", 0, 100000000),
      price: number(
        b.price ?? v.price ?? 0,
        "Giá nhập tham khảo",
        0,
        100000000,
        true,
      ),
      imageUrl: image(b.imageUrl ?? v.imageUrl),
      description: description(b.description ?? v.description),
    };
  if (
    s.integrationDemo &&
    ["products", "ingredients"].includes(kind) &&
    !v.sku
  ) {
    const prefix = kind === "products" ? "SP" : "NL";
    const last = Math.max(
      0,
      ...list.map((x) => Number((x.sku ?? "").replace(prefix, "")) || 0),
    );
    v.sku = `${prefix}${String(last + 1).padStart(3, "0")}`;
    v.catalogKey = id();
  }
  if (key) Object.assign(find(list, key, "Dữ liệu"), v);
  else list.push(v);
  return v;
}
export async function execute(store, user, command, body, key) {
  if (typeof key !== "string" || !/^[\w-]{8,100}$/.test(key))
    throw new AppError(422, "Thiếu Idempotency-Key hợp lệ.");
  const fingerprint = createHash("sha256")
    .update(JSON.stringify({ command, body }))
    .digest("hex");
  return store.transact((globalState) => {
    const current = find(globalState.users, user.id, "Tài khoản");
    if (!current.active || current.tokenVersion !== user.tokenVersion)
      throw new AppError(401, "Phiên đăng nhập đã bị thu hồi.");
    const shopId = requireShop(current);
    const shop = globalState.shops.find((item) => item.id === shopId);
    if (!shop?.active) {
      throw new AppError(403, "Gian hàng đang bị tạm khóa.");
    }
    const s = shopState(globalState, shopId);
    user = current;
    const previous = s.idempotency.find(
      (x) => x.userId === user.id && x.key === key,
    );
    if (previous) {
      if (previous.fingerprint !== fingerprint)
        throw new AppError(409, "Khóa thao tác đã dùng cho yêu cầu khác.");
      return previous.result;
    }
    // Đang chờ xác nhận QR thì giữ nguyên order và số tiền đã gửi cho khách.
    const pendingPayment = s.paymentIntents.find(
      (payment) =>
        payment.orderId === body.orderId &&
        payment.status === "pending" &&
        Date.parse(payment.expiresAt) > Date.now(),
    );
    if (
      pendingPayment &&
      [
        "order.add",
        "item.edit",
        "item.status",
        "order.cancel",
        "order.transfer",
        "order.pay",
      ].includes(command)
    ) {
      throw new AppError(
        409,
        "Đơn đang chờ thanh toán QR. Hủy phiên QR trước khi sửa hoặc thu tiền mặt.",
      );
    }
    // Mỗi bộ cấp mã dùng toàn bộ dữ liệu, kể cả gian hàng khác.
    // Chỉ quét danh sách khi nghiệp vụ thực sự cần loại mã đó.
    let movementCodes, documentCodes, lineCodes;
    const nextMovementCode = () => (movementCodes ??= stockCodeAllocator(globalState.movements, "BDK", 3))();
    const nextDocumentCode = () => (documentCodes ??= stockCodeAllocator(globalState.stockDocs, "PK", 6))();
    const nextLineCode = () => (lineCodes ??= stockCodeAllocator(globalState.stockDocs.flatMap(d => d.items), "CTPK", 3))();
    let result;
    switch (command) {
      case "order.create": {
        requirePermission(user, "order");
        const t = find(s.tables, body.tableId, "Bàn");
        if (
          !t.active ||
          t.status !== "available" ||
          s.orders.some((o) => o.tableId === t.id && o.status === "active")
        )
          throw new AppError(409, "Bàn không trống.");
        const o = {
          id: id(),
          tableId: t.id,
          tableName: t.name,
          userId: user.id,
          status: "active",
          version: 1,
          createdAt: now(),
          items: items(s, body.items),
        };
        number(subtotal(o), "Giá trị order", 0, 1000000000, true);
        s.orders.push(o);
        verifyReservation(s);
        t.status = "occupied";
        result = o;
        break;
      }
      case "order.transfer": {
        requirePermission(user, "order");
        const o = activeOrder(s, body.orderId);
        version(o, body.version);
        text(body.reason, "Lý do chuyển bàn", 200);
        const source = find(s.tables, o.tableId, "Bàn hiện tại");
        const target = find(s.tables, body.tableId, "Bàn đích");
        if (
          source.id === target.id ||
          !target.active ||
          target.status !== "available" ||
          s.orders.some((x) => x.status === "active" && x.tableId === target.id)
        )
          throw new AppError(409, "Bàn đích không trống.");
        o.tableId = target.id;
        o.tableName = target.name;
        o.version++;
        source.status = "dirty";
        target.status = "occupied";
        result = o;
        break;
      }
      case "order.add": {
        requirePermission(user, "order");
        const o = activeOrder(s, body.orderId);
        version(o, body.version);
        o.items.push(...items(s, body.items));
        verifyReservation(s);
        number(subtotal(o), "Giá trị order", 0, 1000000000, true);
        o.version++;
        result = o;
        break;
      }
      case "item.edit": {
        requirePermission(user, "order");
        const o = activeOrder(s, body.orderId);
        version(o, body.version);
        const item = find(o.items, body.itemId, "Dòng món");
        if (item.status !== "pending")
          throw new AppError(409, "Chỉ sửa món chưa bắt đầu chuẩn bị.");
        item.quantity = number(body.quantity, "Số lượng", 1, 100, true);
        verifyReservation(s);
        item.note =
          typeof body.note === "string" ? body.note.trim().slice(0, 200) : "";
        number(subtotal(o), "Giá trị order", 0, 1000000000, true);
        o.version++;
        result = o;
        break;
      }
      case "item.status": {
        const o = activeOrder(s, body.orderId);
        version(o, body.version);
        const i = find(o.items, body.itemId, "Dòng món");
        const next = body.status;
        if (next === "preparing" || next === "ready")
          requirePermission(user, "prepare");
        else if (next === "served") requirePermission(user, "serve");
        else if (next === "cancelled") requirePermission(user, "cancel");
        else throw new AppError(422, "Trạng thái không hợp lệ.");
        const allowed = {
          pending: ["preparing", "cancelled"],
          preparing: ["ready"],
          ready: ["served"],
          served: [],
          cancelled: [],
        };
        if (!allowed[i.status].includes(next))
          throw new AppError(
            409,
            "Không thể chuyển trạng thái này. Chỉ hủy món chưa pha chế.",
          );
        if (next === "preparing") consume(s, o, i, user, nextMovementCode);
        if (next === "cancelled") text(body.reason, "Lý do hủy", 200);
        i.status = next;
        o.version++;
        result = o;
        break;
      }
      case "order.cancel": {
        requirePermission(user, "cancel");
        const o = activeOrder(s, body.orderId);
        version(o, body.version);
        text(body.reason, "Lý do hủy", 200);
        if (o.items.some((i) => !["pending", "cancelled"].includes(i.status)))
          throw new AppError(409, "Chỉ hủy order chưa pha chế.");
        o.items.forEach((i) => (i.status = "cancelled"));
        o.status = "cancelled";
        o.version++;
        find(s.tables, o.tableId, "Bàn").status = "dirty";
        result = o;
        break;
      }
      case "order.pay": {
        const {
          order: o,
          billItems,
          total,
          discount,
          customer,
          due,
          voucher,
        } = paymentQuote(s, user, body);
        if (!["cash", "bank_transfer"].includes(body.method))
          throw new AppError(422, "Phương thức không hợp lệ.");
        if (body.method === "bank_transfer" && body.transferConfirmed !== true)
          throw new AppError(
            422,
            "Thu ngân cần xác nhận đã nhận chuyển khoản.",
          );
        const received =
          body.method === "cash"
            ? number(body.received, "Tiền khách đưa", due, 1000000000, true)
            : due;
        const invoice = {
          id: id(),
          number: `HD${String(s.invoices.length + 1).padStart(6, "0")}`,
          orderId: o.id,
          tableName: o.tableName,
          userId: user.id,
          customerId: customer?.id ?? null,
          voucherCode: voucher?.code ?? null,
          createdAt: now(),
          subtotal: total,
          discount,
          total: due,
          method: body.method,
          received,
          change: received - due,
          items: structuredClone(billItems),
        };
        s.invoices.push(invoice);
        if (customer) {
          customer.points = number(
            customer.points + Math.floor(due / 10000),
            "Điểm tích lũy",
            0,
            2147483647,
            true,
          );
          customer.totalSpent = number(
            customer.totalSpent + due,
            "Tổng chi tiêu",
            0,
            2147483647,
            true,
          );
        }
        o.status = "paid";
        o.version++;
        find(s.tables, o.tableId, "Bàn").status = "dirty";
        result = invoice;
        break;
      }
      case "table.clean": {
        requirePermission(user, "serve");
        const t = find(s.tables, body.tableId, "Bàn");
        if (t.status !== "dirty")
          throw new AppError(409, "Bàn chưa ở trạng thái cần dọn.");
        t.status = "available";
        result = t;
        break;
      }
      case "catalog.save": {
        if (
          !["categories", "products", "tables", "ingredients"].includes(
            body.kind,
          )
        )
          throw new AppError(422, "Loại dữ liệu không hợp lệ.");
        result = editCatalog(s, user, body.kind, body.id, body.data ?? {});
        if (body.kind === "ingredients") verifyReservation(s);
        break;
      }
      case "catalog.delete": {
        requirePermission(user, body.kind === "tables" ? "tables" : "catalog");
        if (!["categories", "products", "tables"].includes(body.kind))
          throw new AppError(422, "Loại dữ liệu không hợp lệ.");
        const v = find(s[body.kind], body.id, "Dữ liệu");
        if (body.kind === "categories") {
          if (s.products.some((p) => p.categoryId === v.id))
            throw new AppError(409, "Danh mục còn món.");
          s.categories = s.categories.filter((x) => x.id !== v.id);
        } else {
          if (
            body.kind === "tables" &&
            s.orders.some((o) => o.tableId === v.id && o.status === "active")
          )
            throw new AppError(409, "Bàn đang có order.");
          v.active = false;
        }
        result = { ok: true };
        break;
      }
      case "customer.save": {
        requirePermission(user, "order");
        const old = body.id ? find(s.customers, body.id, "Khách hàng") : null;
        if (
          body.active === false ||
          (old && !old.active && body.active !== false)
        )
          requirePermission(user, "catalog");
        const phone = typeof body.phone === "string" ? body.phone.trim() : "";
        if (phone && !/^\+?[0-9]{9,15}$/.test(phone))
          throw new AppError(422, "Số điện thoại cần 9–15 chữ số.");
        if (
          phone &&
          s.customers.some((c) => c.id !== old?.id && c.phone === phone)
        )
          throw new AppError(409, "Số điện thoại đã được sử dụng.");
        if (
          old?.memberId &&
          (old.phone !== phone ||
            old.name !== text(body.name, "Tên khách hàng"))
        ) {
          throw new AppError(
            409,
            "Khách là thành viên chuỗi. Sửa hồ sơ tại Vận hành chuỗi → Thành viên để đồng bộ các chi nhánh.",
          );
        }
        const customer = {
          id: old?.id ?? id(),
          name: text(body.name, "Tên khách hàng"),
          phone,
          points: old?.points ?? 0,
          totalSpent: old?.totalSpent ?? 0,
          active: body.active !== false,
          createdAt: old?.createdAt ?? now(),
        };
        if (old) Object.assign(old, customer);
        else s.customers.push(customer);
        result = customer;
        break;
      }
      case "stock.adjust": {
        requirePermission(user, "stock");
        const g = find(s.ingredients, body.ingredientId, "Nguyên liệu");
        const delta = number(
          body.delta,
          "Số lượng thay đổi",
          -100000000,
          100000000,
        );
        if (Math.round(delta * 1000) / 1000 !== delta)
          throw new AppError(422, "Số lượng tối đa 3 chữ số thập phân.");
        if (delta === 0 || g.stock + delta < 0)
          throw new AppError(
            422,
            "Không được tạo tồn âm hoặc điều chỉnh bằng 0.",
          );
        const reason = text(body.reason, "Lý do", 200);
        g.stock = Math.round((g.stock + delta) * 1000) / 1000;
        verifyReservation(s);
        s.movements.push({
          id: nextMovementCode(),
          ingredientId: g.id,
          delta,
          reason,
          userId: user.id,
          createdAt: now(),
        });
        result = g;
        break;
      }
      case "stock.document": {
        requirePermission(user, "stock");
        const kind = body.kind;
        if (!["receipt", "issue", "count"].includes(kind))
          throw new AppError(422, "Loại phiếu kho không hợp lệ.");
        if (
          !Array.isArray(body.lines) ||
          !body.lines.length ||
          body.lines.length > 60
        )
          throw new AppError(422, "Phiếu kho cần từ 1 đến 60 nguyên liệu.");
        const reason = text(body.note, "Lý do", 200);
        const reference = text(body.reference, "Số chứng từ", 100);
        if (s.stockDocs.some((d) => d.reference === reference))
          throw new AppError(409, "Số chứng từ đã tồn tại.");
        const seen = new Set(),
          docId = nextDocumentCode(),
          rows = [];
        for (const line of body.lines) {
          const ingredient = find(
            s.ingredients,
            line.ingredientId,
            "Nguyên liệu",
          );
          if (seen.has(ingredient.id))
            throw new AppError(
              422,
              "Mỗi nguyên liệu chỉ xuất hiện một lần trong phiếu.",
            );
          seen.add(ingredient.id);
          const quantity = number(
            line.quantity,
            "Số lượng",
            kind === "count" ? 0 : 0.001,
            100000000,
          );
          if (Math.round(quantity * 1000) / 1000 !== quantity)
            throw new AppError(422, "Số lượng tối đa 3 chữ số thập phân.");
          const previousQty = ingredient.stock;
          // Phiếu kiểm kê mới gửi tồn lúc bắt đầu đếm. Không ghi đè
          // thay đổi do order/nhập xuất phát sinh trong lúc kiểm kê.
          if (kind === "count" && line.expectedStock !== undefined) {
            const expected = number(line.expectedStock, "Tồn lúc kiểm kê", 0, 100000000);
            if (Math.round(expected * 1000) !== Math.round(previousQty * 1000)) {
              throw new AppError(409, `Tồn kho ${ingredient.name} đã thay đổi. Hãy tải lại và kiểm đếm lại.`);
            }
          }
          const changeQty =
            kind === "count"
              ? Math.round((quantity - previousQty) * 1000) / 1000
              : kind === "receipt"
                ? quantity
                : -quantity;
          const newQty = Math.round((previousQty + changeQty) * 1000) / 1000;
          if (newQty < 0)
            throw new AppError(409, `Không đủ ${ingredient.name} để xuất kho.`);
          ingredient.stock = newQty;
          verifyReservation(s);
          rows.push({
            id: nextLineCode(),
            ingredientId: ingredient.id,
            previousQty,
            changeQty,
            newQty,
          });
          if (changeQty !== 0)
            s.movements.push({
              id: nextMovementCode(),
              ingredientId: ingredient.id,
              delta: changeQty,
              reason: `${reference}: ${reason}`,
              userId: user.id,
              createdAt: now(),
            });
        }
        const doc = {
          id: docId,
          kind,
          reference,
          note: reason,
          userId: user.id,
          createdAt: now(),
          items: rows,
        };
        s.stockDocs.push(doc);
        result = doc;
        break;
      }
      case "cash.record": {
        requirePermission(user, "cashbook_write");
        if (!["income", "expense"].includes(body.kind))
          throw new AppError(422, "Loại thu chi không hợp lệ.");
        if (!["cash", "bank_transfer"].includes(body.method))
          throw new AppError(422, "Phương thức không hợp lệ.");
        const entry = {
          id: id(),
          kind: body.kind,
          category: text(body.category, "Danh mục thu chi"),
          amount: number(body.amount, "Số tiền", 1, 1000000000, true),
          method: body.method,
          note: text(body.note, "Nội dung", 200),
          userId: user.id,
          createdAt: now(),
        };
        s.cashEntries.push(entry);
        result = entry;
        break;
      }
      case "recipe.save": {
        requirePermission(user, "catalog");
        find(s.products, body.productId, "Món");
        find(s.ingredients, body.ingredientId, "Nguyên liệu");
        const quantity = number(body.quantity, "Định mức", 0, 1000000);
        if (Math.round(quantity * 1000) / 1000 !== quantity)
          throw new AppError(422, "Định mức tối đa 3 chữ số thập phân.");
        s.recipes = s.recipes.filter(
          (r) =>
            !(
              r.productId === body.productId &&
              r.ingredientId === body.ingredientId
            ),
        );
        if (quantity > 0)
          s.recipes.push({
            id: id(),
            productId: body.productId,
            ingredientId: body.ingredientId,
            quantity,
          });
        verifyReservation(s);
        result = { ok: true };
        break;
      }
      case "user.save": {
        requirePermission(user, "users");
        const old = body.id ? find(s.users, body.id, "Tài khoản") : null;
        const role = body.role;
        if (!roles.includes(role))
          throw new AppError(422, "Vai trò không hợp lệ.");
        if (role === "admin" || old?.role === "admin")
          throw new AppError(
            403,
            "Không cấp tài khoản quản trị hệ thống trong gian hàng. Tài khoản này chỉ được khởi tạo riêng trên máy chủ.",
          );
        if (old && s.shops[0]?.ownerId === old.id && user.id !== old.id)
          throw new AppError(403, "Chỉ chủ gian hàng được sửa tài khoản chủ.");
        if (
          old &&
          s.shops[0]?.ownerId === old.id &&
          (role !== old.role || body.active === false)
        )
          throw new AppError(
            409,
            "Không thể khóa hoặc đổi vai trò chủ gian hàng.",
          );
        const username = text(body.username, "Tên đăng nhập", 50).toLowerCase();
        if (!/^[a-z0-9_.-]+$/.test(username))
          throw new AppError(
            422,
            "Tên đăng nhập chỉ gồm chữ không dấu, số, dấu chấm, gạch.",
          );
        if (s.users.some((u) => u.id !== body.id && u.username === username))
          throw new AppError(409, "Tên đăng nhập đã tồn tại.");
        if (body.id === user.id && (role !== old.role || body.active === false))
          throw new AppError(409, "Không tự khóa hoặc đổi vai trò của mình.");
        if (
          old?.role === "manager" &&
          old.active &&
          (role !== "manager" || body.active === false) &&
          s.users.filter((u) => u.role === "manager" && u.active).length === 1
        )
          throw new AppError(409, "Cần ít nhất một quản lý hoạt động.");
        const u = {
          id: old?.id ?? id(),
          shopId,
          username,
          name: text(body.name, "Họ tên"),
          role,
          active: body.active !== false,
          passwordHash: old?.passwordHash,
          tokenVersion: (old?.tokenVersion ?? -1) + 1,
        };
        if (body.password || !old) {
          const password = text(body.password, "Mật khẩu", 128);
          if (password.length < 10)
            throw new AppError(422, "Mật khẩu cần ít nhất 10 ký tự.");
          u.passwordHash = hashPassword(password);
        }
        if (old) Object.assign(old, u);
        else s.users.push(u);
        result = publicUser(u);
        break;
      }
      default:
        throw new AppError(404, "Không có thao tác này.");
    }
    s.revision++;
    queueBusinessNotification(s, user, command, body, result, key);
    const timestamp = now();
    s.audit.push({
      id: id(),
      userId: user.id,
      command,
      entityId: result.id ?? body.orderId ?? body.id ?? null,
      reason: body.reason ?? body.discountReason ?? "",
      createdAt: timestamp,
    });
    s.outbox.push({
      id: id(),
      revision: s.revision,
      createdAt: timestamp,
      published: false,
    });
    const safeResult = structuredClone(result);
    s.idempotency.push({
      id: id(),
      userId: user.id,
      key,
      fingerprint,
      result: safeResult,
      createdAt: timestamp,
    });
    mergeShopState(globalState, s, shopId);
    if (command === "order.pay") {
      recordChainSale(globalState, { ...safeResult, shopId });
    }
    return safeResult;
  });
}
export function view(s, user) {
  s = stateForUser(s, user);
  const can = (p) => permissions[user.role]?.includes(p);
  return {
    revision: s.revision,
    operationsDemo: s.integrationDemo === true && Boolean(s.shops[0]?.chainId),
    vouchers:
      can("pay") && s.integrationDemo
        ? (s.vouchers ?? []).filter(
            (v) =>
              v.chainId === s.shops[0]?.chainId &&
              v.status === "available" &&
              Date.parse(v.expiresAt) > Date.now(),
          )
        : [],
    shop: s.shops[0]
      ? {
          id: s.shops[0].id,
          code: s.shops[0].code,
          name: s.shops[0].name,
          type: s.shops[0].type,
          active: s.shops[0].active,
          ownerId: s.shops[0].ownerId,
          logoUrl: s.shops[0].logoUrl ?? "",
          bannerUrl: s.shops[0].bannerUrl ?? "",
          description: s.shops[0].description ?? "",
          brandColor: s.shops[0].brandColor ?? "#28634F",
        }
      : null,
    user: publicUser(user),
    permissions: permissions[user.role],
    categories: s.categories,
    products: s.products
      .filter((p) => p.active || can("catalog"))
      .map((p) => ({
        ...p,
        availablePortions: availablePortions(s, p.id),
        hasRecipe: s.recipes.some((r) => r.productId === p.id),
      })),
    customers:
      can("order") || can("report")
        ? s.customers.filter((c) => c.active || can("report"))
        : [],
    tables: s.tables.filter((t) => t.active || can("tables")),
    orders:
      can("stock") && !can("order") && !can("prepare")
        ? []
        : s.orders
            .filter((o) => o.status === "active")
            .map((o) => ({
              ...o,
              subtotal: can("prepare") && !can("pay") ? null : subtotal(o),
              items: o.items.map((i) =>
                can("prepare") && !can("pay") ? { ...i, price: 0 } : i,
              ),
            })),
    ingredients: can("stock") || can("catalog") ? s.ingredients : [],
    recipes: can("catalog") || can("order") || can("stock") ? s.recipes : [],
    movements: can("stock") ? s.movements.slice(-200).reverse() : [],
    stockDocs: can("stock") ? s.stockDocs.slice(-200).reverse() : [],
    users: can("users")
      ? s.users.filter((u) => u.role !== "admin").map(publicUser)
      : [],
  };
}
export function report(s, from, to) {
  if (
    !/^\d{4}-\d{2}-\d{2}$/.test(from) ||
    !/^\d{4}-\d{2}-\d{2}$/.test(to) ||
    from > to
  )
    throw new AppError(422, "Khoảng ngày không hợp lệ.");
  for (const value of [from, to]) {
    const d = new Date(`${value}T00:00:00Z`);
    if (!Number.isFinite(d.getTime()) || d.toISOString().slice(0, 10) !== value)
      throw new AppError(422, "Ngày không tồn tại trong lịch.");
  }
  const start = new Date(`${from}T00:00:00+07:00`).getTime(),
    end = new Date(`${to}T00:00:00+07:00`).getTime() + 86400000;
  if (!Number.isFinite(start) || !Number.isFinite(end))
    throw new AppError(422, "Ngày không hợp lệ.");
  const invoices = s.invoices.filter(
    (i) => Date.parse(i.createdAt) >= start && Date.parse(i.createdAt) < end,
  );
  const top = {};
  const daily = {};
  for (const i of invoices) {
    const date = new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Ho_Chi_Minh",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date(i.createdAt));
    daily[date] = (daily[date] ?? 0) + i.total;
    for (const item of i.items) {
      const p = top[item.productId] ?? {
        name: item.name,
        quantity: 0,
        revenue: 0,
      };
      p.quantity += item.quantity;
      p.revenue += item.quantity * item.price;
      top[item.productId] = p;
    }
  }
  return {
    from,
    to,
    revenue: invoices.reduce((a, i) => a + i.total, 0),
    discount: invoices.reduce((a, i) => a + i.discount, 0),
    count: invoices.length,
    quantity: invoices.reduce(
      (a, i) => a + i.items.reduce((b, x) => b + x.quantity, 0),
      0,
    ),
    top: Object.values(top)
      .sort((a, b) => b.quantity - a.quantity)
      .slice(0, 10),
    daily: Object.entries(daily)
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([date, revenue]) => ({ date, revenue })),
    invoices: invoices.slice().reverse(),
  };
}

export function cashbook(s, from, to) {
  const settled = report(s, from, to).invoices;
  const start = Date.parse(`${from}T00:00:00+07:00`);
  const end = Date.parse(`${to}T00:00:00+07:00`) + 86400000;
  const manual = s.cashEntries.filter(
    (e) => Date.parse(e.createdAt) >= start && Date.parse(e.createdAt) < end,
  );
  const entries = [
    ...settled.map((i) => ({
      id: i.id,
      kind: "income",
      category: "Bán hàng",
      amount: i.total,
      method: i.method,
      note: `${i.number} · ${i.tableName}`,
      userId: i.userId,
      createdAt: i.createdAt,
      source: "invoice",
    })),
    ...manual.map((e) => ({ ...e, source: "manual" })),
  ].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  const income = entries
    .filter((e) => e.kind === "income")
    .reduce((sum, e) => sum + e.amount, 0);
  const expense = entries
    .filter((e) => e.kind === "expense")
    .reduce((sum, e) => sum + e.amount, 0);
  return { from, to, income, expense, balance: income - expense, entries };
}
