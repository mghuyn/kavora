import sql from "mssql";
import { emptyState } from "./data.js";
import { AppError } from "./security.js";
import { sqlTable, sqlColumn } from "./sql-names.js";
import { encodeSqlValue, decodeSqlValue } from "./sql-values.js";

// Toàn bộ ghi dữ liệu dùng transaction. Mỗi dòng nghiệp vụ có shopId để
// một SQL Server phục vụ nhiều gian hàng mà không trộn dữ liệu.
export const models = [
  [
    "users",
    "Users",
    {
      id: "text",
      shopId: "text",
      username: "text",
      name: "text",
      role: "text",
      passwordHash: "text",
      active: "bit",
      tokenVersion: "int",
    },
  ],
  [
    "shops",
    "Shops",
    {
      id: "text",
      code: "text",
      name: "text",
      type: "text",
      passwordHash: "text",
      ownerId: "text",
      logoUrl: "text",
      bannerUrl: "text",
      brandColor: "text",
      description: "text",
      active: "bit",
      tokenVersion: "int",
      createdAt: "datetime",
    },
  ],
  ["categories", "Categories", { id: "text", shopId: "text", name: "text" }],
  [
    "products",
    "Products",
    {
      id: "text",
      shopId: "text",
      categoryId: "text",
      name: "text",
      price: "int",
      description: "text",
      available: "bit",
      active: "bit",
      icon: "text",
      imageUrl: "text",
    },
  ],
  [
    "customers",
    "Customers",
    {
      id: "text",
      shopId: "text",
      name: "text",
      phone: "text",
      points: "int",
      totalSpent: "int",
      active: "bit",
      createdAt: "datetime",
    },
  ],
  [
    "tables",
    "DiningTables",
    {
      id: "text",
      shopId: "text",
      name: "text",
      area: "text",
      capacity: "int",
      status: "text",
      active: "bit",
    },
  ],
  [
    "ingredients",
    "Ingredients",
    {
      id: "text",
      shopId: "text",
      name: "text",
      unit: "text",
      stock: "decimal",
      threshold: "decimal",
      price: "int",
      imageUrl: "text",
      description: "text",
    },
  ],
  [
    "recipes",
    "Recipes",
    {
      id: "text",
      shopId: "text",
      productId: "text",
      ingredientId: "text",
      quantity: "decimal",
    },
  ],
  [
    "orders",
    "Orders",
    {
      id: "text",
      shopId: "text",
      tableId: "text",
      tableName: "text",
      userId: "text",
      status: "text",
      version: "int",
      createdAt: "datetime",
    },
  ],
  [
    "orderItems",
    "OrderItems",
    {
      id: "text",
      shopId: "text",
      orderId: "text",
      productId: "text",
      name: "text",
      price: "int",
      quantity: "int",
      note: "text",
      status: "text",
    },
  ],
  [
    "invoices",
    "Invoices",
    {
      id: "text",
      shopId: "text",
      number: "text",
      orderId: "text",
      tableName: "text",
      userId: "text",
      customerId: "text",
      createdAt: "datetime",
      subtotal: "int",
      discount: "int",
      total: "int",
      method: "text",
      received: "int",
      change: "int",
    },
  ],
  [
    "invoiceItems",
    "InvoiceItems",
    {
      id: "text",
      shopId: "text",
      invoiceId: "text",
      productId: "text",
      name: "text",
      price: "int",
      quantity: "int",
      note: "text",
      status: "text",
    },
  ],
  [
    "movements",
    "StockMovements",
    {
      id: "text",
      shopId: "text",
      ingredientId: "text",
      delta: "decimal",
      reason: "text",
      userId: "text",
      createdAt: "datetime",
    },
  ],
  [
    "stockDocs",
    "StockDocs",
    {
      id: "text",
      shopId: "text",
      kind: "text",
      reference: "text",
      note: "text",
      userId: "text",
      createdAt: "datetime",
    },
  ],
  [
    "stockDocItems",
    "StockDocItems",
    {
      id: "text",
      shopId: "text",
      docId: "text",
      ingredientId: "text",
      previousQty: "decimal",
      changeQty: "decimal",
      newQty: "decimal",
    },
  ],
  [
    "cashEntries",
    "CashEntries",
    {
      id: "text",
      shopId: "text",
      kind: "text",
      category: "text",
      amount: "int",
      method: "text",
      note: "text",
      userId: "text",
      createdAt: "datetime",
    },
  ],
  [
    "audit",
    "AuditLog",
    {
      id: "text",
      shopId: "text",
      userId: "text",
      command: "text",
      entityId: "text",
      reason: "text",
      createdAt: "datetime",
    },
  ],
  [
    "idempotency",
    "Idempotency",
    {
      id: "text",
      shopId: "text",
      userId: "text",
      key: "text",
      fingerprint: "text",
      result: "json",
      createdAt: "datetime",
    },
  ],
  [
    "outbox",
    "Outbox",
    {
      id: "text",
      shopId: "text",
      revision: "int",
      createdAt: "datetime",
      published: "bit",
    },
  ],
  [
    "paymentSettings",
    "PaymentSettings",
    {
      id: "text",
      shopId: "text",
      bankCode: "text",
      accountNumber: "text",
      accountName: "text",
      credentialType: "text",
      credential: "text",
      updatedAt: "datetime",
    },
  ],
  [
    "paymentIntents",
    "PaymentIntents",
    {
      id: "text",
      shopId: "text",
      userId: "text",
      key: "text",
      fingerprint: "text",
      request: "json",
      orderId: "text",
      number: "text",
      tableName: "text",
      amount: "int",
      memo: "text",
      accountNumber: "text",
      mode: "text",
      status: "text",
      invoiceId: "text",
      createdAt: "datetime",
      expiresAt: "datetime",
      paidAt: "datetime",
    },
  ],
  [
    "paymentEvents",
    "PaymentEvents",
    {
      id: "text",
      shopId: "text",
      provider: "text",
      transactionId: "text",
      fingerprint: "text",
      paymentId: "text",
      status: "text",
      message: "text",
      payload: "json",
      createdAt: "datetime",
    },
  ],
  [
    "chatMessages",
    "ChatMessages",
    {
      id: "text",
      shopId: "text",
      userId: "text",
      senderName: "text",
      body: "text",
      createdAt: "datetime",
    },
  ],
  [
    "pushDevices",
    "PushDevices",
    {
      id: "text",
      shopId: "text",
      userId: "text",
      token: "text",
      updatedAt: "datetime",
    },
  ],
];

