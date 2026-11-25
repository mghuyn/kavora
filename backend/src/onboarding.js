import { randomUUID } from "node:crypto";
import { AppError, checkPassword, hashPassword } from "./security.js";
import { text } from "./domain.js";
import { shopCollections } from "./tenancy.js";

export function normalizeShopCode(value) {
  const code = text(value, "Mã gian hàng", 30).toUpperCase();
  if (!/^[A-Z0-9][A-Z0-9-]{2,29}$/.test(code)) {
    throw new AppError(
      422,
      "Mã gian hàng gồm 3–30 chữ in hoa, số hoặc dấu gạch ngang.",
    );
  }
  return code;
}

function normalizeUsername(value) {
  const result = text(value, "Tên đăng nhập", 50).toLowerCase();
  if (!/^[a-z0-9_.-]+$/.test(result)) {
    throw new AppError(
      422,
      "Tên đăng nhập chỉ gồm chữ không dấu, số, dấu chấm và gạch.",
    );
  }
  return result;
}

function strongPassword(value, label) {
  const result = text(value, label, 128);
  if (result.length < 10) {
    throw new AppError(422, `${label} cần ít nhất 10 ký tự.`);
  }
  return result;
}

function validShopType(value) {
  if (!["cafe", "restaurant", "other"].includes(value)) {
    throw new AppError(422, "Loại gian hàng không hợp lệ.");
  }
  return value;
}

export const publicShop = (shop) => ({
  id: shop.id,
  code: shop.code,
  name: shop.name,
  type: shop.type,
  active: shop.active,
  ownerId: shop.ownerId,
  createdAt: shop.createdAt,
});

function touch(state, shopId) {
  state.revision++;
  state.outbox.push({
    id: randomUUID(),
    shopId,
    revision: state.revision,
    createdAt: new Date().toISOString(),
    published: false,
  });
}

function freshUser(state, user) {
  const current = state.users.find((item) => item.id === user.id);
  if (!current?.active || current.tokenVersion !== user.tokenVersion) {
    throw new AppError(401, "Phiên đăng nhập đã bị thu hồi.");
  }
  return current;
}

// Tạo gian hàng và tài khoản chủ trong cùng một transaction.
export async function registerShop(store, data) {
  const code = normalizeShopCode(data?.shopCode);
  const name = text(data?.shopName, "Tên gian hàng");
  const type = validShopType(data?.shopType);
  const shopPassword = strongPassword(data?.shopPassword, "Mật khẩu gian hàng");
  const ownerName = text(data?.ownerName, "Họ tên chủ gian hàng");
  const ownerUsername = normalizeUsername(data?.username);
  const ownerPassword = strongPassword(data?.password, "Mật khẩu tài khoản");

  return store.transact((state) => {
    if (state.shops.some((shop) => shop.code === code)) {
      throw new AppError(409, "Mã gian hàng đã được sử dụng.");
    }

    const shopId = randomUUID();
    const ownerId = randomUUID();
    const createdAt = new Date().toISOString();
    const owner = {
      id: ownerId,
      shopId,
      username: ownerUsername,
      name: ownerName,
      role: "manager",
      passwordHash: hashPassword(ownerPassword),
      active: true,
      tokenVersion: 0,
    };
    const shop = {
      id: shopId,
      code,
      name,
      type,
      passwordHash: hashPassword(shopPassword),
      ownerId,
      active: true,
      tokenVersion: 0,
      createdAt,
    };

    state.users.push(owner);
    state.shops.push(shop);
    // Dữ liệu mẫu demo chưa có chủ được nhận vào gian hàng đầu tiên.
    for (const key of shopCollections) {
      for (const row of state[key]) {
        if (!row.shopId) row.shopId = shopId;
      }
    }
    touch(state, shopId);
    return { shop: publicShop(shop), owner };
  });
}

