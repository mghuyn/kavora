// Dữ liệu chuỗi chỉ thêm khi bật tài khoản mẫu, không ghép các quán thật lại với nhau.
export const chainCollections = [
  "chains",
  "chainGrants",
  "transfers",
  "recipeVersions",
  "members",
  "loyaltyEntries",
  "vouchers",
  "shifts",
  "deliveries",
  "serviceJobs",
  "operationRequests",
  "operationAudit",
];

export function seedDemoChain(state) {
  if (!state.shops.some((s) => s.code === "KAVORA-DEMO")) {
    return state;
  }
  for (const key of chainCollections) {
    state[key] ??= [];
  }
  const source = state.shops.find((s) => s.code === "KAVORA-DEMO");
  const branchId = "kavora-garden",
    chainId = "kavora-chain";
  if (state.chains.some((c) => c.id === chainId)) {
    return state;
  }
  source.chainId = chainId;
  source.region = "Trung tâm";
  state.chains.push({
    id: chainId,
    name: "KAVORA Coffee & Kitchen",
    ownerId: source.ownerId,
  });
  state.chainGrants.push({
    id: "grant-owner",
    chainId,
    userId: source.ownerId,
    role: "owner",
    shopIds: [source.id],
    active: true,
  });
  state.shops.push({
    ...structuredClone(source),
    id: branchId,
    code: "KAVORA-GARDEN",
    name: "KAVORA Garden",
    region: "Sân vườn",
    ownerId: "garden-manager",
  });

  // SKU dùng để đối chiếu hàng hóa giữa hai chi nhánh; ID nội bộ vẫn khác nhau.
  for (const [collection, prefix] of [
    ["products", "SP"],
    ["ingredients", "NL"],
  ]) {
    state[collection]
      .filter((r) => r.shopId === source.id)
      .forEach((row, i) => {
        row.sku = `${prefix}${String(i + 1).padStart(3, "0")}`;
        row.catalogKey = `${chainId}-${row.sku}`;
      });
  }
  const copyId = (id) => `garden-${id}`;
  for (const collection of [
    "categories",
    "products",
    "ingredients",
    "recipes",
    "tables",
  ]) {
    const rows = state[collection].filter((r) => r.shopId === source.id);
    state[collection].push(
      ...rows.map((row) => ({
        ...structuredClone(row),
        id: copyId(row.id),
        shopId: branchId,
        ...(row.categoryId ? { categoryId: copyId(row.categoryId) } : {}),
        ...(row.productId ? { productId: copyId(row.productId) } : {}),
        ...(row.ingredientId ? { ingredientId: copyId(row.ingredientId) } : {}),
        ...(collection === "tables" ? { status: "available" } : {}),
        ...(collection === "ingredients"
          ? { stock: Math.round(row.stock * 0.4 * 1000) / 1000 }
          : {}),
      })),
    );
  }
  const staff = state.users.filter((u) => u.shopId === source.id);
  state.users.push(
    ...staff.map((u) => ({
      ...structuredClone(u),
      id: `garden-${u.role}`,
      shopId: branchId,
      name: `${u.name} · Garden`,
    })),
  );
  for (const user of state.users.filter((u) => u.shopId)) {
    user.hourlyRate = 30000;
  }
  state.chainGrants.push({
    id: "grant-regional",
    chainId,
    userId: "garden-manager",
    role: "regional",
    shopIds: [branchId],
    active: true,
  });

  for (const [i, customer] of state.customers
    .filter((c) => c.shopId === source.id)
    .entries()) {
    const member = {
      id: `member-${i + 1}`,
      chainId,
      code: `TV${String(i + 1).padStart(4, "0")}`,
      name: customer.name,
      phone: customer.phone,
      points: customer.points,
      totalSpent: customer.totalSpent,
      active: true,
    };
    state.members.push(member);
    customer.memberId = member.id;
    state.customers.push({
      ...structuredClone(customer),
      id: copyId(customer.id),
      shopId: branchId,
    });
  }
  const yesterday = new Date(Date.now() - 86400000).toISOString().slice(0, 10);
  const cashier = staff.find((u) => u.role === "cashier");
  if (cashier) {
    state.shifts.push({
      id: "demo-shift",
      chainId,
      shopId: source.id,
      userId: cashier.id,
      number: "CA000001",
      inAt: `${yesterday}T01:00:00.000Z`,
      outAt: `${yesterday}T09:00:00.000Z`,
      breakMinutes: 30,
      hourlyRate: 30000,
      status: "submitted",
      approvedBy: null,
    });
  }
  return state;
}
