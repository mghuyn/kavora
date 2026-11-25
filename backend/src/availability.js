// Số suất có thể nhận thêm từ tồn kho sau khi trừ các món đang chờ pha chế.
// Món đã bắt đầu pha chế đã trừ kho thật nên không được giữ chỗ lần nữa.

function reservedIngredients(state) {
  const reserved = new Map();

  for (const order of state.orders ?? []) {
    if (order.status !== "active") continue;

    for (const item of order.items ?? []) {
      if (item.status !== "pending") continue;

      const recipe = (state.recipes ?? []).filter(
        (line) => line.productId === item.productId,
      );
      for (const line of recipe) {
        const current = reserved.get(line.ingredientId) ?? 0;
        reserved.set(
          line.ingredientId,
          current + line.quantity * item.quantity,
        );
      }
    }
  }

  return reserved;
}

// Chặn đặt món thiếu định lượng hoặc dùng quá phần kho chưa giữ chỗ.
export function checkReservation(state) {
  const problems = reservationProblems(state);
  if (problems.length) return problems[0];
  return null;
}

export function availablePortions(state, productId) {
  const product = (state.products ?? []).find((p) => p.id === productId);
  if (!product || !product.active || !product.available) return 0;

  const recipe = (state.recipes ?? []).filter(
    (line) => line.productId === productId,
  );
  if (recipe.length === 0) return 0;

  const reserved = reservedIngredients(state);
  let portions = Number.MAX_SAFE_INTEGER;

  for (const line of recipe) {
    const ingredient = (state.ingredients ?? []).find(
      (g) => g.id === line.ingredientId,
    );
    if (!ingredient || !Number.isFinite(line.quantity) || line.quantity <= 0) {
      return 0;
    }

    const remaining = ingredient.stock - (reserved.get(ingredient.id) ?? 0);
    portions = Math.min(portions, Math.floor(remaining / line.quantity));
  }

  return Math.max(0, portions);
}

export function reservationProblems(state) {
  const problems = [];
  const reserved = reservedIngredients(state);

  for (const order of state.orders ?? []) {
    if (order.status !== "active") continue;
    for (const item of order.items ?? []) {
      if (item.status !== "pending") continue;
      if (!(state.recipes ?? []).some((r) => r.productId === item.productId)) {
        problems.push(`Món ${item.name} chưa có công thức.`);
      }
    }
  }

  for (const ingredient of state.ingredients ?? []) {
    const needed = reserved.get(ingredient.id) ?? 0;
    if (needed > ingredient.stock + 0.000001) {
      problems.push(`Không đủ ${ingredient.name} cho các món đang chờ.`);
    }
  }

  return problems;
}