function flatten(s) {
  return {
    ...s,
    orders: s.orders.map(({ items, ...o }) => o),
    orderItems: s.orders.flatMap((o) =>
      o.items.map((i) => ({ ...i, shopId: o.shopId, orderId: o.id })),
    ),
    invoices: s.invoices.map(({ items, ...i }) => i),
    invoiceItems: s.invoices.flatMap((o) =>
      o.items.map((i) => ({
        ...i,
        id: `${o.id}:${i.id}`,
        shopId: o.shopId,
        invoiceId: o.id,
      })),
    ),
    stockDocs: s.stockDocs.map(({ items, ...d }) => d),
    stockDocItems: s.stockDocs.flatMap((d) =>
      d.items.map((i) => ({ ...i, shopId: d.shopId, docId: d.id })),
    ),
  };
}

const types = {
  text: sql.NVarChar(sql.MAX),
  int: sql.Int,
  decimal: sql.Decimal(18, 3),
  bit: sql.Bit,
  json: sql.NVarChar(sql.MAX),
  datetime: sql.DateTime2(3),
};

function buildState(recordsets) {
  const state = emptyState();

  models.forEach(([key, _table, fields], index) => {
    const rows = recordsets[index] ?? [];
    state[key] = rows.map((row) =>
      Object.fromEntries(
        Object.entries(fields).map(([field, type]) => [
          field,
          type === "datetime"
            ? (row[field]?.toISOString() ?? null)
            : type === "json"
              ? JSON.parse(row[field])
              : type === "bit"
                ? !!row[field]
                : decodeSqlValue(key, field, row[field]),
        ]),
      ),
    );
  });

  state.revision = recordsets[models.length]?.[0]?.revision ?? 0;
  state.orders = state.orders.map((order) => ({
    ...order,
    items: state.orderItems
      .filter((item) => item.orderId === order.id)
      .map(({ orderId, shopId, ...item }) => item),
  }));
  state.invoices = state.invoices.map((invoice) => ({
    ...invoice,
    items: state.invoiceItems
      .filter((item) => item.invoiceId === invoice.id)
      .map(({ invoiceId, shopId, id, ...item }) => ({
        ...item,
        id: id.slice(invoice.id.length + 1),
      })),
  }));
  state.stockDocs = state.stockDocs.map((document) => ({
    ...document,
    items: state.stockDocItems
      .filter((item) => item.docId === document.id)
      .map(({ docId, shopId, ...item }) => item),
  }));

  delete state.orderItems;
  delete state.invoiceItems;
  delete state.stockDocItems;
  return state;
}

