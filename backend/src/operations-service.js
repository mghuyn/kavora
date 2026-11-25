import { randomUUID, createHash } from "node:crypto";
import { AppError, permissions, publicUser } from "./security.js";
import { execute, number, text, report, stockCodeAllocator } from "./domain.js";
import { shopState } from "./tenancy.js";
import { checkReservation } from "./availability.js";
import { syncMemberCustomers } from "./loyalty-service.js";

const id = () => randomUUID();
const round = (n) => Math.round(n * 1000) / 1000;
const now = () => new Date().toISOString();
const code = (prefix, rows) =>
  `${prefix}${String(rows.length + 1).padStart(6, "0")}`;
const reject = (message, status = 409) => {
  throw new AppError(status, message);
};
const quantity = (value) => {
  number(value, "Số lượng", 0.001, 10000000);
  if (round(value) !== value) {
    reject("Số lượng tối đa 3 chữ số thập phân.", 422);
  }
  return value;
};
const phone = (value) => {
  const result = text(value, "Số điện thoại", 15).replace(/\s/g, "");
  if (!/^(0\d{9}|\+84\d{9})$/.test(result)) {
    reject("Nhập số điện thoại Việt Nam hợp lệ.", 422);
  }
  return result.replace(/^\+84/, "0");
};
const monthOf = (date) =>
  new Date(Date.parse(date) + 7 * 3600000).toISOString().slice(0, 7);

// Quyền được đọc lại từ dữ liệu trên server ở mỗi thao tác, không nhận role từ Flutter.
export function operationContext(state, tokenUser) {
  if (!state.integrationDemo) {
    reject("Phần vận hành mới đang dành cho bản demo.", 503);
  }
  const user = state.users.find((u) => u.id === tokenUser.id);
  if (
    !user?.active ||
    user.tokenVersion !== tokenUser.tokenVersion ||
    user.shopId !== tokenUser.shopId
  ) {
    reject("Phiên đăng nhập đã bị thu hồi.", 401);
  }
  const home = state.shops.find((s) => s.id === user.shopId && s.active);
  const chain = state.chains.find((c) => c.id === home?.chainId);
  if (!chain || user.role === "admin") {
    reject("Gian hàng chưa thuộc chuỗi demo.", 403);
  }
  const grant = state.chainGrants.find(
    (g) => g.chainId === chain.id && g.userId === user.id && g.active,
  );
  const role =
    chain.ownerId === user.id
      ? "owner"
      : (grant?.role ?? (user.role === "manager" ? "branch" : "employee"));
  const allShops = state.shops.filter(
    (s) => s.chainId === chain.id && s.active,
  );
  const shopIds =
    role === "owner"
      ? allShops.map((s) => s.id)
      : role === "regional"
        ? allShops.filter((s) => grant.shopIds.includes(s.id)).map((s) => s.id)
        : [home.id];
  const manage = ["owner", "regional", "branch"].includes(role);
  const can = (permission) =>
    manage || permissions[user.role]?.includes(permission);
  const workShopIds = allShops
    .filter(
      (shop) =>
        shop.id === home.id || (user.workShopIds ?? []).includes(shop.id),
    )
    .map((shop) => shop.id);
  return {
    user,
    chain,
    home,
    role,
    shopIds,
    allShops,
    manage,
    can,
    workShopIds,
  };
}
function scope(c, shopId, permission) {
  if (!c.shopIds.includes(shopId) || !c.can(permission)) {
    reject("Bạn không có quyền với chi nhánh này.", 403);
  }
}
function findRow(rows, key, chainId, label) {
  const row = rows.find((r) => r.id === key && r.chainId === chainId);
  if (!row) {
    reject(`${label} không tồn tại trong chuỗi.`, 404);
  }
  return row;
}
function checkVersion(row, expected) {
  if (row.version !== expected) {
    reject("Dữ liệu đã thay đổi. Hãy tải lại trước khi thao tác.");
  }
}
function stockLine(state, shopId, sku) {
  const row = state.ingredients.find(
    (g) => g.shopId === shopId && g.sku === sku,
  );
  if (!row) {
    reject(`Chi nhánh chưa có nguyên liệu ${sku}.`, 422);
  }
  return row;
}
function movement(state, ingredient, delta, transfer, user) {
  const stock = round(ingredient.stock + delta);
  number(stock, "Tồn kho", 0, 1000000000);
  ingredient.stock = stock;
  state.movements.push({
    id: stockCodeAllocator(state.movements, "BDK", 3)(),
    shopId: ingredient.shopId,
    ingredientId: ingredient.id,
    delta,
    reason: `Điều chuyển ${transfer.number}`,
    userId: user.id,
    createdAt: now(),
  });
}
function reservation(state, shopId) {
  const problem = checkReservation(shopState(state, shopId));
  if (problem) {
    reject(problem);
  }
}
function shiftValue(row) {
  const minutes = row.outAt
    ? Math.max(
        0,
        Math.floor((Date.parse(row.outAt) - Date.parse(row.inAt)) / 60000) -
          row.breakMinutes,
      )
    : 0;
  return { ...row, minutes, wage: Math.round((minutes * row.hourlyRate) / 60) };
}

