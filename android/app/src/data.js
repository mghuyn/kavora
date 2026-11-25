import { hashPassword } from "./security.js";
export const emptyState = () => ({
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
});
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
        name: "BeanFlow Demo",
        type: "cafe",
        passwordHash: hashPassword(password),
        ownerId: "u2",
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
    { id: "g1", name: "Cà phê rang", unit: "g", stock: 5000, threshold: 500 },
    { id: "g2", name: "Sữa đặc", unit: "ml", stock: 3000, threshold: 500 },
  ];
  s.recipes = [
    { id: "r1", productId: "p1", ingredientId: "g1", quantity: 20 },
    { id: "r2", productId: "p1", ingredientId: "g2", quantity: 30 },
  ];
  return s;
}

// Dữ liệu bán thử, không chiếm tài khoản chủ và không tạo gian hàng thay người dùng.
export const sampleCatalogState = () =>
  sampleState(undefined, { withAccounts: false });