function stateSelectQuery() {
  const selects = models.map(([_key, table, fields]) => {
    const columns = Object.keys(fields)
      .map((field) => `[${sqlColumn(field)}] AS [${field}]`)
      .join(",");
    return `SELECT ${columns} FROM ${sqlTable(table)}`;
  });

  selects.push(
    "SELECT [LanThayDoi] AS revision FROM [ungdung].[TrangThaiUngDung] WHERE [Ma]=1",
  );
  return selects.join(";\n");
}

const readStateQuery = stateSelectQuery();

export class SqlStore {
  static async connect(env = process.env) {
    const pool = await new sql.ConnectionPool({
      server: env.SQL_SERVER ?? "localhost",
      port: Number(env.SQL_PORT ?? 1433),
      database: env.SQL_DATABASE ?? "Kavora",
      user: env.SQL_USER,
      password: env.SQL_PASSWORD,
      options: {
        useUTC: true,
        encrypt: env.SQL_ENCRYPT !== "false",
        trustServerCertificate: env.SQL_TRUST_CERT === "true",
      },
      pool: { max: 5 },
    }).connect();

    const installed = await pool
      .request()
      .query(
        "SELECT OBJECT_ID(N'ungdung.NguonNhanTien',N'U') AS bank, " +
          "OBJECT_ID(N'ungdung.PhienThanhToan',N'U') AS payment, " +
          "OBJECT_ID(N'ungdung.DoiSoatChuyenKhoan',N'U') AS event, " +
          "OBJECT_ID(N'ungdung.TinNhanNoiBo',N'U') AS chat, " +
          "OBJECT_ID(N'ungdung.ThietBiNhanTin',N'U') AS device",
      );

    if (Object.values(installed.recordset[0]).some((value) => value == null)) {
      await pool.close();
      throw new Error(
        "Database Kavora thiếu các bảng cần thiết. Với database mới, chạy database/Kavora.sql trong SSMS.",
      );
    }

    const branding = await pool.request().query(
      "SELECT COL_LENGTH(N'ungdung.GianHang',N'DuongDanLogo') AS logo, " +
      "COL_LENGTH(N'ungdung.GianHang',N'DuongDanBanner') AS banner, " +
      "COL_LENGTH(N'ungdung.GianHang',N'MauChuDao') AS color, " +
      "COL_LENGTH(N'ungdung.GianHang',N'MoTa') AS description"
    );
    if (Object.values(branding.recordset[0]).some((value) => value == null)) {
      await pool.close();
      throw new Error("Chạy database/05_Shop_Profile.sql trong SSMS trước khi khởi động backend.");
    }
    return new SqlStore(pool);
  }

  constructor(pool) {
    this.pool = pool;
  }

