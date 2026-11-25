import { seedDemoChain } from "./chain-data.js";
import { assignShopData, emptyState } from "./data.js";
import { demoCategories, demoIngredients, demoMenu } from "./demo-catalog.js";
import { hashPassword } from "./security.js";

// Dữ liệu chỉ dành cho STORAGE=demo. Gian hàng và tài khoản chủ vẫn do người dùng tạo.
export function demoShowcaseState(withAccounts = false) {
  const state = emptyState();
  const createdAt = new Date().toISOString();
  const userId = withAccounts ? "u2" : null;

  if (withAccounts) {
    const roles = ["admin", "manager", "cashier", "waiter", "kitchen", "stock"];
    state.users = roles.map((role, index) => ({
      id: `u${index + 1}`,
      shopId: role === "admin" ? null : "gian-hang",
      username: role,
      name: {
        admin: "Quản trị viên",
        manager: "Chủ gian hàng",
        cashier: "Thu ngân",
        waiter: "Phục vụ",
        kitchen: "Bếp / Pha chế",
        stock: "Nhân viên kho",
      }[role],
      role,
      passwordHash: hashPassword("Kavora@123"),
      active: true,
      tokenVersion: 0,
    }));
    state.shops = [
      {
        id: "gian-hang",
        code: "KAVORA-DEMO",
        name: "KAVORA Coffee & Kitchen",
        type: "cafe",
        passwordHash: hashPassword("Kavora@123"),
        ownerId: "u2",
        active: true,
        tokenVersion: 0,
        createdAt,
      },
    ];
  }

  state.categories = demoCategories;
  state.products = demoMenu.map(
    ([id, name, price, categoryId, icon, description]) => ({
      id,
      name,
      price,
      categoryId,
      icon,
      active: true,
      available: true,
      imageUrl: "",
      description,
    }),
  );

  state.tables = Array.from({ length: 20 }, (_, index) => ({
    id: `t${index + 1}`,
    name: `Bàn ${String(index + 1).padStart(2, "0")}`,
    area: index < 8 ? "Tầng trệt" : index < 14 ? "Sân vườn" : "Tầng lầu",
    capacity: index % 4 === 0 ? 6 : 4,
    status: "available",
    active: true,
  }));

  state.ingredients = demoIngredients;
  state.recipes = demoMenu.flatMap((product) =>
    product[6].map(([number, quantity], index) => ({
      id: `r${product[0].slice(1)}-${index + 1}`,
      productId: product[0],
      ingredientId: `g${number}`,
      quantity,
    })),
  );

  const customerRows = [
    ["cst001", "Nguyễn Minh Anh", "0901000001", 245, 2460000],
    ["cst002", "Trần Quốc Bảo", "0901000002", 182, 1820000],
    ["cst003", "Lê Ngọc Hà", "0901000003", 136, 1360000],
    ["cst004", "Phạm Gia Huy", "0901000004", 98, 980000],
    ["cst005", "Võ Khánh Linh", "0901000005", 82, 820000],
    ["cst006", "Đặng Tuấn Kiệt", "0901000006", 65, 650000],
    ["cst007", "Bùi Thảo Vy", "0901000007", 54, 540000],
    ["cst008", "Hoàng Đức Anh", "0901000008", 38, 380000],
    ["cst009", "Đỗ Phương Nhi", "0901000009", 29, 290000],
    ["cst010", "Ngô Thành Đạt", "0901000010", 18, 180000],
    ["cst011", "Dương Mỹ Duyên", "0901000011", 9, 90000],
    ["cst012", "Cao Nhật Nam", "0901000012", 3, 30000],
  ];
  state.customers = customerRows.map(
    ([id, name, phone, points, totalSpent]) => ({
      id,
      name,
      phone,
      points,
      totalSpent,
      active: true,
      createdAt,
    }),
  );

  function item(id, productId, quantity, status = "served") {
    const product = state.products.find((p) => p.id === productId);
    return {
      id,
      productId,
      name: product.name,
      price: product.price,
      quantity,
      note: "",
      status,
    };
  }

  // Hóa đơn rải trong tuần để biểu đồ và món bán chạy có dữ liệu.
  const sales = [
    [
      "Bàn 02",
      0,
      6000,
      "cash",
      "cst001",
      [
        ["p1", 2],
        ["p13", 1],
      ],
    ],
    [
      "Bàn 03",
      0,
      0,
      "bank_transfer",
      "cst002",
      [
        ["p2", 1],
        ["p7", 1],
      ],
    ],
    [
      "Mang đi",
      1,
      0,
      "cash",
      "cst003",
      [
        ["p3", 2],
        ["p25", 1],
      ],
    ],
    [
      "Bàn 05",
      1,
      5000,
      "bank_transfer",
      "cst004",
      [
        ["p13", 2],
        ["p15", 1],
      ],
    ],
    [
      "Bàn 07",
      2,
      0,
      "cash",
      "cst005",
      [
        ["p1", 1],
        ["p6", 1],
        ["p28", 1],
      ],
    ],
    [
      "Mang đi",
      2,
      0,
      "bank_transfer",
      "cst006",
      [
        ["p11", 1],
        ["p14", 1],
      ],
    ],
    [
      "Bàn 09",
      3,
      8000,
      "cash",
      "cst001",
      [
        ["p31", 1],
        ["p21", 1],
      ],
    ],
    [
      "Bàn 10",
      4,
      0,
      "bank_transfer",
      "cst007",
      [
        ["p1", 2],
        ["p16", 1],
      ],
    ],
    [
      "Mang đi",
      5,
      0,
      "cash",
      "cst008",
      [
        ["p25", 2],
        ["p5", 1],
      ],
    ],
    [
      "Bàn 12",
      6,
      10000,
      "bank_transfer",
      "cst009",
      [
        ["p34", 1],
        ["p23", 1],
      ],
    ],
    [
      "Bàn 14",
      8,
      0,
      "cash",
      "cst010",
      [
        ["p8", 1],
        ["p19", 1],
      ],
    ],
    [
      "Mang đi",
      12,
      0,
      "cash",
      "cst011",
      [
        ["p9", 1],
        ["p27", 1],
      ],
    ],
  ];
  state.invoices = sales.map(
    ([tableName, daysAgo, discount, method, customerId, lines], index) => {
      const items = lines.map(([productId, quantity], itemIndex) =>
        item(`demo-paid-${index + 1}-${itemIndex + 1}`, productId, quantity),
      );
      const subtotal = items.reduce(
        (sum, orderItem) => sum + orderItem.price * orderItem.quantity,
        0,
      );
      const total = subtotal - discount;
      const date = new Date(Date.now() - daysAgo * 86400000);

      return {
        id: `demo-invoice-${index + 1}`,
        number: `HD${String(index + 1).padStart(6, "0")}`,
        orderId: `demo-paid-order-${index + 1}`,
        tableName,
        userId,
        customerId,
        createdAt: date.toISOString(),
        subtotal,
        discount,
        total,
        method,
        received: total,
        change: 0,
        items,
      };
    },
  );

  // Mỗi trạng thái món được chuẩn bị sẵn để thử màn bếp và phục vụ.
  state.orders = [
    {
      id: "demo-active-order",
      tableId: "t1",
      tableName: "Bàn 01",
      userId,
      status: "active",
      version: 1,
      createdAt: new Date(Date.now() - 12 * 60000).toISOString(),
      items: [
        item("demo-active-item-1", "p3", 1, "pending"),
        item("demo-active-item-2", "p5", 1, "pending"),
      ],
    },
    {
      id: "demo-preparing-order",
      tableId: "t2",
      tableName: "Bàn 02",
      userId,
      status: "active",
      version: 1,
      createdAt: new Date(Date.now() - 8 * 60000).toISOString(),
      items: [
        item("demo-preparing-item-1", "p13", 1, "preparing"),
        item("demo-preparing-item-2", "p15", 1, "ready"),
      ],
    },
    {
      id: "demo-service-order",
      tableId: "t8",
      tableName: "Bàn 08",
      userId,
      status: "active",
      version: 1,
      createdAt: new Date(Date.now() - 5 * 60000).toISOString(),
      items: [
        item("demo-service-item-1", "p31", 1, "pending"),
        item("demo-service-item-2", "p34", 1, "served"),
      ],
    },
  ];
  for (const tableId of ["t1", "t2", "t8"]) {
    state.tables.find((table) => table.id === tableId).status = "occupied";
  }
  state.tables.find((table) => table.id === "t3").status = "dirty";
  state.tables.find((table) => table.id === "t11").status = "dirty";

  state.cashEntries = [
    ["expense", "Nguyên liệu", 1250000, "Nhập sữa và cà phê", 0],
    ["expense", "Điện nước", 480000, "Thanh toán điện nước", 1],
    ["expense", "Vận hành", 180000, "Vật tư vệ sinh", 3],
    ["expense", "Bảo trì", 250000, "Bảo dưỡng máy pha", 6],
  ].map(([kind, category, amount, note, daysAgo], index) => ({
    id: `demo-cash-${index + 1}`,
    kind,
    category,
    amount,
    method: "cash",
    note,
    userId,
    createdAt: new Date(Date.now() - daysAgo * 86400000).toISOString(),
  }));

  if (withAccounts) assignShopData(state, "gian-hang");
  return withAccounts ? seedDemoChain(state) : state;
}