export class OperationsService {
  constructor(store, env = {}) {
    this.store = store;
    this.env = env;
  }
  enabled() {
    if ((this.env.STORAGE ?? "demo") !== "demo") {
      reject("API vận hành mới chưa lưu SQL; hãy dùng STORAGE=demo.", 503);
    }
  }
  async snapshot(user) {
    this.enabled();
    const state = await this.store.read(),
      c = operationContext(state, user);
    const own = (r) => c.shopIds.includes(r.shopId);
    const inChain = (r) => r.chainId === c.chain.id;
    const memberAccess = c.can("pay") || c.can("order");
    const customerIds = new Set(state.customers.filter(own).map((r) => r.id));
    return {
      mode: "demo",
      chain: c.chain,
      role: c.role,
      homeShopId: c.home.id,
      workShopIds: c.workShopIds,
      permissions: {
        manage: c.manage,
        owner: c.role === "owner",
        stock: c.can("stock"),
        catalog: c.can("catalog"),
        members: memberAccess,
        order: c.can("order"),
        report: c.can("report"),
      },
      branches: c.allShops.map(({ id, code, name, region }) => ({
        id,
        code,
        name,
        region,
        accessible: c.shopIds.includes(id),
      })),
      products:
        c.can("order") || c.can("catalog") ? state.products.filter(own) : [],
      ingredients: c.can("stock") ? state.ingredients.filter(own) : [],
      transfers: c.can("stock")
        ? state.transfers
            .filter(
              (r) =>
                inChain(r) &&
                (c.shopIds.includes(r.fromShopId) ||
                  c.shopIds.includes(r.toShopId)),
            )
            .slice(-80)
            .reverse()
        : [],
      recipeVersions: c.can("catalog")
        ? state.recipeVersions.filter(inChain).slice(-30).reverse()
        : [],
      members: memberAccess ? state.members.filter(inChain) : [],
      vouchers: memberAccess
        ? state.vouchers.filter(inChain).slice(-60).reverse()
        : [],
      loyaltyEntries: memberAccess
        ? state.loyaltyEntries
            .filter((r) => inChain(r) && own(r))
            .slice(-30)
            .reverse()
        : [],
      users: c.manage
        ? state.users
            .filter(own)
            .map((u) => ({
              ...publicUser(u),
              hourlyRate: u.hourlyRate ?? 30000,
            }))
        : [publicUser(c.user)],
      grants: c.role === "owner" ? state.chainGrants.filter(inChain) : [],
      shifts: state.shifts
        .filter(
          (r) => inChain(r) && (r.userId === c.user.id || (c.manage && own(r))),
        )
        .slice(-100)
        .reverse()
        .map(shiftValue),
      deliveries:
        c.can("order") || c.can("prepare")
          ? state.deliveries
              .filter(own)
              .slice(-50)
              .reverse()
              .map((d) => ({
                ...d,
                items: (
                  state.orders.find((o) => o.id === d.orderId)?.items ?? []
                ).map((item) => (c.can("pay") ? item : { ...item, price: 0 })),
              }))
          : [],
      jobs: c.manage ? state.serviceJobs.filter(own).slice(-60).reverse() : [],
      invoices: c.can("invoices")
        ? state.invoices.filter(own).slice(-40).reverse()
        : [],
      tables: c.can("order")
        ? state.tables.filter((t) => t.shopId === c.home.id && t.active)
        : [],
      audit: c.manage
        ? state.operationAudit
            .filter(
              (r) =>
                inChain(r) && r.shopIds.every((s) => c.shopIds.includes(s)),
            )
            .slice(-25)
            .reverse()
        : [],
      customerCount: customerIds.size,
    };
  }