  // Chat không cần nạp toàn bộ dữ liệu quán. Đọc trực tiếp giúp màn nhắn tin nhẹ hơn.
  async listChatMessages(shopId, { cursor = null, limit = 40 } = {}) {
    const request = this.pool
      .request()
      .input("shopId", sql.NVarChar(100), shopId)
      .input("limit", sql.Int, limit + 1);
    let where = "[MaGianHang]=@shopId";

    if (cursor) {
      request.input("beforeAt", sql.DateTime2(3), new Date(cursor.createdAt));
      request.input("beforeId", sql.NVarChar(100), cursor.id);
      where +=
        " AND ([NgayTao]<@beforeAt OR ([NgayTao]=@beforeAt AND [Ma]<@beforeId))";
    }

    const result = await request.query(
      `SELECT TOP (@limit) [Ma] AS id, [MaGianHang] AS shopId, [MaTaiKhoan] AS userId,
       [TenNguoiGui] AS senderName, [NoiDungTinNhan] AS body, [NgayTao] AS createdAt
       FROM ${sqlTable("ChatMessages")} WHERE ${where}
       ORDER BY [NgayTao] DESC, [Ma] DESC`,
    );

    const rows = result.recordset.map((row) => ({
      ...row,
      createdAt: row.createdAt.toISOString(),
    }));
    const hasMore = rows.length > limit;
    return { messages: rows.slice(0, limit).reverse(), hasMore };
  }

  async appendChatMessage(message, outboxId) {
    const tx = new sql.Transaction(this.pool);
    await tx.begin(sql.ISOLATION_LEVEL.SERIALIZABLE);

    try {
      await new sql.Request(tx).query(
        "DECLARE @r int; EXEC @r=sp_getapplock @Resource=N'KavoraChat', @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r<0 THROW 51000, 'Could not acquire chat lock', 1;",
      );

      const changed = await new sql.Request(tx).query(
        "UPDATE [ungdung].[TrangThaiUngDung] SET [LanThayDoi]=[LanThayDoi]+1 OUTPUT INSERTED.[LanThayDoi] AS revision WHERE [Ma]=1;",
      );
      const revision = changed.recordset[0].revision;
      const createdAt = new Date(message.createdAt);

      const messageRequest = new sql.Request(tx);
      messageRequest.input("id", sql.NVarChar(100), message.id);
      messageRequest.input("shopId", sql.NVarChar(100), message.shopId);
      messageRequest.input("userId", sql.NVarChar(100), message.userId);
      messageRequest.input("senderName", sql.NVarChar(120), message.senderName);
      messageRequest.input("body", sql.NVarChar(1000), message.body);
      messageRequest.input("createdAt", sql.DateTime2(3), createdAt);

      await messageRequest.query(
        `INSERT INTO ${sqlTable("ChatMessages")} ([Ma],[MaGianHang],[MaTaiKhoan],[TenNguoiGui],[NoiDungTinNhan],[NgayTao])
         VALUES (@id,@shopId,@userId,@senderName,@body,@createdAt)`,
      );

      const outbox = new sql.Request(tx);
      outbox.input("id", sql.NVarChar(100), outboxId);
      outbox.input("shopId", sql.NVarChar(100), message.shopId);
      outbox.input("revision", sql.Int, revision);
      outbox.input("createdAt", sql.DateTime2(3), createdAt);

      await outbox.query(
        `INSERT INTO ${sqlTable("Outbox")} ([Ma],[MaGianHang],[LanThayDoi],[NgayTao],[DaDongBo])
         VALUES (@id,@shopId,@revision,@createdAt,0)`,
      );

      await tx.commit();
      return { message, revision };
    } catch (error) {
      try {
        await tx.rollback();
      } catch {}
      throw error;
    }
  }

  async chatPushTokens(shopId, senderId) {
    const result = await this.pool
      .request()
      .input("shopId", sql.NVarChar(100), shopId)
      .input("senderId", sql.NVarChar(100), senderId)
      .query(
        "SELECT DISTINCT d.[MaPush] AS token FROM [ungdung].[ThietBiNhanTin] d " +
          "JOIN [ungdung].[TaiKhoan] u ON u.[Ma]=d.[MaTaiKhoan] " +
          "WHERE d.[MaGianHang]=@shopId AND d.[MaTaiKhoan]<>@senderId AND u.[HoatDong]=1",
      );

    return result.recordset.map((row) => row.token);
  }

