// Mã lưu SQL tiếng Việt không dấu; API ổn định cho client Flutter.
const groups = {
  "shops.type": {
    cafe: "QUAN_CA_PHE",
    restaurant: "NHA_HANG",
    other: "KHAC",
  },
  "stockDocs.kind": {
    receipt: "NHAP_KHO",
    issue: "XUAT_KHO",
    count: "KIEM_KE",
  },
  "cashEntries.kind": { income: "THU", expense: "CHI" },
  "cashEntries.method": { cash: "TIEN_MAT", bank_transfer: "CHUYEN_KHOAN" },
  "users.role": {
    admin: "QUAN_TRI",
    manager: "QUAN_LY",
    cashier: "THU_NGAN",
    waiter: "PHUC_VU",
    kitchen: "BEP",
    stock: "THU_KHO",
    accountant: "KE_TOAN",
  },
  "tables.status": {
    available: "TRONG",
    occupied: "DANG_PHUC_VU",
    dirty: "CHO_DON",
  },
  "orders.status": {
    active: "DANG_MO",
    paid: "DA_THANH_TOAN",
    cancelled: "DA_HUY",
  },
  "orderItems.status": {
    pending: "CHO_CHE_BIEN",
    preparing: "DANG_CHE_BIEN",
    ready: "CHO_PHUC_VU",
    served: "DA_PHUC_VU",
    cancelled: "DA_HUY",
  },
  "invoiceItems.status": {
    pending: "CHO_CHE_BIEN",
    preparing: "DANG_CHE_BIEN",
    ready: "CHO_PHUC_VU",
    served: "DA_PHUC_VU",
    cancelled: "DA_HUY",
  },
  "invoices.method": { cash: "TIEN_MAT", bank_transfer: "CHUYEN_KHOAN" },
};
export function encodeSqlValue(key, field, value) {
  const map = groups[`${key}.${field}`];
  if (!map) return value;
  if (!(value in map)) throw Error(`Mã ${key}.${field} không hợp lệ`);
  return map[value];
}
export function decodeSqlValue(key, field, value) {
  const map = groups[`${key}.${field}`];
  if (!map) return value;
  const entry = Object.entries(map).find(([, stored]) => stored === value);
  if (!entry) throw Error(`Mã SQL ${key}.${field} không hợp lệ: ${value}`);
  return entry[0];
}
export { groups as sqlValueGroups };