  async execute(user, command, body, key) {
    this.enabled();
    if (typeof key !== "string" || !/^[A-Za-z0-9_-]{16,100}$/.test(key)) {
      reject("Thiếu Idempotency-Key hợp lệ.", 422);
    }
    if (!body || Array.isArray(body) || typeof body !== "object") {
      reject("Nội dung yêu cầu không hợp lệ.", 422);
    }
    const fingerprint = createHash("sha256")
      .update(JSON.stringify({ command, body }))
      .digest("hex");
    return this.store.transact(async (state) => {
      const c = operationContext(state, user);
      const prior = state.operationRequests.find(
        (r) => r.userId === c.user.id && r.key === key,
      );
      if (prior) {
        if (prior.fingerprint !== fingerprint) {
          reject("Khóa yêu cầu đã dùng cho nội dung khác.");
        }
        return prior.result;
      }
      const result = await this.run(state, c, command, body, key);
      const createdAt = now();
      state.revision++;
      // Chỉ ghi tên thao tác và mã đối tượng; không ghi mật khẩu hay nội dung khóa API.
      state.operationAudit.push({
        id: id(),
        chainId: c.chain.id,
        userId: c.user.id,
        shopIds: c.shopIds,
        command,
        entityId: result.id ?? null,
        createdAt,
      });
      for (const shopId of c.shopIds) {
        state.outbox.push({
          id: id(),
          shopId,
          revision: state.revision,
          createdAt,
          published: false,
        });
      }
      state.operationRequests.push({
        id: id(),
        userId: c.user.id,
        key,
        fingerprint,
        result: structuredClone(result),
      });
      return result;
    });
  }