  async saveChatDevice(device) {
    const tx = new sql.Transaction(this.pool);
    await tx.begin();

    try {
      const remove = new sql.Request(tx);
      remove.input("token", sql.NVarChar(512), device.token);
      await remove.query(
        "DELETE FROM [ungdung].[ThietBiNhanTin] WHERE [MaPush]=@token",
      );

      const insert = new sql.Request(tx);
      insert.input("id", sql.NVarChar(100), device.id);
      insert.input("shopId", sql.NVarChar(100), device.shopId);
      insert.input("userId", sql.NVarChar(100), device.userId);
      insert.input("token", sql.NVarChar(512), device.token);
      insert.input("updatedAt", sql.DateTime2(3), new Date(device.updatedAt));

      await insert.query(
        "INSERT INTO [ungdung].[ThietBiNhanTin] ([Ma],[MaGianHang],[MaTaiKhoan],[MaPush],[NgayCapNhat]) VALUES (@id,@shopId,@userId,@token,@updatedAt)",
      );

      await tx.commit();
    } catch (error) {
      try {
        await tx.rollback();
      } catch {}
      throw error;
    }
  }

  async removeChatDevice(userId, token) {
    await this.pool
      .request()
      .input("userId", sql.NVarChar(100), userId)
      .input("token", sql.NVarChar(512), token)
      .query(
        "DELETE FROM [ungdung].[ThietBiNhanTin] WHERE [MaTaiKhoan]=@userId AND [MaPush]=@token",
      );
  }

  async removeChatTokens(tokens) {
    if (!tokens.length) return;

    const request = this.pool.request();
    const names = tokens.map((token, index) => {
      const name = `token${index}`;
      request.input(name, sql.NVarChar(512), token);
      return `@${name}`;
    });

    await request.query(
      `DELETE FROM [ungdung].[ThietBiNhanTin] WHERE [MaPush] IN (${names.join(",")})`,
    );
  }

  async read() {
    // Bootstrap, SSE và Firebase flush chỉ đọc. Trước đây chúng đi qua
    // SERIALIZABLE + applock rồi chạy từng SELECT, khiến Render chờ SQL rất lâu.
    // Một batch chỉ còn một round-trip tới SQL và không chặn thao tác bán hàng.
    const result = await this.pool.request().query(readStateQuery);
    return buildState(result.recordsets);
  }