export async function loginShop(store, data) {
  const code = normalizeShopCode(data?.shopCode);
  const suppliedPassword = text(data?.password, "Mật khẩu gian hàng", 128);
  const state = await store.read();
  const shop = state.shops.find((item) => item.code === code);

  if (!shop || !checkPassword(suppliedPassword, shop.passwordHash)) {
    throw new AppError(401, "Sai mã gian hàng hoặc mật khẩu gian hàng.");
  }
  if (!shop.active) {
    throw new AppError(
      403,
      "Gian hàng đang bị tạm khóa. Liên hệ quản trị viên.",
    );
  }
  return shop;
}

export async function updateShop(store, user, data) {
  const currentPassword = text(
    data?.currentPassword,
    "Mật khẩu gian hàng",
    128,
  );
  const name = text(data?.name, "Tên gian hàng");
  const type = validShopType(data?.type);
  const nextPassword = data?.newPassword;
  if (
    nextPassword !== undefined &&
    (typeof nextPassword !== "string" ||
      nextPassword.length < 10 ||
      nextPassword.length > 128)
  ) {
    throw new AppError(422, "Mật khẩu mới cần từ 10 đến 128 ký tự.");
  }

  return store.transact((state) => {
    const current = freshUser(state, user);
    const shop = state.shops.find((item) => item.id === current.shopId);
    if (!shop) throw new AppError(404, "Gian hàng không tồn tại.");
    if (shop.ownerId !== current.id) {
      throw new AppError(403, "Chỉ chủ gian hàng được đổi thông tin này.");
    }
    if (!checkPassword(currentPassword, shop.passwordHash)) {
      throw new AppError(403, "Sai mật khẩu gian hàng.");
    }

    shop.name = name;
    shop.type = type;
    if (nextPassword) {
      shop.passwordHash = hashPassword(nextPassword);
      shop.tokenVersion = (shop.tokenVersion ?? 0) + 1;
    }
    touch(state, shop.id);
    return publicShop(shop);
  });
}

// Hai hàm cũ chỉ giữ để dữ liệu/test phiên bản trước nâng cấp được an toàn.
// Ứng dụng mới dùng registerShop và luôn tạo chủ + gian hàng cùng lúc.
export const canRegister = (state) =>
  !state.users.some((user) => user.role === "manager" && !user.shopId);

export async function registerOwner(store, data) {
  const ownerName = text(data?.name, "Họ tên chủ gian hàng");
  const ownerUsername = normalizeUsername(data?.username);
  const ownerPassword = strongPassword(data?.password, "Mật khẩu tài khoản");
  return store.transact((state) => {
    if (!canRegister(state)) {
      throw new AppError(409, "Tài khoản chủ đang chờ tạo gian hàng.");
    }
    const owner = {
      id: randomUUID(),
      shopId: null,
      username: ownerUsername,
      name: ownerName,
      role: "manager",
      passwordHash: hashPassword(ownerPassword),
      active: true,
      tokenVersion: 0,
    };
    state.users.push(owner);
    state.revision++;
    return owner;
  });
}

export async function createShop(store, user, data) {
  const name = text(data?.name, "Tên gian hàng");
  const type = validShopType(data?.type);
  const shopPassword = strongPassword(data?.password, "Mật khẩu gian hàng");
  return store.transact((state) => {
    if (state.shops.length) throw new AppError(409, "Gian hàng đã được tạo.");
    const current = freshUser(state, user);
    if (current.role !== "manager" || current.shopId) {
      throw new AppError(403, "Tài khoản chủ không hợp lệ.");
    }
    const shop = {
      id: "gian-hang",
      code: "BEANFLOW",
      name,
      type,
      passwordHash: hashPassword(shopPassword),
      ownerId: current.id,
      active: true,
      tokenVersion: 0,
      createdAt: new Date().toISOString(),
    };
    current.shopId = shop.id;
    state.shops.push(shop);
    for (const key of shopCollections) {
      for (const row of state[key]) {
        if (!row.shopId) row.shopId = shop.id;
      }
    }
    touch(state, shop.id);
    return publicShop(shop);
  });
}