  async run(s, c, command, b, key) {
    switch (command) {
      case "grant.save": {
        if (c.role !== "owner") {
          reject("Chỉ chủ chuỗi được cấp phạm vi chi nhánh.", 403);
        }
        const target = s.users.find(
          (u) =>
            u.id === b.userId &&
            c.allShops.some((shop) => shop.id === u.shopId),
        );
        if (
          !target ||
          target.id === c.chain.ownerId ||
          target.role === "admin"
        ) {
          reject("Tài khoản nhận quyền không hợp lệ.", 422);
        }
        if (!["regional", "branch", "employee"].includes(b.role)) {
          reject("Vai trò chuỗi không hợp lệ.", 422);
        }
        if (
          !Array.isArray(b.shopIds) ||
          !b.shopIds.length ||
          new Set(b.shopIds).size !== b.shopIds.length ||
          b.shopIds.some((sid) => !c.shopIds.includes(sid))
        ) {
          reject("Phạm vi chi nhánh không hợp lệ.", 422);
        }
        if (
          b.role !== "regional" &&
          (b.shopIds.length !== 1 || b.shopIds[0] !== target.shopId)
        ) {
          reject(
            "Quyền nhân viên/chi nhánh chỉ gắn với gian hàng của tài khoản.",
            422,
          );
        }
        if (b.role === "branch" && target.role !== "manager") {
          reject("Quản lý chi nhánh cần tài khoản có vai trò quản lý.", 422);
        }
        let grant = s.chainGrants.find(
          (g) => g.chainId === c.chain.id && g.userId === target.id,
        );
        if (!grant) {
          grant = { id: id(), chainId: c.chain.id, userId: target.id };
          s.chainGrants.push(grant);
        }
        Object.assign(grant, {
          role: b.role,
          shopIds: [...b.shopIds],
          active: true,
        });
        return grant;
      }
      case "transfer.create": {
        scope(c, b.fromShopId, "stock");
        scope(c, b.toShopId, "stock");
        if (b.fromShopId === b.toShopId) {
          reject("Chọn hai chi nhánh khác nhau.", 422);
        }
        if (!Array.isArray(b.lines) || !b.lines.length || b.lines.length > 40) {
          reject("Phiếu cần 1–40 nguyên liệu.", 422);
        }
        const seen = new Set();
        const lines = b.lines.map((line) => {
          const from = stockLine(s, b.fromShopId, line.sku),
            to = stockLine(s, b.toShopId, line.sku);
          if (
            seen.has(from.sku) ||
            from.unit !== to.unit ||
            !from.catalogKey ||
            from.catalogKey !== to.catalogKey
          ) {
            reject("Nguyên liệu bị lặp hoặc không cùng đơn vị tính.", 422);
          }
          seen.add(from.sku);
          return {
            sku: from.sku,
            catalogKey: from.catalogKey,
            name: from.name,
            unit: from.unit,
            quantity: quantity(line.quantity),
          };
        });
        const row = {
          id: id(),
          chainId: c.chain.id,
          number: code("DC", s.transfers),
          fromShopId: b.fromShopId,
          toShopId: b.toShopId,
          lines,
          note: text(b.note, "Lý do điều chuyển", 200),
          status: "draft",
          version: 1,
          createdBy: c.user.id,
          createdAt: now(),
        };
        s.transfers.push(row);
        return row;
      }
      case "transfer.dispatch":
      case "transfer.receive":
      case "transfer.cancel": {
        const row = findRow(s.transfers, b.id, c.chain.id, "Phiếu điều chuyển");
        scope(
          c,
          command === "transfer.receive" ? row.toShopId : row.fromShopId,
          "stock",
        );
        checkVersion(row, b.version);
        for (const line of row.lines) {
          if (
            stockLine(s, row.fromShopId, line.sku).unit !== line.unit ||
            stockLine(s, row.toShopId, line.sku).unit !== line.unit ||
            stockLine(s, row.fromShopId, line.sku).catalogKey !==
              line.catalogKey ||
            stockLine(s, row.toShopId, line.sku).catalogKey !== line.catalogKey
          ) {
            reject("Đơn vị nguyên liệu đã thay đổi; cần kiểm tra lại phiếu.");
          }
        }
        if (command === "transfer.dispatch") {
          if (row.status !== "draft") {
            reject("Chỉ xuất phiếu đang soạn.");
          }
          for (const line of row.lines) {
            movement(
              s,
              stockLine(s, row.fromShopId, line.sku),
              -line.quantity,
              row,
              c.user,
            );
          }
          reservation(s, row.fromShopId);
          row.status = "dispatched";
          row.dispatchedAt = now();
        } else if (command === "transfer.receive") {
          if (row.status !== "dispatched") {
            reject("Phiếu chưa được xuất kho hoặc đã nhận.");
          }
          for (const line of row.lines) {
            movement(
              s,
              stockLine(s, row.toShopId, line.sku),
              line.quantity,
              row,
              c.user,
            );
          }
          row.status = "received";
          row.receivedAt = now();
        } else {
          if (!["draft", "dispatched"].includes(row.status)) {
            reject("Phiếu đã nhận hoặc đã hủy.");
          }
          row.cancelReason = text(b.reason, "Lý do hủy", 200);
          if (row.status === "dispatched") {
            for (const line of row.lines) {
              movement(
                s,
                stockLine(s, row.fromShopId, line.sku),
                line.quantity,
                row,
                c.user,
              );
            }
          }
          row.status = "cancelled";
        }
        row.version++;
        return row;
      }
      case "recipe.publish": {
        const product = s.products.find((p) => p.id === b.productId);
        if (!product) {
          reject("Món nguồn không tồn tại.", 404);
        }
        scope(c, product.shopId, "catalog");
        if (
          !product.sku ||
          !Array.isArray(b.shopIds) ||
          !b.shopIds.length ||
          new Set(b.shopIds).size !== b.shopIds.length
        ) {
          reject("Món cần SKU chung và danh sách chi nhánh hợp lệ.", 422);
        }
        const lines = s.recipes
          .filter(
            (r) => r.productId === product.id && r.shopId === product.shopId,
          )
          .map((r) => {
            const g = s.ingredients.find(
              (g) => g.id === r.ingredientId && g.shopId === product.shopId,
            );
            if (!g?.sku) {
              reject("Nguyên liệu chưa có SKU chung.", 422);
            }
            return {
              sku: g.sku,
              catalogKey: g.catalogKey,
              unit: g.unit,
              name: g.name,
              quantity: r.quantity,
            };
          });
        if (!lines.length) {
          reject("Món nguồn chưa có công thức.", 422);
        }
        for (const sid of b.shopIds) {
          scope(c, sid, "catalog");
          const target = s.products.find(
            (p) => p.shopId === sid && p.sku === product.sku && p.active,
          );
          if (
            !target ||
            !product.catalogKey ||
            target.catalogKey !== product.catalogKey
          ) {
            reject(`Chi nhánh chưa liên kết món chung ${product.sku}.`, 422);
          }
          const recipe = lines.map((line) => {
            const g = stockLine(s, sid, line.sku);
            if (
              g.unit !== line.unit ||
              !line.catalogKey ||
              g.catalogKey !== line.catalogKey
            ) {
              reject("Mã liên kết hoặc đơn vị nguyên liệu không khớp.", 422);
            }
            return {
              id: id(),
              shopId: sid,
              productId: target.id,
              ingredientId: g.id,
              quantity: line.quantity,
            };
          });
          s.recipes = s.recipes.filter(
            (r) => r.shopId !== sid || r.productId !== target.id,
          );
          s.recipes.push(...recipe);
          reservation(s, sid);
        }
        const version =
          s.recipeVersions.filter(
            (r) => r.chainId === c.chain.id && r.sku === product.sku,
          ).length + 1;
        const row = {
          id: id(),
          chainId: c.chain.id,
          sku: product.sku,
          name: product.name,
          version,
          lines,
          shopIds: b.shopIds,
          createdAt: now(),
          createdBy: c.user.id,
        };
        s.recipeVersions.push(row);
        return row;
      }
      case "member.create": {
        scope(c, c.home.id, "order");
        const contact = phone(b.phone);
        if (
          s.members.some((m) => m.chainId === c.chain.id && m.phone === contact)
        ) {
          reject("Số điện thoại đã có thẻ thành viên.");
        }
        const row = {
          id: id(),
          chainId: c.chain.id,
          code: code("TV", s.members),
          name: text(b.name, "Tên khách"),
          phone: contact,
          points: 0,
          totalSpent: 0,
          active: true,
        };
        s.members.push(row);
        for (const shop of c.allShops) {
          const customer = s.customers.find(
            (x) => x.shopId === shop.id && x.phone === contact,
          );
          if (
            customer?.memberId ||
            (customer && (customer.points > 0 || customer.totalSpent > 0))
          ) {
            reject(
              "Khách đã có lịch sử riêng. Cần đối soát điểm trước khi gộp vào chuỗi.",
            );
          }
          if (customer) {
            Object.assign(customer, {
              memberId: row.id,
              points: 0,
              totalSpent: 0,
            });
          } else {
            s.customers.push({
              id: id(),
              shopId: shop.id,
              memberId: row.id,
              name: row.name,
              phone: contact,
              points: 0,
              totalSpent: 0,
              active: true,
              createdAt: now(),
            });
          }
        }
        return row;
      }
      case "member.update": {
        scope(c, c.home.id, "order");
        const member = findRow(s.members, b.id, c.chain.id, "Thành viên");
        const contact = phone(b.phone),
          memberName = text(b.name, "Tên thành viên");
        if (
          s.members.some(
            (m) =>
              m.chainId === c.chain.id &&
              m.id !== member.id &&
              m.phone === contact,
          ) ||
          s.customers.some(
            (x) =>
              c.allShops.some((shop) => shop.id === x.shopId) &&
              x.memberId !== member.id &&
              x.phone === contact,
          )
        ) {
          reject("Số điện thoại đã được khách khác sử dụng.");
        }
        Object.assign(member, { name: memberName, phone: contact });
        for (const customer of s.customers.filter(
          (x) => x.memberId === member.id,
        )) {
          Object.assign(customer, { name: memberName, phone: contact });
        }
        return member;
      }
      case "member.redeem": {
        scope(c, c.home.id, "pay");
        const member = findRow(s.members, b.memberId, c.chain.id, "Thành viên");
        const points = number(b.points, "Điểm đổi", 50, 100, true);
        if (![50, 100].includes(points)) {
          reject("Đổi 50 hoặc 100 điểm.", 422);
        }
        if (!member.active || member.points < points) {
          reject("Thành viên không đủ điểm.");
        }
        member.points -= points;
        const row = {
          id: id(),
          chainId: c.chain.id,
          memberId: member.id,
          code: code("VC", s.vouchers),
          amount: points * 100,
          status: "available",
          createdAt: now(),
          expiresAt: new Date(Date.now() + 30 * 86400000).toISOString(),
        };
        s.vouchers.push(row);
        s.loyaltyEntries.push({
          id: id(),
          chainId: c.chain.id,
          shopId: c.home.id,
          memberId: member.id,
          voucherId: row.id,
          kind: "redeem",
          delta: -points,
          createdAt: now(),
        });
        syncMemberCustomers(s, member);
        return row;
      }
      case "shift.in": {
        if (!c.workShopIds.includes(b.shopId)) {
          reject("Bạn chưa được cấp làm việc tại chi nhánh này.", 403);
        }
        if (s.shifts.some((r) => r.userId === c.user.id && !r.outAt)) {
          reject("Bạn đang có một ca chưa chấm ra.");
        }
        const row = {
          id: id(),
          chainId: c.chain.id,
          shopId: b.shopId,
          userId: c.user.id,
          number: code("CA", s.shifts),
          inAt: now(),
          outAt: null,
          breakMinutes: 0,
          hourlyRate: c.user.hourlyRate ?? 30000,
          status: "working",
          approvedBy: null,
        };
        s.shifts.push(row);
        return row;
      }
      case "shift.out": {
        const row = findRow(s.shifts, b.id, c.chain.id, "Ca làm");
        if (row.userId !== c.user.id) {
          reject("Chỉ chấm ra ca của chính mình.", 403);
        }
        if (row.outAt) {
          reject("Ca đã chấm ra.");
        }
        const totalMinutes = Math.floor(
          (Date.now() - Date.parse(row.inAt)) / 60000,
        );
        row.breakMinutes = number(
          b.breakMinutes ?? 0,
          "Phút nghỉ",
          0,
          totalMinutes,
          true,
        );
        row.outAt = now();
        row.status = "submitted";
        return shiftValue(row);
      }
      case "shift.approve": {
        const row = findRow(s.shifts, b.id, c.chain.id, "Ca làm");
        if (!c.manage) {
          reject("Cần quyền quản lý để duyệt ca.", 403);
        }
        scope(c, row.shopId, "users");
        if (row.userId === c.user.id) {
          reject("Người chấm công không tự duyệt ca của mình.", 403);
        }
        if (row.status !== "submitted") {
          reject("Ca chưa chấm ra hoặc đã được duyệt.");
        }
        row.status = "approved";
        row.approvedBy = c.user.id;
        row.approvedAt = now();
        return shiftValue(row);
      }
      case "staff.assign": {
        if (!c.manage) {
          reject("Cần quyền quản lý.", 403);
        }
        const employee = s.users.find((u) => u.id === b.userId);
        if (!employee) {
          reject("Nhân viên không tồn tại.", 404);
        }
        scope(c, employee.shopId, "users");
        if (
          !Array.isArray(b.shopIds) ||
          !b.shopIds.length ||
          new Set(b.shopIds).size !== b.shopIds.length
        ) {
          reject("Chọn chi nhánh làm việc hợp lệ.", 422);
        }
        for (const sid of b.shopIds) {
          scope(c, sid, "users");
        }
        employee.workShopIds = [...b.shopIds];
        return { ...publicUser(employee), workShopIds: employee.workShopIds };
      }
      case "staff.rate": {
        if (!c.manage) {
          reject("Cần quyền quản lý.", 403);
        }
        const user = s.users.find((u) => u.id === b.userId);
        if (!user) {
          reject("Nhân viên không tồn tại.", 404);
        }
        scope(c, user.shopId, "users");
        user.hourlyRate = number(
          b.hourlyRate,
          "Lương giờ",
          1000,
          1000000,
          true,
        );
        return { ...publicUser(user), hourlyRate: user.hourlyRate };
      }
      case "delivery.import": {
        scope(c, c.home.id, "order");
        if (
          !["grabfood_demo", "shopeefood_demo", "phone_demo"].includes(
            b.provider,
          )
        ) {
          reject("Nguồn đơn mô phỏng không hợp lệ.", 422);
        }
        const externalId = text(b.externalId, "Mã đơn nguồn", 60);
        const old = s.deliveries.find(
          (d) =>
            d.shopId === c.home.id &&
            d.provider === b.provider &&
            d.externalId === externalId,
        );
        const fingerprint = createHash("sha256")
          .update(JSON.stringify(b))
          .digest("hex");
        if (old) {
          if (old.fingerprint !== fingerprint) {
            reject("Mã đơn nguồn trùng nhưng nội dung khác.");
          }
          return old;
        }
        const row = {
          id: id(),
          chainId: c.chain.id,
          shopId: c.home.id,
          number: code("GH", s.deliveries),
          provider: b.provider,
          externalId,
          fingerprint,
          customerName: text(b.customerName, "Tên người nhận"),
          phone: phone(b.phone),
          address: text(b.address, "Địa chỉ", 300),
          destinationLat:
            b.destinationLat == null || b.destinationLat === ""
              ? null
              : number(b.destinationLat, "Vĩ độ người nhận", -90, 90),
          destinationLng:
            b.destinationLng == null || b.destinationLng === ""
              ? null
              : number(b.destinationLng, "Kinh độ người nhận", -180, 180),
          status: "accepted",
          version: 1,
          createdAt: now(),
        };
        const table = {
          id: id(),
          shopId: c.home.id,
          name: `Giao hàng ${row.number}`,
          area: "Giao hàng",
          capacity: 1,
          active: true,
          status: "available",
        };
        s.tables.push(table);
        const order = await execute(
          { transact: (action) => action(s) },
          c.user,
          "order.create",
          { tableId: table.id, items: b.items },
          `ops-${createHash("sha256").update(key).digest("hex")}`,
        );
        row.orderId = order.id;
        s.deliveries.push(row);
        return row;
      }
      case "delivery.dispatch": {
        const row = findRow(s.deliveries, b.id, c.chain.id, "Đơn giao hàng");

        scope(c, row.shopId, "order");
        checkVersion(row, b.version);

        if (row.status !== "accepted") {
          reject("Đơn đã gọi tài xế.");
        }

        if (!["ahamove_demo", "lalamove_demo"].includes(b.carrier)) {
          reject("Chọn hãng vận chuyển demo.", 422);
        }

        const order = s.orders.find((item) => item.id === row.orderId);

        if (
          !order ||
          order.status !== "active" ||
          order.items.some(
            (item) => !["ready", "served", "cancelled"].includes(item.status),
          )
        ) {
          reject("Bếp cần chuẩn bị xong món trước khi gọi giao.");
        }

        const distanceKm = number(b.distanceKm, "Quãng đường demo", 0.1, 50);

        Object.assign(row, {
          carrier: b.carrier,
          distanceKm,
          fee: Math.round(15000 + Math.max(0, distanceKm - 2) * 5000),
          status: "driver_assigned",
          driverName: "Tài xế thử nghiệm",
          dispatchedAt: now(),
        });

        row.version++;
        return row;
      }

      case "delivery.dispatch_ahamove": {
        if (!c.manage) {
          reject("Chỉ quản lý được gọi tài xế AhaMove.", 403);
        }

        const row = findRow(s.deliveries, b.id, c.chain.id, "Đơn giao hàng");

        scope(c, row.shopId, "order");
        checkVersion(row, b.version);

        if (row.status !== "accepted") {
          reject("Đơn đã gọi tài xế.");
        }

        if (!/^ahamove_(staging|live)$/.test(b.provider ?? "")) {
          reject("Thông tin AhaMove không hợp lệ.", 422);
        }

        if (
          typeof b.externalId !== "string" ||
          b.externalId.length < 2 ||
          b.externalId.length > 100
        ) {
          reject("AhaMove không trả về mã đơn hợp lệ.", 422);
        }

        Object.assign(row, {
          carrier: b.provider,
          carrierOrderId: b.externalId,
          trackingUrl: b.trackingUrl ?? null,
          fee: b.fee ?? null,
          driverStatus: String(b.status ?? "ASSIGNING").slice(0, 40),
          status: "driver_assigned",
          dispatchedAt: now(),
        });

        row.version++;
        return row;
      }
      case "delivery.advance": {
        const row = findRow(s.deliveries, b.id, c.chain.id, "Đơn giao hàng");
        scope(c, row.shopId, "order");
        checkVersion(row, b.version);
        const next = { driver_assigned: "picked_up", picked_up: "delivered" }[
          row.status
        ];
        if (!next) {
          reject("Đơn không thể chuyển trạng thái tiếp.");
        }
        const order = s.orders.find((o) => o.id === row.orderId);
        if (next === "delivered") {
          for (const item of order.items.filter((i) => i.status === "ready")) {
            const current = s.orders.find((o) => o.id === row.orderId);
            await execute(
              { transact: (action) => action(s) },
              c.user,
              "item.status",
              {
                orderId: current.id,
                version: current.version,
                itemId: item.id,
                status: "served",
              },
              `ops-${id()}`,
            );
          }
        }
        row.status = next;
        row.version++;
        row.updatedAt = now();
        return row;
      }
      case "job.enqueue": {
        if (!c.manage) {
          reject("Cần quyền quản lý để chạy dịch vụ thử.", 403);
        }
        const providers = {
          cloud_print: ["cloud_printer_demo"],
          einvoice: ["viettel_demo", "vnpt_demo", "minvoice_demo"],
          customer_message: ["zns_demo", "zalo_mini_demo"],
          warehouse_export: ["bigquery_demo", "redshift_demo"],
        };
        if (!providers[b.kind]?.includes(b.provider)) {
          reject("Loại dịch vụ không hợp lệ.", 422);
        }
        const invoice = s.invoices.find(
          (i) => i.id === b.invoiceId && c.shopIds.includes(i.shopId),
        );
        if (!invoice) {
          reject("Hóa đơn không tồn tại trong phạm vi của bạn.", 404);
        }
        const old = s.serviceJobs.find(
          (j) =>
            j.kind === b.kind &&
            j.provider === b.provider &&
            j.invoiceId === invoice.id,
        );
        if (old) {
          return old;
        }
        const row = {
          id: id(),
          chainId: c.chain.id,
          shopId: invoice.shopId,
          number: code("YC", s.serviceJobs),
          kind: b.kind,
          provider: b.provider,
          invoiceId: invoice.id,
          invoiceNumber: invoice.number,
          amount: invoice.total,
          status: "queued",
          version: 1,
          attempts: 0,
          createdAt: now(),
          mode: "demo",
        };
        s.serviceJobs.push(row);
        return row;
      }
      case "job.process": {
        if (!c.manage) {
          reject("Cần quyền quản lý.", 403);
        }
        const row = findRow(s.serviceJobs, b.id, c.chain.id, "Yêu cầu dịch vụ");
        scope(c, row.shopId, "users");
        checkVersion(row, b.version);
        if (!["queued", "failed"].includes(row.status)) {
          reject("Yêu cầu đã hoàn thành.");
        }
        if (!["success", "failure"].includes(b.scenario)) {
          reject("Tình huống thử không hợp lệ.", 422);
        }
        row.attempts++;
        row.version++;
        row.updatedAt = now();
        row.status = b.scenario === "success" ? "completed" : "failed";
        row.message =
          row.status === "failed"
            ? "Giả lập nhà cung cấp không phản hồi. Có thể thử lại."
            : row.kind === "einvoice"
              ? "Chứng từ mô phỏng; không phải hóa đơn điện tử hợp pháp."
              : row.kind === "cloud_print"
                ? "Máy in giả lập đã nhận lệnh; chưa gửi ra thiết bị thật."
                : row.kind === "customer_message"
                  ? "Đã ghi tin giả lập; chưa gửi Zalo cho khách."
                  : "Đã mô phỏng chuyển bản ghi; chưa ghi BigQuery/Redshift.";
        row.externalReference =
          row.status === "completed" ? `DEMO-${row.number}` : null;
        return row;
      }
      case "edge.order": {
        scope(c, c.home.id, "order");
        if (!Array.isArray(b.items) || !b.items.length) {
          reject("Bản nháp không có món.", 422);
        }
        for (const item of b.items) {
          const p = s.products.find(
            (p) => p.id === item.productId && p.shopId === c.home.id,
          );
          if (!p || p.price !== item.expectedPrice) {
            reject("Giá/danh mục đã đổi. Xem lại bản nháp trước khi gửi.");
          }
        }
        return execute(
          { transact: (action) => action(s) },
          c.user,
          "order.create",
          { tableId: b.tableId, items: b.items },
          `ops-${createHash("sha256").update(key).digest("hex")}`,
        );
      }
      default:
        reject("Không có API nghiệp vụ này.", 404);
    }
  }

