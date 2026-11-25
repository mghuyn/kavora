import { models } from "./sql-store.js";
import { columnNames } from "./sql-names.js";

// SQL Store dùng chung các map này cho đọc và ghi.
// Bổ sung cột trước khi API kết nối SQL Server.
columnNames.description = "MoTa";

Object.assign(models.find(([key]) => key === "products")[2], {
  description: "text",
});

Object.assign(models.find(([key]) => key === "ingredients")[2], {
  price: "int",
  imageUrl: "text",
  description: "text",
});
