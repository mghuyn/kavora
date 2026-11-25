import { AppError } from "./security.js";

// Các mảng này luôn thuộc một gian hàng cụ thể.
export const shopCollections = [
  "categories",
  "products",
  "customers",
  "tables",
  "ingredients",
  "recipes",
  "orders",
  "invoices",
  "movements",
  "stockDocs",
  "cashEntries",
  "audit",
  "idempotency",
  "outbox",
  "paymentIntents",
  "paymentEvents",
  "paymentSettings",
  "notifications",
];

export function requireShop(user) {
  if (!user?.shopId) {
    throw new AppError(403, "Tài khoản không thuộc gian hàng nào.");
  }
  return user.shopId;
}

// Tạo một góc nhìn chỉ chứa dữ liệu của gian hàng đang đăng nhập.
export function shopState(state, shopId) {
  const scoped = {
    ...state,
    allPaymentIntents: state.paymentIntents,
    shops: state.shops.filter((shop) => shop.id === shopId),
    users: state.users.filter((user) => user.shopId === shopId),
  };

  for (const key of shopCollections) {
    scoped[key] = state[key].filter((row) => row.shopId === shopId);
  }
  return scoped;
}

// Ghép dữ liệu vừa thay đổi về state chung mà không đụng dữ liệu quán khác.
export function mergeShopState(state, scoped, shopId) {
  state.users = [
    ...state.users.filter((user) => user.shopId !== shopId),
    ...scoped.users.map((user) => ({ ...user, shopId })),
  ];

  for (const key of shopCollections) {
    const rows = scoped[key].map((row) => ({ ...row, shopId }));
    state[key] = [
      ...state[key].filter((row) => row.shopId !== shopId),
      ...rows,
    ];
  }
  state.revision = scoped.revision;
}

export function stateForUser(state, user) {
  return shopState(state, requireShop(user));
}