  async payroll(user, month) {
    this.enabled();
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) {
      reject("Tháng theo dạng YYYY-MM.", 422);
    }
    const s = await this.store.read(),
      c = operationContext(s, user);
    if (!c.manage) {
      reject("Cần quyền quản lý để xem lương.", 403);
    }
    const shifts = s.shifts
      .filter(
        (r) =>
          r.chainId === c.chain.id &&
          c.shopIds.includes(r.shopId) &&
          r.status === "approved" &&
          monthOf(r.inAt) === month,
      )
      .map(shiftValue);
    const employees = [...new Set(shifts.map((r) => r.userId))].map((uid) => ({
      userId: uid,
      name: s.users.find((u) => u.id === uid)?.name ?? "Nhân viên",
      minutes: shifts
        .filter((r) => r.userId === uid)
        .reduce((sum, r) => sum + r.minutes, 0),
      amount: shifts
        .filter((r) => r.userId === uid)
        .reduce((sum, r) => sum + r.wage, 0),
    }));
    return {
      month,
      employees,
      total: employees.reduce((sum, r) => sum + r.amount, 0),
      note: "Lương giờ × thời gian ca đã duyệt, trừ giờ nghỉ. Chưa tính thuế, bảo hiểm hoặc phụ cấp.",
    };
  }

  async analytics(user, from, to) {
    this.enabled();
    const s = await this.store.read(),
      c = operationContext(s, user);
    if (!c.can("report")) {
      reject("Không có quyền báo cáo.", 403);
    }
    const branches = c.allShops
      .filter((shop) => c.shopIds.includes(shop.id))
      .map((shop) => {
        const data = report(shopState(s, shop.id), from, to);
        return { shopId: shop.id, name: shop.name, ...data };
      });
    return {
      from,
      to,
      currency: "VND",
      timezone: "Asia/Ho_Chi_Minh",
      branches,
      revenue: branches.reduce((sum, b) => sum + b.revenue, 0),
      count: branches.reduce((sum, b) => sum + b.count, 0),
      connector: "JSON export; chưa đẩy trực tiếp sang Power BI/Looker Studio.",
    };
  }
  async lookup(user, value) {
    this.enabled();
    const contact = phone(value),
      s = await this.store.read(),
      c = operationContext(s, user);
    if (!c.can("order")) {
      reject("Không có quyền tra cứu khách.", 403);
    }
    const member = s.members.find(
      (m) => m.chainId === c.chain.id && m.phone === contact,
    );
    const customers = s.customers.filter(
      (x) => c.shopIds.includes(x.shopId) && x.phone === contact,
    );
    const ids = new Set(customers.map((x) => x.id));
    return {
      member: member ?? null,
      customers,
      invoices: s.invoices
        .filter((i) => c.shopIds.includes(i.shopId) && ids.has(i.customerId))
        .slice(-10)
        .reverse(),
      mode: "demo",
      note: "Tra cứu theo số nhập thử; chưa kết nối tổng đài Stringee/OMICall.",
    };
  }
}