  async transact(fn, write = true) {
    const tx = new sql.Transaction(this.pool);
    await tx.begin(sql.ISOLATION_LEVEL.SERIALIZABLE);

    try {
      await new sql.Request(tx).query(
        "DECLARE @r int; EXEC @r=sp_getapplock @Resource=N'KavoraBusiness', @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r<0 THROW 51000, 'Could not acquire Kavora lock', 1;",
      );

      const loaded = await new sql.Request(tx).query(readStateQuery);
      const s = buildState(loaded.recordsets);

      const before = flatten(structuredClone(s));
      const result = await fn(s);

      if (write) {
        const after = flatten(s);

        const changedTables = after.tables.filter(
          (t) =>
            t.active && !before.tables.find((old) => old.id === t.id)?.active,
        );
        const openedTables = after.orders
          .filter((o) => o.status === "active")
          .map((o) => o.tableId);
        const guardedIds = [
          ...new Set([...changedTables.map((t) => t.id), ...openedTables]),
        ].filter((id) => /^ban-\d+$/.test(id));

        if (guardedIds.length) {
          const source = await new sql.Request(tx).query(
            "SELECT OBJECT_ID(N'dbo.HoaDonBans',N'U') AS id",
          );

          if (source.recordset[0].id) {
            const req = new sql.Request(tx);
            guardedIds.forEach((id, i) =>
              req.input(`b${i}`, sql.Int, Number(id.slice(4))),
            );

            const blocked = await req.query(
              `SELECT TOP (1) MaBan FROM dbo.HoaDonBans
               WHERE MaBan IN (${guardedIds.map((_, i) => `@b${i}`).join(",")})
               AND TrangThaiThanhToan='UNPAID'
               AND TrangThaiHoaDon NOT IN ('CANCELLED','COMPLETED')`,
            );

            if (blocked.recordset.length) {
              throw new AppError(
                409,
                "Bàn nguồn còn đơn chưa đóng. Đối soát hóa đơn cũ trước khi mở bàn trong app mới.",
              );
            }
          }
        }

        // Xóa bảng con trước bảng cha. Không xóa dữ liệu kế toán đã phát sinh.
        for (const [key, table] of [...models].reverse()) {
          const nextIds = new Set(after[key].map((x) => x.id));

          for (const row of before[key]) {
            if (!nextIds.has(row.id)) {
              await new sql.Request(tx)
                .input("id", sql.NVarChar(100), row.id)
                .query(`DELETE FROM ${sqlTable(table)} WHERE [Ma]=@id`);
            }
          }
        }

        for (const [key, table, fields] of models) {
          const old = new Map(before[key].map((x) => [x.id, x]));

          for (const row of after[key]) {
            if (JSON.stringify(old.get(row.id)) === JSON.stringify(row))
              continue;

            const columns = Object.keys(fields);
            const req = new sql.Request(tx);

            columns.forEach((f, i) =>
              req.input(
                `p${i}`,
                types[fields[f]],
                fields[f] === "datetime"
                  ? row[f] == null
                    ? null
                    : new Date(row[f])
                  : fields[f] === "json"
                    ? JSON.stringify(row[f])
                    : encodeSqlValue(key, f, row[f] ?? null),
              ),
            );

            if (old.has(row.id)) {
              await req.query(
                `UPDATE ${sqlTable(table)} SET ${columns
                  .filter((f) => f !== "id")
                  .map((f) => `[${sqlColumn(f)}]=@p${columns.indexOf(f)}`)
                  .join(",")} WHERE [Ma]=@p0`,
              );
            } else {
              await req.query(
                `INSERT INTO ${sqlTable(table)} (${columns.map((f) => `[${sqlColumn(f)}]`).join(",")})
                 VALUES (${columns.map((_, i) => `@p${i}`).join(",")})`,
              );
            }
          }
        }

        await new sql.Request(tx)
          .input("revision", sql.Int, s.revision)
          .query(
            "UPDATE [ungdung].[TrangThaiUngDung] SET [LanThayDoi]=@revision WHERE [Ma]=1",
          );
      }

      await tx.commit();
      return result;
    } catch (e) {
      try {
        await tx.rollback();
      } catch {}
      throw e;
    }
  }

  async sourceReview() {
    const exists = await this.pool
      .request()
      .query("SELECT OBJECT_ID(N'ungdung.LichSuHoaDonNguon', N'V') AS id");

    if (!exists.recordset[0].id)
      return { available: false, issues: [], invoices: [] };

    const result = await this.pool
      .request()
      .query(
        "SELECT TOP (500) Ma AS id, LoaiVanDe AS kind, MaHoaDonNguon AS invoiceId, MaBanNguon AS tableId, NoiDung AS message, DaXuLy AS resolved FROM ungdung.DoiSoatDuLieu ORDER BY Ma; SELECT TOP (500) MaHoaDonBan AS id, MaHoaDon AS number, MaBan AS tableId, NgayLapHoaDon AS createdAt, TongTien AS total, TrangThaiChuan AS status, CanDoiSoat AS needsReview FROM ungdung.LichSuHoaDonNguon ORDER BY NgayLapHoaDon DESC;",
      );

    return {
      available: true,
      issues: result.recordsets[0],
      invoices: result.recordsets[1],
    };
  }

  async close() {
    await this.pool.close();
  }
}
