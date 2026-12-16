// Index detail rows once instead of scanning the full detail table for each parent.
export function attachDetails(parents, details, foreignKey, transform) {
  const grouped = new Map();
  for (const row of details) {
    const key = row[foreignKey];
    let group = grouped.get(key);
    if (!group) grouped.set(key, group = []);
    group.push(row);
  }
  return parents.map(parent => ({
    ...parent,
    items: (grouped.get(parent.id) ?? []).map(row => transform(row, parent)),
  }));
}
