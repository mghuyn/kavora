import { chainCollections } from "./chain-data.js";
import { hashPassword } from "./security.js";
import { shopCollections } from "./tenancy.js";
export const emptyState = () => ({
  ...Object.fromEntries(chainCollections.map((key) => [key, []])),
  revision: 0,
  shops: [],
  users: [],
  categories: [],
  products: [],
  customers: [],
  tables: [],
  orders: [],
  invoices: [],
  ingredients: [],
  recipes: [],
  movements: [],
  stockDocs: [],
  cashEntries: [],
  audit: [],
  idempotency: [],
  outbox: [],
  paymentIntents: [],
  paymentEvents: [],
  paymentSettings: [],
  notifications: [],
  chatMessages: [],
  pushDevices: [],
});

export function assignShopData(state, shopId) {
  for (const key of shopCollections) {
    state[key] = state[key].map((row) => ({ ...row, shopId }));
  }
  return state;
}
export function sampleState(
  password = "BeanFlow@123",
  { withAccounts = true } = {},
) {
  const s = emptyState();
  if (withAccounts) {
    s.users = [
      "admin",
      "manager",
      "cashier",
      "waiter",
      "kitchen",
      "stock",
      "accountant",
    ].map((role, i) => ({
      id: `u${i + 1}`,
      shopId: role === "admin" ? null : "gian-hang",
      username: role,
      name: [
        "Quản trị viên",
        "Nguyễn Mộng Huyền",
        "Thu ngân",
        "Nhân viên phục vụ",
        "Bếp và pha chế",
        "Nhân viên kho",
        "Kế toán",
      ][i],
      role,
      passwordHash: hashPassword(password),
      active: true,
      tokenVersion: 0,
    }));
    s.shops = [
      {
        id: "gian-hang",
        code: "BEANFLOW",
        name: "KAVORA Coffee & Kitchen",
        type: "cafe",
        passwordHash: hashPassword(password),
        ownerId: "u2",
        active: true,
        tokenVersion: 0,
        createdAt: new Date().toISOString(),
      },
    ];
  }
  s.categories = [
    { id: "c1", name: "Cà phê" },
    { id: "c2", name: "Trà và nước" },
    { id: "c3", name: "Món ăn" },
  ];
  s.products = [
    ["p1", "Cà phê sữa đá", 32000, "c1", "coffee"],
    ["p2", "Bạc xỉu", 35000, "c1", "coffee"],
    ["p3", "Latte", 45000, "c1", "coffee"],
    ["p4", "Trà đào cam sả", 42000, "c2", "tea"],
    ["p5", "Trà vải", 39000, "c2", "tea"],
    ["p6", "Matcha latte", 49000, "c2", "tea"],
    ["p7", "Croissant", 35000, "c3", "food"],
    ["p8", "Mì Ý sốt bò", 79000, "c3", "food"],
  ].map(([id, name, price, categoryId, icon]) => ({
    id,
    name,
    price,
    categoryId,
    icon,
    available: true,
    active: true,
    imageUrl: "",
    description: "Món mẫu, có thể sửa nội dung trong phần Thực đơn.",
  }));
  s.tables = Array.from({ length: 12 }, (_, i) => ({
    id: `t${i + 1}`,
    name: `Bàn ${String(i + 1).padStart(2, "0")}`,
    area: i < 8 ? "Tầng trệt" : "Tầng 1",
    capacity: i % 3 === 0 ? 6 : 4,
    status: "available",
    active: true,
  }));
  s.ingredients = [
    {
      id: "g1",
      name: "Cà phê rang",
      unit: "g",
      stock: 5000,
      threshold: 500,
      price: 350,
      description: "Hạt cà phê rang xay",
      imageUrl: "",
    },
    {
      id: "g2",
      name: "Sữa đặc",
      unit: "ml",
      stock: 3000,
      threshold: 500,
      price: 50,
      description: "Sữa đặc dùng pha chế",
      imageUrl: "",
    },
    {
      id: "g3",
      name: "Trà nền",
      unit: "g",
      stock: 3000,
      threshold: 300,
      price: 200,
      description: "Trà pha đồ uống",
      imageUrl: "",
    },
    {
      id: "g4",
      name: "Sữa tươi",
      unit: "ml",
      stock: 6000,
      threshold: 600,
      price: 35,
      description: "Sữa tươi tiệt trùng",
      imageUrl: "",
    },
    {
      id: "g5",
      name: "Bánh / thực phẩm",
      unit: "g",
      stock: 4000,
      threshold: 400,
      price: 80,
      description: "Nguyên liệu món ăn",
      imageUrl: "",
    },
  ];
  s.recipes = [
    { id: "r1", productId: "p1", ingredientId: "g1", quantity: 20 },
    { id: "r2", productId: "p1", ingredientId: "g2", quantity: 30 },
    { id: "r3", productId: "p2", ingredientId: "g1", quantity: 15 },
    { id: "r4", productId: "p2", ingredientId: "g2", quantity: 40 },
    { id: "r5", productId: "p3", ingredientId: "g1", quantity: 20 },
    { id: "r6", productId: "p3", ingredientId: "g4", quantity: 120 },
    { id: "r7", productId: "p4", ingredientId: "g3", quantity: 20 },
    { id: "r8", productId: "p5", ingredientId: "g3", quantity: 20 },
    { id: "r9", productId: "p6", ingredientId: "g4", quantity: 150 },
    { id: "r10", productId: "p7", ingredientId: "g5", quantity: 100 },
    { id: "r11", productId: "p8", ingredientId: "g5", quantity: 200 },
  ];
  if (withAccounts) assignShopData(s, "gian-hang");
  return s;
}

// Dữ liệu bán thử, không chiếm tài khoản chủ và không tạo gian hàng thay người dùng.
export const sampleCatalogState = () =>
  sampleState(undefined, { withAccounts: false });
