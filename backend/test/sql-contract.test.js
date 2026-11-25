import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { models } from "../src/sql-store.js";
import { sqlTable, sqlColumn } from "../src/sql-names.js";
import {
  encodeSqlValue,
  decodeSqlValue,
  sqlValueGroups,
} from "../src/sql-values.js";
import { roles } from "../src/security.js";
const ddl = fs
  .readFileSync(new URL("../../database/Kavora.sql", import.meta.url), "utf8")
  .replaceAll("''", "'");
test("SQL storage contract: every field has Vietnamese DDL column and compatible code constraints", () => {
  for (const [key, table, fields] of models) {
    const name = sqlTable(table),
      start = ddl.indexOf(`CREATE TABLE ${name} (`);
    assert.ok(start >= 0, table);
    const block = ddl.slice(start, ddl.indexOf("\n);", start));
    for (const field of Object.keys(fields))
      assert.ok(block.includes(`[${sqlColumn(field)}]`), `${table}.${field}`);
    for (const [name, map] of Object.entries(sqlValueGroups)) {
      if (!name.startsWith(key + ".")) continue;
      for (const value of Object.values(map))
        assert.ok(ddl.includes(`'${value}'`), `Missing SQL code ${value}`);
    }
  }
  assert.match(ddl, /WHERE \[TrangThai\]=N'DANG_MO'/);
  for (const role of roles)
    assert.equal(
      decodeSqlValue("users", "role", encodeSqlValue("users", "role", role)),
      role,
    );
  assert.throws(() => sqlTable("unknown"));
  assert.throws(() => sqlColumn("unknown"));
});
test("Persisted Vietnamese workflow and roles translate back without ambiguity", () => {
  for (const [path, map] of Object.entries(sqlValueGroups)) {
    const [key, field] = path.split(".");
    assert.equal(new Set(Object.values(map)).size, Object.keys(map).length);
    for (const [api, stored] of Object.entries(map)) {
      assert.equal(encodeSqlValue(key, field, api), stored);
      assert.equal(decodeSqlValue(key, field, stored), api);
    }
    assert.throws(() => decodeSqlValue(key, field, "CORRUPT"));
  }
});

test("Migration retains source tables and supports isolated shops", () => {
  const executable = ddl.replace(/^\s*--.*$/gm, "");
  assert.doesNotMatch(executable, /\b(?:DROP|TRUNCATE)\s+TABLE\s+\[dbo\]\./i);
  assert.doesNotMatch(executable, /\b(?:DELETE\s+FROM|UPDATE)\s+\[dbo\]\./i);
  assert.doesNotMatch(executable, /CONSTRAINT CK_GianHang_MotQuan CHECK/);
  assert.match(executable, /UX_GianHang_MaTruyCap/);
  assert.match(executable, /UX_TaiKhoan_GianHang_TenDangNhap/);
  assert.match(executable, /trg_DinhLuong_DungGianHang/);
  assert.match(executable, /trg_ChiTietDon_DungGianHang/);
  assert.match(executable, /sp_BaoCaoDoanhThuGianHang/);
  assert.match(executable, /sp_TonKhoCanNhap/);
  assert.match(executable, /DROP TABLE IF EXISTS \[ungdung\]\.\[HoaDon\]/);
  assert.match(
    executable,
    /IF OBJECT_ID\(N'ungdung\.GianHang', N'U'\) IS NOT NULL[\s\S]*?RETURN;[\s\S]*?BEGIN TRY/,
  );
});
