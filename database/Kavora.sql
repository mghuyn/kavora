/*
  KAVORA - SQL SERVER, MOT FILE KHOI TAO + DU LIEU DEMO.
  Nguon: beanflow/database/BeanFlow.sql trong file nguoi dung cung cap.
  Bao gom: schema, bang, khoa, chi muc, du lieu demo, view, trigger, procedure.
  Chi chay cho database Kavora chua co cac bang schema ungdung.
  KHONG DROP DATABASE, KHONG DROP TABLE, KHONG BACKUP/RESTORE.
  Ma truy cap gian hang mau: KAVORA.
  Mat khau demo duoc giu nguyen theo hash goc: BeanFlow@123.
  Can doi mat khau truoc khi trien khai thuc te.
*/
/*
 

  Gian hàng: KAVORA / BeanFlow@123 (mat khau demo cu)
  Nhân viên : admin, quanly, thungan, phucvu, bep, thukho, ketoan
  Mật khẩu : BeanFlow@123
*/
IF DB_ID(N'Kavora') IS NULL EXEC(N'CREATE DATABASE [Kavora]');
GO
USE [Kavora];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- FILE TAO MOI: Neu Kavora da co bang ung dung thi dung, KHONG ghi de/xoa data.
IF EXISTS (
 SELECT 1 FROM sys.tables AS t
 JOIN sys.schemas AS sc ON sc.schema_id = t.schema_id
 WHERE sc.name = N'ungdung'
)
    THROW 51000, N'Database Kavora da co du lieu ung dung. File nay chi dung tao moi; khong ghi de.', 1;

BEGIN TRY
  BEGIN TRANSACTION;
  IF SCHEMA_ID(N'ungdung') IS NULL
    EXEC(N'CREATE SCHEMA [ungdung] AUTHORIZATION [dbo]');

  /* 1. Cấu trúc dữ liệu */
  CREATE TABLE [ungdung].[TrangThaiUngDung] (
    [Ma] int NOT NULL PRIMARY KEY CHECK ([Ma] = 1),
    [LanThayDoi] int NOT NULL DEFAULT 0 CHECK ([LanThayDoi] >= 0)
  );

  CREATE TABLE [ungdung].[TaiKhoan] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NULL,
    [TenDangNhap] nvarchar(50) NOT NULL,
    [Ten] nvarchar(120) NOT NULL,
    [VaiTro] nvarchar(20) NOT NULL,
    [MatKhauBam] nvarchar(200) NOT NULL,
    [HoatDong] bit NOT NULL DEFAULT 1,
    [PhienDangNhap] int NOT NULL DEFAULT 0 CHECK ([PhienDangNhap] >= 0),
    CHECK ([VaiTro] IN (N'QUAN_TRI',N'QUAN_LY',N'THU_NGAN',N'PHUC_VU',N'BEP',N'THU_KHO',N'KE_TOAN')),
    CHECK (([VaiTro]=N'QUAN_TRI' AND [MaGianHang] IS NULL) OR ([VaiTro]<>N'QUAN_TRI' AND [MaGianHang] IS NOT NULL))
  );

  CREATE TABLE [ungdung].[GianHang] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaTruyCap] nvarchar(30) NOT NULL,
    [Ten] nvarchar(120) NOT NULL,
    [LoaiGianHang] nvarchar(30) NOT NULL CHECK ([LoaiGianHang] IN (N'QUAN_CA_PHE',N'NHA_HANG',N'KHAC')),
    [MatKhauBam] nvarchar(200) NOT NULL,
    [MaChuSoHuu] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [HoatDong] bit NOT NULL DEFAULT 1,
    [PhienDangNhap] int NOT NULL DEFAULT 0 CHECK ([PhienDangNhap] >= 0),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[DanhMuc] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL
  );

  CREATE TABLE [ungdung].[MatHang] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaDanhMuc] nvarchar(100) NOT NULL REFERENCES [ungdung].[DanhMuc]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [DonGia] int NOT NULL CHECK ([DonGia] BETWEEN 0 AND 100000000),
    [MoTa] nvarchar(500) NOT NULL DEFAULT N'',
    [DangBan] bit NOT NULL DEFAULT 1,
    [HoatDong] bit NOT NULL DEFAULT 1,
    [BieuTuong] nvarchar(20) NOT NULL DEFAULT N'food',
    [DuongDanAnh] nvarchar(1500) NOT NULL DEFAULT N''
  );

  CREATE TABLE [ungdung].[KhachHang] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [SoDienThoai] nvarchar(20) NOT NULL DEFAULT N'',
    [DiemTichLuy] int NOT NULL DEFAULT 0 CHECK ([DiemTichLuy] >= 0),
    [TongChiTieu] int NOT NULL DEFAULT 0 CHECK ([TongChiTieu] >= 0),
    [HoatDong] bit NOT NULL DEFAULT 1,
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[Ban] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [KhuVuc] nvarchar(120) NOT NULL,
    [SucChua] int NOT NULL CHECK ([SucChua] > 0),
    [TrangThai] nvarchar(20) NOT NULL CHECK ([TrangThai] IN (N'TRONG',N'DANG_PHUC_VU',N'CHO_DON')),
    [HoatDong] bit NOT NULL DEFAULT 1
  );

  CREATE TABLE [ungdung].[NguyenLieu] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [DonVi] nvarchar(120) NOT NULL,
    [TonKho] decimal(18,3) NOT NULL,
    [TonToiThieu] decimal(18,3) NOT NULL,
    [DonGia] int NOT NULL DEFAULT 0,
    [DuongDanAnh] nvarchar(1500) NOT NULL DEFAULT N'',
    [MoTa] nvarchar(500) NOT NULL DEFAULT N'',
    CHECK ([TonKho]>=0 AND [TonToiThieu]>=0 AND [DonGia]>=0)
  );

  CREATE TABLE [ungdung].[DinhLuong] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaMatHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[MatHang]([Ma]),
    [MaNguyenLieu] nvarchar(100) NOT NULL REFERENCES [ungdung].[NguyenLieu]([Ma]),
    [SoLuong] decimal(18,3) NOT NULL CHECK ([SoLuong] > 0)
  );

  CREATE TABLE [ungdung].[DonGoiMon] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaBan] nvarchar(100) NOT NULL REFERENCES [ungdung].[Ban]([Ma]),
    [TenBan] nvarchar(120) NOT NULL,
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [TrangThai] nvarchar(20) NOT NULL CHECK ([TrangThai] IN (N'DANG_MO',N'DA_THANH_TOAN',N'DA_HUY')),
    [PhienBan] int NOT NULL DEFAULT 1 CHECK ([PhienBan] > 0),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[ChiTietDonGoiMon] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaDonGoiMon] nvarchar(100) NOT NULL REFERENCES [ungdung].[DonGoiMon]([Ma]),
    [MaMatHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[MatHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [DonGia] int NOT NULL CHECK ([DonGia] >= 0),
    [SoLuong] int NOT NULL CHECK ([SoLuong] > 0),
    [GhiChu] nvarchar(200) NOT NULL DEFAULT N'',
    [TrangThai] nvarchar(20) NOT NULL CHECK ([TrangThai] IN (N'CHO_CHE_BIEN',N'DANG_CHE_BIEN',N'CHO_PHUC_VU',N'DA_PHUC_VU',N'DA_HUY'))
  );

  CREATE TABLE [ungdung].[HoaDon] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [SoHoaDon] nvarchar(80) NOT NULL,
    [MaDonGoiMon] nvarchar(100) NOT NULL REFERENCES [ungdung].[DonGoiMon]([Ma]),
    [TenBan] nvarchar(120) NOT NULL,
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [MaKhachHang] nvarchar(100) NULL REFERENCES [ungdung].[KhachHang]([Ma]),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    [TienHang] int NOT NULL,
    [TienGiam] int NOT NULL,
    [TongTien] int NOT NULL,
    [PhuongThuc] nvarchar(30) NOT NULL CHECK ([PhuongThuc] IN (N'TIEN_MAT',N'CHUYEN_KHOAN')),
    [TienNhan] int NOT NULL,
    [TienThua] int NOT NULL,
    CHECK ([TienHang]>=0 AND [TienGiam] BETWEEN 0 AND [TienHang] AND [TongTien]=[TienHang]-[TienGiam] AND [TienNhan]>=[TongTien] AND [TienThua]=[TienNhan]-[TongTien])
  );

  CREATE TABLE [ungdung].[ChiTietHoaDon] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaHoaDon] nvarchar(100) NOT NULL REFERENCES [ungdung].[HoaDon]([Ma]),
    [MaMatHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[MatHang]([Ma]),
    [Ten] nvarchar(120) NOT NULL,
    [DonGia] int NOT NULL CHECK ([DonGia] >= 0),
    [SoLuong] int NOT NULL CHECK ([SoLuong] > 0),
    [GhiChu] nvarchar(200) NOT NULL DEFAULT N'',
    [TrangThai] nvarchar(20) NOT NULL CHECK ([TrangThai] IN (N'CHO_CHE_BIEN',N'DANG_CHE_BIEN',N'CHO_PHUC_VU',N'DA_PHUC_VU',N'DA_HUY'))
  );

  CREATE TABLE [ungdung].[BienDongKho] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaNguyenLieu] nvarchar(100) NOT NULL REFERENCES [ungdung].[NguyenLieu]([Ma]),
    [SoLuongThayDoi] decimal(18,3) NOT NULL CHECK ([SoLuongThayDoi] <> 0),
    [LyDo] nvarchar(200) NOT NULL,
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[PhieuKho] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Loai] nvarchar(20) NOT NULL CHECK ([Loai] IN (N'NHAP_KHO',N'XUAT_KHO',N'KIEM_KE')),
    [SoChungTu] nvarchar(100) NOT NULL,
    [GhiChu] nvarchar(200) NOT NULL DEFAULT N'',
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[ChiTietPhieuKho] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaPhieuKho] nvarchar(100) NOT NULL REFERENCES [ungdung].[PhieuKho]([Ma]),
    [MaNguyenLieu] nvarchar(100) NOT NULL REFERENCES [ungdung].[NguyenLieu]([Ma]),
    [TonTruoc] decimal(18,3) NOT NULL,
    [SoLuongThayDoi] decimal(18,3) NOT NULL,
    [TonSau] decimal(18,3) NOT NULL,
    CHECK ([TonTruoc]>=0 AND [TonSau]>=0 AND [TonSau]=[TonTruoc]+[SoLuongThayDoi])
  );

  CREATE TABLE [ungdung].[SoQuy] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [Loai] nvarchar(10) NOT NULL CHECK ([Loai] IN (N'THU',N'CHI')),
    [DanhMucThuChi] nvarchar(120) NOT NULL,
    [SoTien] int NOT NULL CHECK ([SoTien] > 0),
    [PhuongThuc] nvarchar(30) NOT NULL CHECK ([PhuongThuc] IN (N'TIEN_MAT',N'CHUYEN_KHOAN')),
    [GhiChu] nvarchar(200) NOT NULL DEFAULT N'',
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[NhatKy] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [ThaoTac] nvarchar(80) NOT NULL,
    [MaDoiTuong] nvarchar(100) NULL,
    [LyDo] nvarchar(200) NOT NULL DEFAULT N'',
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[YeuCauDaXuLy] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [KhoaYeuCau] nvarchar(100) NOT NULL,
    [DauVanTay] nvarchar(64) NOT NULL,
    [KetQua] nvarchar(max) NOT NULL CHECK (ISJSON([KetQua]) = 1),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
  );

  CREATE TABLE [ungdung].[HangDoiDongBo] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [LanThayDoi] int NOT NULL CHECK ([LanThayDoi] >= 0),
    [NgayTao] datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    [DaDongBo] bit NOT NULL DEFAULT 0
  );

  CREATE TABLE [ungdung].[NguonNhanTien] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL UNIQUE REFERENCES [ungdung].[GianHang]([Ma]),
    [MaNganHang] nvarchar(20) NOT NULL,
    [SoTaiKhoan] nvarchar(19) NOT NULL,
    [TenChuTaiKhoan] nvarchar(100) NOT NULL,
    [KieuXacThuc] nvarchar(20) NOT NULL CHECK ([KieuXacThuc] IN (N'hmac', N'api_key')),
    [KhoaWebhookMaHoa] nvarchar(512) NOT NULL DEFAULT N'',
    [NgayCapNhat] datetime2(3) NOT NULL
  );
  CREATE TABLE [ungdung].[PhienThanhToan] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [KhoaYeuCau] nvarchar(100) NOT NULL,
    [DauVanTay] nvarchar(64) NOT NULL,
    [YeuCauThanhToan] nvarchar(max) NOT NULL CHECK (ISJSON([YeuCauThanhToan])=1),
    [MaDonGoiMon] nvarchar(100) NOT NULL REFERENCES [ungdung].[DonGoiMon]([Ma]),
    [SoHoaDon] nvarchar(40) NOT NULL,
    [TenBan] nvarchar(120) NOT NULL,
    [SoTien] int NOT NULL CHECK ([SoTien] > 0),
    [NoiDungChuyenKhoan] nvarchar(30) NOT NULL,
    [SoTaiKhoan] nvarchar(19) NOT NULL,
    [CheDoThanhToan] nvarchar(30) NOT NULL,
    [TrangThai] nvarchar(20) NOT NULL CHECK ([TrangThai] IN (N'pending',N'processing',N'paid',N'expired',N'cancelled')),
    [MaHoaDon] nvarchar(100) NULL REFERENCES [ungdung].[HoaDon]([Ma]),
    [NgayTao] datetime2(3) NOT NULL,
    [HetHan] datetime2(3) NOT NULL,
    [NgayThanhToan] datetime2(3) NULL
  );
  CREATE TABLE [ungdung].[DoiSoatChuyenKhoan] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [NhaCungCap] nvarchar(30) NOT NULL,
    [MaGiaoDich] nvarchar(100) NOT NULL,
    [DauVanTay] nvarchar(64) NOT NULL,
    [MaPhienThanhToan] nvarchar(100) NULL REFERENCES [ungdung].[PhienThanhToan]([Ma]),
    [TrangThai] nvarchar(20) NOT NULL,
    [ThongDiep] nvarchar(500) NOT NULL,
    [NoiDungGiaoDich] nvarchar(max) NOT NULL CHECK (ISJSON([NoiDungGiaoDich])=1),
    [NgayTao] datetime2(3) NOT NULL
  );
  CREATE TABLE [ungdung].[TinNhanNoiBo] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [TenNguoiGui] nvarchar(120) NOT NULL,
    [NoiDungTinNhan] nvarchar(1000) NOT NULL,
    [NgayTao] datetime2(3) NOT NULL
  );
  CREATE TABLE [ungdung].[ThietBiNhanTin] (
    [Ma] nvarchar(100) NOT NULL PRIMARY KEY,
    [MaGianHang] nvarchar(100) NOT NULL REFERENCES [ungdung].[GianHang]([Ma]),
    [MaTaiKhoan] nvarchar(100) NOT NULL REFERENCES [ungdung].[TaiKhoan]([Ma]),
    [MaPush] nvarchar(512) NOT NULL UNIQUE,
    [NgayCapNhat] datetime2(3) NOT NULL
  );

  /* 2. Chỉ mục */
  CREATE UNIQUE INDEX UX_PhienThanhToan_MaYeuCau ON [ungdung].[PhienThanhToan]([MaTaiKhoan],[KhoaYeuCau]);
  CREATE UNIQUE INDEX UX_DoiSoat_MaGiaoDich ON [ungdung].[DoiSoatChuyenKhoan]([NhaCungCap],[MaGiaoDich]);
  CREATE UNIQUE INDEX UX_GianHang_MaTruyCap ON [ungdung].[GianHang]([MaTruyCap]);
  CREATE UNIQUE INDEX UX_TaiKhoan_GianHang_TenDangNhap ON [ungdung].[TaiKhoan]([MaGianHang],[TenDangNhap]) WHERE [MaGianHang] IS NOT NULL;
  CREATE UNIQUE INDEX UX_TaiKhoan_QuanTri_TenDangNhap ON [ungdung].[TaiKhoan]([TenDangNhap]) WHERE [MaGianHang] IS NULL;
  CREATE UNIQUE INDEX UX_DanhMuc_GianHang_Ten ON [ungdung].[DanhMuc]([MaGianHang],[Ten]);
  CREATE UNIQUE INDEX UX_KhachHang_GianHang_SoDienThoai ON [ungdung].[KhachHang]([MaGianHang],[SoDienThoai]) WHERE [SoDienThoai]<>N'';
  CREATE UNIQUE INDEX UX_DinhLuong_MatHangNguyenLieu ON [ungdung].[DinhLuong]([MaGianHang],[MaMatHang],[MaNguyenLieu]);
  CREATE UNIQUE INDEX UX_DonGoiMon_BanDangMo ON [ungdung].[DonGoiMon]([MaGianHang],[MaBan]) WHERE [TrangThai]=N'DANG_MO';
  CREATE UNIQUE INDEX UX_HoaDon_GianHang_SoHoaDon ON [ungdung].[HoaDon]([MaGianHang],[SoHoaDon]);
  CREATE UNIQUE INDEX UX_HoaDon_DonGoiMon ON [ungdung].[HoaDon]([MaDonGoiMon]);
  CREATE UNIQUE INDEX UX_PhieuKho_GianHang_SoChungTu ON [ungdung].[PhieuKho]([MaGianHang],[SoChungTu]);
  CREATE UNIQUE INDEX UX_ChiTietPhieuKho_PhieuNguyenLieu ON [ungdung].[ChiTietPhieuKho]([MaPhieuKho],[MaNguyenLieu]);
  CREATE UNIQUE INDEX UX_YeuCau_KhoaNhanVien ON [ungdung].[YeuCauDaXuLy]([MaTaiKhoan],[KhoaYeuCau]);
  CREATE INDEX IX_HoaDon_GianHang_NgayTao ON [ungdung].[HoaDon]([MaGianHang],[NgayTao]);
  CREATE INDEX IX_SoQuy_GianHang_NgayTao ON [ungdung].[SoQuy]([MaGianHang],[NgayTao]);
  CREATE INDEX IX_HangDoi_ChuaDongBo ON [ungdung].[HangDoiDongBo]([DaDongBo],[LanThayDoi]);
  CREATE INDEX IX_TinNhanNoiBo_GianHang_NgayTao ON [ungdung].[TinNhanNoiBo]([MaGianHang],[NgayTao] DESC,[Ma] DESC);

  /* 3. Dữ liệu mẫu sạch */
  INSERT [ungdung].[TrangThaiUngDung]([Ma],[LanThayDoi]) VALUES (1,100);

  -- Mat khau demo giu nguyen hash tu file goc: BeanFlow@123.
  INSERT [ungdung].[TaiKhoan]([Ma],[MaGianHang],[TenDangNhap],[Ten],[VaiTro],[MatKhauBam],[HoatDong],[PhienDangNhap]) VALUES
  (N'TK000',NULL,N'admin',N'Quản trị viên hệ thống',N'QUAN_TRI',N'a750fdcc3890fefeb11cd7b259c96ac9:83125325ec3a1cd12a047366064384a3a41938ec1a3bb4d5db94e8dddf752ad2dbdbd308d4c2c8b54924605d591d33badca07035d5070609782a18a2f8dba672',1,0),
  (N'TK001',N'GH001',N'quanly',N'Nguyễn Mộng Huyền',N'QUAN_LY',N'8a532be491aa09b4fc251285da60fb5b:b0d8cc8d4b7fa849e980c9713c0a53bb3d31916b8931a9fafa7e80ff68f9699723459e41bf72c3cac4bbd1ecd6e2268a95d511b369e7c237d0b7ca9906d5ef24',1,0),
  (N'TK002',N'GH001',N'thungan',N'Nguyễn Thị Thu Hồng',N'THU_NGAN',N'5c394644856ac9cfdbddd530f5673c2a:608c956a945b869befb3112692499f7d30a0665c8933e0b9bf5d304d008b5ed8f28682bf1f5c90d818b03030662110fb6acffe5d5a5da0bebdd43e682a3b5666',1,0),
  (N'TK003',N'GH001',N'phucvu',N'Trịnh Thị Mỹ Linh',N'PHUC_VU',N'99c07471d319f6061238f9ed805c8d7f:c3b7fcc62201715a6c3e5de773d7355ed4205102ee2db9e4843e767ae10036e562a15e042feb061a2fd20d42daf49795ffa382c23e304930f0fbe276d591eca6',1,0),
  (N'TK004',N'GH001',N'bep',N'Tổ bếp và pha chế',N'BEP',N'61a559194703595a45ded54e08705823:3bf4cb3d4f489d9baeeaf2c8bcf464d149ea0eb131671f517bad1781679a378716280af27efb8ed1abcd51e7333ecc04fae647b67e72f137f0091b67979ff756',1,0),
  (N'TK005',N'GH001',N'thukho',N'Trần Minh Khôi',N'THU_KHO',N'45ba59476e9f0a955e65e81e829897fa:09b041ac12184ab49fd58262afec70d4377882a2edc559c28045bc8a183414d66e789b67faf3cc3dc68d3570633d76b4120ae7f37d6ed806ecfdcbc4b16c1fc1',1,0),
  (N'TK006',N'GH001',N'ketoan',N'Phạm Ngọc Anh',N'KE_TOAN',N'e0a4334ffef08c3e31fccca475e28271:07148dc2f152a93e9074b1a7ccaaed31261c16e0f1331cb09e6d774467d7d21999f0e05ccaf8e4711412c6416197dedf224ddbbb0034dac108a82a3f1f809a28',1,0),
  (N'TK007',N'GH001',N'thungan2',N'Lê Minh Thư',N'THU_NGAN',N'5c394644856ac9cfdbddd530f5673c2a:608c956a945b869befb3112692499f7d30a0665c8933e0b9bf5d304d008b5ed8f28682bf1f5c90d818b03030662110fb6acffe5d5a5da0bebdd43e682a3b5666',1,0);

  INSERT [ungdung].[GianHang]([Ma],[MaTruyCap],[Ten],[LoaiGianHang],[MatKhauBam],[MaChuSoHuu],[HoatDong],[PhienDangNhap],[NgayTao]) VALUES
  (N'GH001',N'KAVORA',N'Kavora Coffee & Kitchen',N'QUAN_CA_PHE',N'241db25fde5136f52f68c779defd9e34:c0255de60be556dbab707e9778557bd26ce5f519e4a93d3a479a4fef35f28ef09a4d32163301ceccb94c283438561d0f56bf46dbc1973e15e70718e39e78371e',N'TK001',1,0,DATEADD(day,-90,SYSUTCDATETIME()));

  INSERT [ungdung].[DanhMuc]([Ma],[MaGianHang],[Ten]) VALUES
  (N'DM001',N'GH001',N'Cà phê'),(N'DM002',N'GH001',N'Trà trái cây'),
  (N'DM003',N'GH001',N'Trà sữa & Matcha'),(N'DM004',N'GH001',N'Đá xay'),
  (N'DM005',N'GH001',N'Nước ép & Soda'),(N'DM006',N'GH001',N'Bánh ngọt'),
  (N'DM007',N'GH001',N'Món ăn nhẹ'),(N'DM008',N'GH001',N'Món chính');

  -- 40 món có giá, mô tả và ảnh HTTPS để hiển thị dạng card.
  INSERT [ungdung].[MatHang]([Ma],[MaGianHang],[MaDanhMuc],[Ten],[DonGia],[MoTa],[DangBan],[HoatDong],[BieuTuong],[DuongDanAnh]) VALUES
  (N'SP001',N'GH001',N'DM001',N'Cà phê đen đá',29000,N'Vị cà phê rang đậm, hậu vị chocolate, phục vụ cùng đá viên.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP002',N'GH001',N'DM001',N'Cà phê sữa đá',32000,N'Cà phê phin phối sữa đặc cân bằng, vị đậm và béo.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP003',N'GH001',N'DM001',N'Bạc xỉu',35000,N'Nhiều sữa, ít cà phê, phù hợp khách thích vị ngọt dịu.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP004',N'GH001',N'DM001',N'Americano',39000,N'Espresso pha loãng với nước, hương thơm rõ và ít năng lượng.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP005',N'GH001',N'DM001',N'Espresso',35000,N'Một shot cà phê cô đặc, lớp crema mịn và hương rang nổi bật.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP006',N'GH001',N'DM001',N'Cappuccino',49000,N'Espresso, sữa nóng và bọt sữa theo tỷ lệ hài hòa.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP007',N'GH001',N'DM001',N'Latte',49000,N'Espresso dịu cùng sữa tươi đánh nóng và bọt sữa mỏng.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP008',N'GH001',N'DM001',N'Mocha',55000,N'Cà phê sữa hòa cùng cacao, vị ngọt đắng cân bằng.',1,1,N'coffee',N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
  (N'SP009',N'GH001',N'DM001',N'Cold brew cam',55000,N'Cà phê ủ lạnh kết hợp cam tươi, thơm nhẹ và dễ uống.',1,1,N'coffee',N'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&q=80'),
  (N'SP010',N'GH001',N'DM001',N'Cold brew sữa tươi',52000,N'Cà phê ủ lạnh hòa sữa tươi, hậu vị êm và ít chua.',1,1,N'coffee',N'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&q=80'),
  (N'SP011',N'GH001',N'DM002',N'Trà đào cam sả',45000,N'Trà đen, đào, cam tươi và sả; hương vị thanh mát.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP012',N'GH001',N'DM002',N'Trà vải hoa hồng',45000,N'Trà thơm kết hợp syrup vải, vị ngọt thanh và hương hoa nhẹ.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP013',N'GH001',N'DM002',N'Trà tắc mật ong',39000,N'Trà đen pha tắc tươi và mật ong, vị chua ngọt dễ chịu.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP014',N'GH001',N'DM002',N'Trà chanh nha đam',42000,N'Trà chanh thanh mát cùng nha đam giòn, dùng lạnh.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP015',N'GH001',N'DM002',N'Trà ô long sen',42000,N'Trà ô long thơm dịu, vị sen thanh và hậu ngọt tự nhiên.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP016',N'GH001',N'DM002',N'Trà hibiscus berry',49000,N'Trà hoa bụp giấm phối việt quất, sắc đỏ và vị chua thanh.',1,1,N'tea',N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  (N'SP017',N'GH001',N'DM003',N'Trà sữa truyền thống',42000,N'Trà đen đậm vị hòa sữa, công thức ít ngọt tiêu chuẩn.',1,1,N'tea',N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
  (N'SP018',N'GH001',N'DM003',N'Trà sữa trân châu đường đen',49000,N'Trà sữa, trân châu dẻo và sốt đường đen thơm caramel.',1,1,N'tea',N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
  (N'SP019',N'GH001',N'DM003',N'Matcha latte',52000,N'Matcha nguyên chất đánh cùng sữa tươi, vị trà rõ và béo dịu.',1,1,N'tea',N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
  (N'SP020',N'GH001',N'DM003',N'Matcha dâu',59000,N'Matcha sữa phân tầng với sốt dâu, vị chua ngọt cân bằng.',1,1,N'tea',N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
  (N'SP021',N'GH001',N'DM003',N'Chocolate latte',49000,N'Cacao đậm cùng sữa tươi, dùng nóng hoặc lạnh.',1,1,N'tea',N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
  (N'SP022',N'GH001',N'DM003',N'Sữa tươi trân châu đường đen',45000,N'Sữa tươi lạnh, trân châu và sốt đường đen nấu tại quán.',1,1,N'tea',N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
  (N'SP023',N'GH001',N'DM004',N'Cà phê đá xay',55000,N'Cà phê xay cùng sữa và đá, kết cấu mịn, vị đậm.',1,1,N'coffee',N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
  (N'SP024',N'GH001',N'DM004',N'Cookies & Cream',59000,N'Sữa đá xay cùng bánh cookie, vị béo và giòn nhẹ.',1,1,N'food',N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
  (N'SP025',N'GH001',N'DM004',N'Matcha đá xay',59000,N'Matcha và sữa tươi xay mịn cùng đá viên.',1,1,N'tea',N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
  (N'SP026',N'GH001',N'DM004',N'Việt quất yogurt',59000,N'Sữa chua xay cùng việt quất, vị chua dịu và mát lạnh.',1,1,N'tea',N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
  (N'SP027',N'GH001',N'DM005',N'Nước ép cam',45000,N'Cam tươi ép nguyên chất, không dùng hương liệu.',1,1,N'tea',N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
  (N'SP028',N'GH001',N'DM005',N'Nước ép dưa hấu',42000,N'Dưa hấu tươi ép lạnh, vị ngọt tự nhiên.',1,1,N'tea',N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
  (N'SP029',N'GH001',N'DM005',N'Soda chanh dây',45000,N'Chanh dây tươi, soda và đường, vị chua ngọt sảng khoái.',1,1,N'tea',N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
  (N'SP030',N'GH001',N'DM005',N'Soda việt quất',45000,N'Việt quất và soda lạnh, màu sắc tươi sáng.',1,1,N'tea',N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
  (N'SP031',N'GH001',N'DM006',N'Bánh croissant bơ',35000,N'Bánh sừng bò nướng trong ngày, vỏ giòn và ruột xốp.',1,1,N'food',N'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=900&q=80'),
  (N'SP032',N'GH001',N'DM006',N'Tiramisu',49000,N'Bánh mềm vị cà phê, lớp kem mascarpone béo nhẹ.',1,1,N'food',N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
  (N'SP033',N'GH001',N'DM006',N'Cheesecake chanh dây',52000,N'Phô mai mềm kết hợp sốt chanh dây chua thanh.',1,1,N'food',N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
  (N'SP034',N'GH001',N'DM006',N'Brownie chocolate',45000,N'Bánh chocolate ẩm, vị cacao đậm và ngọt vừa.',1,1,N'food',N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
  (N'SP035',N'GH001',N'DM007',N'Khoai tây chiên',45000,N'Khoai tây chiên vàng giòn, phục vụ cùng sốt nhà làm.',1,1,N'food',N'https://images.unsplash.com/photo-1573080496219-bb080dd4f877?auto=format&fit=crop&w=900&q=80'),
  (N'SP036',N'GH001',N'DM007',N'Gà viên sốt cay',55000,N'Gà viên chiên giòn áo sốt cay ngọt, phù hợp dùng chung.',1,1,N'food',N'https://images.unsplash.com/photo-1562967914-608f82629710?auto=format&fit=crop&w=900&q=80'),
  (N'SP037',N'GH001',N'DM007',N'Bánh mì bò trứng',49000,N'Bánh mì nóng kèm bò xào, trứng và rau củ.',1,1,N'food',N'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80'),
  (N'SP038',N'GH001',N'DM008',N'Mì Ý sốt bò bằm',79000,N'Mì Ý, sốt cà chua bò bằm và phô mai bào.',1,1,N'food',N'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80'),
  (N'SP039',N'GH001',N'DM008',N'Cơm gà teriyaki',75000,N'Cơm nóng, gà áp chảo sốt teriyaki và rau củ.',1,1,N'food',N'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=900&q=80'),
  (N'SP040',N'GH001',N'DM008',N'Cá hồi áp chảo',109000,N'Cá hồi áp chảo ăn cùng rau củ; số lượng phụ thuộc tồn kho.',1,1,N'food',N'https://images.unsplash.com/photo-1467003909585-2f8a72700288?auto=format&fit=crop&w=900&q=80');
  -- 40 nguyên liệu: có nhóm thiếu, vừa mức tối thiểu và dư tồn kho.
  INSERT [ungdung].[NguyenLieu]([Ma],[MaGianHang],[Ten],[DonVi],[TonKho],[TonToiThieu],[DonGia],[DuongDanAnh],[MoTa]) VALUES
  (N'NL001',N'GH001',N'Cà phê hạt rang',N'g',350,500,360,N'https://images.unsplash.com/photo-1447933601403-0c6688de566e?auto=format&fit=crop&w=900&q=80',N'Arabica và Robusta rang vừa; đang dưới mức tồn tối thiểu.'),
  (N'NL002',N'GH001',N'Sữa đặc',N'ml',5000,1000,55,N'https://images.unsplash.com/photo-1550583724-b2692b85b150?auto=format&fit=crop&w=900&q=80',N'Sữa đặc dùng cho cà phê và đồ uống.'),
  (N'NL003',N'GH001',N'Sữa tươi',N'ml',12000,3000,38,N'https://images.unsplash.com/photo-1550583724-b2692b85b150?auto=format&fit=crop&w=900&q=80',N'Sữa tươi tiệt trùng cho pha chế.'),
  (N'NL004',N'GH001',N'Đường cát',N'g',8000,2000,22,N'https://images.unsplash.com/photo-1581441363689-1f3c3c414635?auto=format&fit=crop&w=900&q=80',N'Đường tinh luyện dùng pha chế.'),
  (N'NL005',N'GH001',N'Đá viên',N'g',25000,5000,3,N'https://images.unsplash.com/photo-1499933374294-4584851497cc?auto=format&fit=crop&w=900&q=80',N'Đá sạch dùng cho đồ uống lạnh.'),
  (N'NL006',N'GH001',N'Syrup cam',N'ml',1000,400,95,N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80',N'Syrup cam dùng phối đồ uống.'),
  (N'NL007',N'GH001',N'Cam tươi',N'quả',10,15,9000,N'https://images.unsplash.com/photo-1547514701-42782101795e?auto=format&fit=crop&w=900&q=80',N'Cam mọng nước; đang cần nhập thêm.'),
  (N'NL008',N'GH001',N'Trà đen',N'g',1500,500,280,N'https://images.unsplash.com/photo-1594631252845-29fc4cc8cde9?auto=format&fit=crop&w=900&q=80',N'Trà nền cho trà trái cây và trà sữa.'),
  (N'NL009',N'GH001',N'Đào miếng',N'g',200,1000,120,N'https://images.unsplash.com/photo-1595743825637-cdafc8ad4173?auto=format&fit=crop&w=900&q=80',N'Đào ngâm cắt miếng; mức tồn thấp.'),
  (N'NL010',N'GH001',N'Sả tươi',N'g',500,300,35,N'https://images.unsplash.com/photo-1594971973117-051ceea8b9c7?auto=format&fit=crop&w=900&q=80',N'Sả tươi tạo hương cho trà.'),
  (N'NL011',N'GH001',N'Syrup vải',N'ml',350,500,110,N'https://images.unsplash.com/photo-1622597467836-f3285f2131b8?auto=format&fit=crop&w=900&q=80',N'Syrup vải; đang dưới mức tồn tối thiểu.'),
  (N'NL012',N'GH001',N'Tắc tươi',N'quả',40,30,2500,N'https://images.unsplash.com/photo-1590502593747-42a996133562?auto=format&fit=crop&w=900&q=80',N'Tắc tươi dùng pha trà và soda.'),
  (N'NL013',N'GH001',N'Mật ong',N'ml',2500,500,150,N'https://images.unsplash.com/photo-1587049352851-8d4e89133924?auto=format&fit=crop&w=900&q=80',N'Mật ong nguyên chất tạo vị ngọt dịu.'),
  (N'NL014',N'GH001',N'Nha đam',N'g',1800,500,65,N'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=900&q=80',N'Nha đam sơ chế dùng làm topping.'),
  (N'NL015',N'GH001',N'Trà ô long',N'g',600,600,320,N'https://images.unsplash.com/photo-1594631252845-29fc4cc8cde9?auto=format&fit=crop&w=900&q=80',N'Tồn kho đang đúng bằng mức tối thiểu.'),
  (N'NL016',N'GH001',N'Syrup hibiscus',N'ml',900,300,125,N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80',N'Cốt hoa bụp giấm cho trà trái cây.'),
  (N'NL017',N'GH001',N'Bột matcha',N'g',450,500,650,N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80',N'Matcha pha chế; mức tồn đang thấp.'),
  (N'NL018',N'GH001',N'Trân châu đen',N'g',4000,1000,75,N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80',N'Trân châu nấu mới mỗi ngày.'),
  (N'NL019',N'GH001',N'Bột cacao',N'g',2000,500,210,N'https://images.unsplash.com/photo-1511381939415-e44015466834?auto=format&fit=crop&w=900&q=80',N'Cacao nguyên chất cho đồ uống và bánh.'),
  (N'NL020',N'GH001',N'Bánh cookie',N'cái',24,10,6500,N'https://images.unsplash.com/photo-1499636136210-6f4ee915583e?auto=format&fit=crop&w=900&q=80',N'Cookie chocolate dùng cho món đá xay.'),
  (N'NL021',N'GH001',N'Sữa chua',N'hũ',30,12,7000,N'https://images.unsplash.com/photo-1488477181946-6428a0291777?auto=format&fit=crop&w=900&q=80',N'Sữa chua không đường dùng xay cùng trái cây.'),
  (N'NL022',N'GH001',N'Việt quất',N'g',500,600,190,N'https://images.unsplash.com/photo-1425934398893-310a009a77f9?auto=format&fit=crop&w=900&q=80',N'Việt quất đông lạnh; mức tồn thấp.'),
  (N'NL023',N'GH001',N'Chanh dây',N'quả',8,12,6500,N'https://images.unsplash.com/photo-1604495772376-9657f0035eb5?auto=format&fit=crop&w=900&q=80',N'Chanh dây chín dùng cho soda và bánh.'),
  (N'NL024',N'GH001',N'Bánh croissant',N'cái',2,8,17000,N'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=900&q=80',N'Bánh nướng trong ngày; chỉ còn hai phần.'),
  (N'NL025',N'GH001',N'Cốt bánh ngọt',N'phần',20,10,18000,N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80',N'Cốt bánh sơ chế cho quầy bánh.'),
  (N'NL026',N'GH001',N'Khoai tây',N'g',5000,1500,38,N'https://images.unsplash.com/photo-1518977676601-b53f82aba655?auto=format&fit=crop&w=900&q=80',N'Khoai tây đông lạnh cắt sợi.'),
  (N'NL027',N'GH001',N'Gà viên',N'g',3000,800,85,N'https://images.unsplash.com/photo-1562967914-608f82629710?auto=format&fit=crop&w=900&q=80',N'Gà viên sơ chế dùng cho món ăn nhẹ.'),
  (N'NL028',N'GH001',N'Thịt bò',N'g',800,1000,260,N'https://images.unsplash.com/photo-1602470520998-f4a52199a3d6?auto=format&fit=crop&w=900&q=80',N'Bò tươi dùng cho bánh mì và mì Ý; đang thiếu.'),
  (N'NL029',N'GH001',N'Mì Ý',N'g',2500,800,70,N'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80',N'Mì khô durum cho món chính.'),
  (N'NL030',N'GH001',N'Gạo',N'g',5000,1500,32,N'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=900&q=80',N'Gạo thơm dùng cho cơm phần.'),
  (N'NL031',N'GH001',N'Thịt gà',N'g',2500,800,125,N'https://images.unsplash.com/photo-1604503468506-a8da13d82791?auto=format&fit=crop&w=900&q=80',N'Ức gà sơ chế dùng cho món chính.'),
  (N'NL032',N'GH001',N'Cá hồi',N'g',100,1000,420,N'https://images.unsplash.com/photo-1467003909585-2f8a72700288?auto=format&fit=crop&w=900&q=80',N'Tồn dưới một khẩu phần; món cá hồi tạm hết.'),
  (N'NL033',N'GH001',N'Rau củ',N'g',4000,1000,45,N'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=900&q=80',N'Rau củ hỗn hợp dùng cho món mặn.'),
  (N'NL034',N'GH001',N'Phô mai',N'g',300,500,240,N'https://images.unsplash.com/photo-1486297678162-eb2a19b0a32d?auto=format&fit=crop&w=900&q=80',N'Phô mai dùng cho bánh và mì Ý; mức tồn thấp.'),
  (N'NL035',N'GH001',N'Trứng gà',N'quả',12,12,3500,N'https://images.unsplash.com/photo-1582722872445-44dc5f7e3c8f?auto=format&fit=crop&w=900&q=80',N'Tồn kho đang đúng bằng mức tối thiểu.'),
  (N'NL036',N'GH001',N'Bánh mì',N'ổ',20,8,6500,N'https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=900&q=80',N'Bánh mì nhỏ dùng cho món ăn nhẹ.'),
  (N'NL037',N'GH001',N'Soda',N'ml',6000,1500,18,N'https://images.unsplash.com/photo-1560508180-03f285f67ded?auto=format&fit=crop&w=900&q=80',N'Nước soda không đường.'),
  (N'NL038',N'GH001',N'Sốt dâu',N'ml',250,400,135,N'https://images.unsplash.com/photo-1464965911861-746a04b4bca6?auto=format&fit=crop&w=900&q=80',N'Sốt dâu cho matcha; mức tồn thấp.'),
  (N'NL039',N'GH001',N'Dưa hấu',N'g',4000,1000,28,N'https://images.unsplash.com/photo-1563114773-84221bd62daa?auto=format&fit=crop&w=900&q=80',N'Dưa hấu tươi cho nước ép.'),
  (N'NL040',N'GH001',N'Sốt cà chua',N'g',1200,500,75,N'https://images.unsplash.com/photo-1561136594-7f68413baa99?auto=format&fit=crop&w=900&q=80',N'Sốt cà chua nền cho mì Ý.');

  -- Định lượng liên kết toàn bộ 40 món với kho để tính số phần có thể bán.
  INSERT [ungdung].[DinhLuong]([Ma],[MaGianHang],[MaMatHang],[MaNguyenLieu],[SoLuong]) VALUES
  (N'DL001',N'GH001',N'SP001',N'NL001',20),(N'DL002',N'GH001',N'SP001',N'NL004',10),(N'DL003',N'GH001',N'SP001',N'NL005',150),
  (N'DL004',N'GH001',N'SP002',N'NL001',18),(N'DL005',N'GH001',N'SP002',N'NL002',30),(N'DL006',N'GH001',N'SP002',N'NL005',150),
  (N'DL007',N'GH001',N'SP003',N'NL001',10),(N'DL008',N'GH001',N'SP003',N'NL002',50),(N'DL009',N'GH001',N'SP003',N'NL003',80),(N'DL010',N'GH001',N'SP003',N'NL005',150),
  (N'DL011',N'GH001',N'SP004',N'NL001',18),(N'DL012',N'GH001',N'SP005',N'NL001',18),
  (N'DL013',N'GH001',N'SP006',N'NL001',18),(N'DL014',N'GH001',N'SP006',N'NL003',150),
  (N'DL015',N'GH001',N'SP007',N'NL001',18),(N'DL016',N'GH001',N'SP007',N'NL003',180),
  (N'DL017',N'GH001',N'SP008',N'NL001',18),(N'DL018',N'GH001',N'SP008',N'NL003',150),(N'DL019',N'GH001',N'SP008',N'NL019',15),
  (N'DL020',N'GH001',N'SP009',N'NL001',20),(N'DL021',N'GH001',N'SP009',N'NL007',1),
  (N'DL022',N'GH001',N'SP010',N'NL001',20),(N'DL023',N'GH001',N'SP010',N'NL003',100),
  (N'DL024',N'GH001',N'SP011',N'NL008',8),(N'DL025',N'GH001',N'SP011',N'NL009',50),(N'DL026',N'GH001',N'SP011',N'NL007',1),(N'DL027',N'GH001',N'SP011',N'NL010',10),
  (N'DL028',N'GH001',N'SP012',N'NL008',8),(N'DL029',N'GH001',N'SP012',N'NL011',20),(N'DL030',N'GH001',N'SP012',N'NL005',150),
  (N'DL031',N'GH001',N'SP013',N'NL008',8),(N'DL032',N'GH001',N'SP013',N'NL012',3),(N'DL033',N'GH001',N'SP013',N'NL013',20),
  (N'DL034',N'GH001',N'SP014',N'NL008',8),(N'DL035',N'GH001',N'SP014',N'NL012',2),(N'DL036',N'GH001',N'SP014',N'NL014',50),
  (N'DL037',N'GH001',N'SP015',N'NL015',8),(N'DL038',N'GH001',N'SP015',N'NL004',15),
  (N'DL039',N'GH001',N'SP016',N'NL016',20),(N'DL040',N'GH001',N'SP016',N'NL022',30),
  (N'DL041',N'GH001',N'SP017',N'NL008',8),(N'DL042',N'GH001',N'SP017',N'NL003',120),(N'DL043',N'GH001',N'SP017',N'NL004',20),
  (N'DL044',N'GH001',N'SP018',N'NL008',8),(N'DL045',N'GH001',N'SP018',N'NL003',100),(N'DL046',N'GH001',N'SP018',N'NL018',50),(N'DL047',N'GH001',N'SP018',N'NL004',20),
  (N'DL048',N'GH001',N'SP019',N'NL017',6),(N'DL049',N'GH001',N'SP019',N'NL003',180),(N'DL050',N'GH001',N'SP019',N'NL004',15),
  (N'DL051',N'GH001',N'SP020',N'NL017',6),(N'DL052',N'GH001',N'SP020',N'NL003',150),(N'DL053',N'GH001',N'SP020',N'NL038',30),
  (N'DL054',N'GH001',N'SP021',N'NL019',25),(N'DL055',N'GH001',N'SP021',N'NL003',180),(N'DL056',N'GH001',N'SP021',N'NL004',15),
  (N'DL057',N'GH001',N'SP022',N'NL003',200),(N'DL058',N'GH001',N'SP022',N'NL018',60),(N'DL059',N'GH001',N'SP022',N'NL004',20),
  (N'DL060',N'GH001',N'SP023',N'NL001',20),(N'DL061',N'GH001',N'SP023',N'NL002',30),(N'DL062',N'GH001',N'SP023',N'NL003',80),(N'DL063',N'GH001',N'SP023',N'NL005',200),
  (N'DL064',N'GH001',N'SP024',N'NL003',180),(N'DL065',N'GH001',N'SP024',N'NL020',3),(N'DL066',N'GH001',N'SP024',N'NL005',200),
  (N'DL067',N'GH001',N'SP025',N'NL017',8),(N'DL068',N'GH001',N'SP025',N'NL003',150),(N'DL069',N'GH001',N'SP025',N'NL005',200),
  (N'DL070',N'GH001',N'SP026',N'NL021',2),(N'DL071',N'GH001',N'SP026',N'NL022',50),(N'DL072',N'GH001',N'SP026',N'NL005',200),
  (N'DL073',N'GH001',N'SP027',N'NL007',3),(N'DL074',N'GH001',N'SP028',N'NL039',300),
  (N'DL075',N'GH001',N'SP029',N'NL023',2),(N'DL076',N'GH001',N'SP029',N'NL037',200),(N'DL077',N'GH001',N'SP029',N'NL004',20),
  (N'DL078',N'GH001',N'SP030',N'NL022',40),(N'DL079',N'GH001',N'SP030',N'NL037',200),(N'DL080',N'GH001',N'SP030',N'NL004',20),
  (N'DL081',N'GH001',N'SP031',N'NL024',1),
  (N'DL082',N'GH001',N'SP032',N'NL025',1),(N'DL083',N'GH001',N'SP032',N'NL001',5),(N'DL084',N'GH001',N'SP032',N'NL019',10),
  (N'DL085',N'GH001',N'SP033',N'NL025',1),(N'DL086',N'GH001',N'SP033',N'NL023',1),(N'DL087',N'GH001',N'SP033',N'NL034',30),
  (N'DL088',N'GH001',N'SP034',N'NL025',1),(N'DL089',N'GH001',N'SP034',N'NL019',30),
  (N'DL090',N'GH001',N'SP035',N'NL026',250),(N'DL091',N'GH001',N'SP036',N'NL027',220),
  (N'DL092',N'GH001',N'SP037',N'NL036',1),(N'DL093',N'GH001',N'SP037',N'NL028',80),(N'DL094',N'GH001',N'SP037',N'NL035',1),(N'DL095',N'GH001',N'SP037',N'NL033',50),
  (N'DL096',N'GH001',N'SP038',N'NL029',120),(N'DL097',N'GH001',N'SP038',N'NL028',100),(N'DL098',N'GH001',N'SP038',N'NL040',120),(N'DL099',N'GH001',N'SP038',N'NL034',15),
  (N'DL100',N'GH001',N'SP039',N'NL030',180),(N'DL101',N'GH001',N'SP039',N'NL031',180),(N'DL102',N'GH001',N'SP039',N'NL033',80),
  (N'DL103',N'GH001',N'SP040',N'NL032',180),(N'DL104',N'GH001',N'SP040',N'NL033',100);

  INSERT [ungdung].[Ban]([Ma],[MaGianHang],[Ten],[KhuVuc],[SucChua],[TrangThai],[HoatDong]) VALUES
  (N'B001',N'GH001',N'Bàn 01',N'Tầng trệt',4,N'TRONG',1),(N'B002',N'GH001',N'Bàn 02',N'Tầng trệt',4,N'TRONG',1),
  (N'B003',N'GH001',N'Bàn 03',N'Tầng trệt',2,N'DANG_PHUC_VU',1),(N'B004',N'GH001',N'Bàn 04',N'Tầng trệt',6,N'TRONG',1),
  (N'B005',N'GH001',N'Bàn 05',N'Tầng trệt',4,N'TRONG',1),(N'B006',N'GH001',N'Bàn 06',N'Tầng trệt',4,N'TRONG',1),
  (N'B007',N'GH001',N'Bàn 07',N'Tầng trệt',2,N'TRONG',1),(N'B008',N'GH001',N'Bàn 08',N'Tầng trệt',6,N'TRONG',1),
  (N'B009',N'GH001',N'Bàn 09',N'Tầng 1',4,N'TRONG',1),(N'B010',N'GH001',N'Bàn 10',N'Tầng 1',4,N'TRONG',1),
  (N'B011',N'GH001',N'Bàn 11',N'Tầng 1',6,N'DANG_PHUC_VU',1),(N'B012',N'GH001',N'Bàn 12',N'Tầng 1',4,N'TRONG',1),
  (N'B013',N'GH001',N'Bàn 13',N'Tầng 1',2,N'TRONG',1),(N'B014',N'GH001',N'Bàn 14',N'Tầng 1',4,N'TRONG',1),
  (N'B015',N'GH001',N'Bàn 15',N'Sân vườn',4,N'TRONG',1),(N'B016',N'GH001',N'Bàn 16',N'Sân vườn',6,N'TRONG',1),
  (N'B017',N'GH001',N'Bàn 17',N'Sân vườn',4,N'DANG_PHUC_VU',1),(N'B018',N'GH001',N'Bàn 18',N'Sân vườn',2,N'TRONG',1),
  (N'B019',N'GH001',N'Bàn 19',N'Sân vườn',4,N'TRONG',1),(N'B020',N'GH001',N'Bàn 20',N'Sân vườn',6,N'CHO_DON',1);

  INSERT [ungdung].[KhachHang]([Ma],[MaGianHang],[Ten],[SoDienThoai],[DiemTichLuy],[TongChiTieu],[HoatDong],[NgayTao]) VALUES
  (N'KH001',N'GH001',N'Nguyễn An',N'0901234001',65,650000,1,DATEADD(day,-80,SYSUTCDATETIME())),
  (N'KH002',N'GH001',N'Trần Bảo Châu',N'0901234002',42,420000,1,DATEADD(day,-72,SYSUTCDATETIME())),
  (N'KH003',N'GH001',N'Lê Minh Đức',N'0901234003',30,300000,1,DATEADD(day,-60,SYSUTCDATETIME())),
  (N'KH004',N'GH001',N'Phạm Gia Hân',N'0901234004',78,780000,1,DATEADD(day,-55,SYSUTCDATETIME())),
  (N'KH005',N'GH001',N'Võ Hoàng Khang',N'0901234005',22,220000,1,DATEADD(day,-42,SYSUTCDATETIME())),
  (N'KH006',N'GH001',N'Đỗ Ngọc Lan',N'0901234006',51,510000,1,DATEADD(day,-38,SYSUTCDATETIME())),
  (N'KH007',N'GH001',N'Bùi Tuấn Minh',N'0901234007',18,180000,1,DATEADD(day,-31,SYSUTCDATETIME())),
  (N'KH008',N'GH001',N'Huỳnh Thảo My',N'0901234008',92,920000,1,DATEADD(day,-24,SYSUTCDATETIME())),
  (N'KH009',N'GH001',N'Ngô Quốc Nam',N'0901234009',15,150000,1,DATEADD(day,-18,SYSUTCDATETIME())),
  (N'KH010',N'GH001',N'Đặng Kim Oanh',N'0901234010',34,340000,1,DATEADD(day,-12,SYSUTCDATETIME())),
  (N'KH011',N'GH001',N'Phan Nhật Quang',N'0901234011',20,200000,1,DATEADD(day,-8,SYSUTCDATETIME())),
  (N'KH012',N'GH001',N'Tạ Thu Trang',N'0901234012',10,100000,1,DATEADD(day,-4,SYSUTCDATETIME()));

  -- 12 đơn đã thanh toán tạo số liệu biểu đồ doanh thu bảy ngày gần nhất.
  INSERT [ungdung].[DonGoiMon]([Ma],[MaGianHang],[MaBan],[TenBan],[MaTaiKhoan],[TrangThai],[PhienBan],[NgayTao]) VALUES
  (N'DH000001',N'GH001',N'B001',N'Bàn 01',N'TK002',N'DA_THANH_TOAN',4,DATEADD(day,-6,SYSUTCDATETIME())),
  (N'DH000002',N'GH001',N'B004',N'Bàn 04',N'TK003',N'DA_THANH_TOAN',5,DATEADD(day,-6,SYSUTCDATETIME())),
  (N'DH000003',N'GH001',N'B006',N'Bàn 06',N'TK002',N'DA_THANH_TOAN',5,DATEADD(day,-5,SYSUTCDATETIME())),
  (N'DH000004',N'GH001',N'B009',N'Bàn 09',N'TK003',N'DA_THANH_TOAN',6,DATEADD(day,-5,SYSUTCDATETIME())),
  (N'DH000005',N'GH001',N'B012',N'Bàn 12',N'TK002',N'DA_THANH_TOAN',5,DATEADD(day,-4,SYSUTCDATETIME())),
  (N'DH000006',N'GH001',N'B015',N'Bàn 15',N'TK003',N'DA_THANH_TOAN',4,DATEADD(day,-4,SYSUTCDATETIME())),
  (N'DH000007',N'GH001',N'B002',N'Bàn 02',N'TK002',N'DA_THANH_TOAN',5,DATEADD(day,-3,SYSUTCDATETIME())),
  (N'DH000008',N'GH001',N'B007',N'Bàn 07',N'TK003',N'DA_THANH_TOAN',5,DATEADD(day,-3,SYSUTCDATETIME())),
  (N'DH000009',N'GH001',N'B010',N'Bàn 10',N'TK002',N'DA_THANH_TOAN',6,DATEADD(day,-2,SYSUTCDATETIME())),
  (N'DH000010',N'GH001',N'B014',N'Bàn 14',N'TK003',N'DA_THANH_TOAN',5,DATEADD(day,-2,SYSUTCDATETIME())),
  (N'DH000011',N'GH001',N'B018',N'Bàn 18',N'TK002',N'DA_THANH_TOAN',5,DATEADD(day,-1,SYSUTCDATETIME())),
  (N'DH000012',N'GH001',N'B019',N'Bàn 19',N'TK003',N'DA_THANH_TOAN',5,DATEADD(hour,-8,SYSUTCDATETIME())),
  (N'DH000013',N'GH001',N'B003',N'Bàn 03',N'TK003',N'DANG_MO',2,DATEADD(minute,-18,SYSUTCDATETIME())),
  (N'DH000014',N'GH001',N'B011',N'Bàn 11',N'TK002',N'DANG_MO',3,DATEADD(minute,-12,SYSUTCDATETIME())),
  (N'DH000015',N'GH001',N'B017',N'Bàn 17',N'TK003',N'DANG_MO',3,DATEADD(minute,-7,SYSUTCDATETIME()));

  INSERT [ungdung].[ChiTietDonGoiMon]([Ma],[MaGianHang],[MaDonGoiMon],[MaMatHang],[Ten],[DonGia],[SoLuong],[GhiChu],[TrangThai]) VALUES
  (N'CTD000025',N'GH001',N'DH000013',N'SP002',N'Cà phê sữa đá',32000,2,N'Một ly ít đá',N'CHO_CHE_BIEN'),
  (N'CTD000026',N'GH001',N'DH000013',N'SP031',N'Bánh croissant bơ',35000,1,N'',N'CHO_CHE_BIEN'),
  (N'CTD000027',N'GH001',N'DH000014',N'SP011',N'Trà đào cam sả',45000,2,N'Ít ngọt',N'DANG_CHE_BIEN'),
  (N'CTD000028',N'GH001',N'DH000015',N'SP039',N'Cơm gà teriyaki',75000,1,N'Không hành',N'CHO_PHUC_VU'),
  (N'CTD000029',N'GH001',N'DH000015',N'SP019',N'Matcha latte',52000,1,N'',N'CHO_PHUC_VU');

  INSERT [ungdung].[HoaDon]([Ma],[MaGianHang],[SoHoaDon],[MaDonGoiMon],[TenBan],[MaTaiKhoan],[MaKhachHang],[NgayTao],[TienHang],[TienGiam],[TongTien],[PhuongThuc],[TienNhan],[TienThua]) VALUES
  (N'HD000001',N'GH001',N'HD000001',N'DH000001',N'Bàn 01',N'TK002',N'KH001',DATEADD(day,-6,SYSUTCDATETIME()),64000,0,64000,N'TIEN_MAT',100000,36000),
  (N'HD000002',N'GH001',N'HD000002',N'DH000002',N'Bàn 04',N'TK002',N'KH002',DATEADD(day,-6,SYSUTCDATETIME()),80000,0,80000,N'CHUYEN_KHOAN',80000,0),
  (N'HD000003',N'GH001',N'HD000003',N'DH000003',N'Bàn 06',N'TK007',N'KH003',DATEADD(day,-5,SYSUTCDATETIME()),124000,4000,120000,N'TIEN_MAT',150000,30000),
  (N'HD000004',N'GH001',N'HD000004',N'DH000004',N'Bàn 09',N'TK002',N'KH004',DATEADD(day,-5,SYSUTCDATETIME()),133000,0,133000,N'CHUYEN_KHOAN',133000,0),
  (N'HD000005',N'GH001',N'HD000005',N'DH000005',N'Bàn 12',N'TK007',N'KH005',DATEADD(day,-4,SYSUTCDATETIME()),195000,15000,180000,N'TIEN_MAT',200000,20000),
  (N'HD000006',N'GH001',N'HD000006',N'DH000006',N'Bàn 15',N'TK002',NULL,DATEADD(day,-4,SYSUTCDATETIME()),74000,0,74000,N'TIEN_MAT',100000,26000),
  (N'HD000007',N'GH001',N'HD000007',N'DH000007',N'Bàn 02',N'TK002',N'KH006',DATEADD(day,-3,SYSUTCDATETIME()),150000,0,150000,N'CHUYEN_KHOAN',150000,0),
  (N'HD000008',N'GH001',N'HD000008',N'DH000008',N'Bàn 07',N'TK007',N'KH008',DATEADD(day,-3,SYSUTCDATETIME()),151000,0,151000,N'CHUYEN_KHOAN',151000,0),
  (N'HD000009',N'GH001',N'HD000009',N'DH000009',N'Bàn 10',N'TK002',N'KH009',DATEADD(day,-2,SYSUTCDATETIME()),203000,3000,200000,N'TIEN_MAT',200000,0),
  (N'HD000010',N'GH001',N'HD000010',N'DH000010',N'Bàn 14',N'TK007',N'KH010',DATEADD(day,-2,SYSUTCDATETIME()),155000,0,155000,N'TIEN_MAT',200000,45000),
  (N'HD000011',N'GH001',N'HD000011',N'DH000011',N'Bàn 18',N'TK002',N'KH011',DATEADD(day,-1,SYSUTCDATETIME()),94000,0,94000,N'CHUYEN_KHOAN',94000,0),
  (N'HD000012',N'GH001',N'HD000012',N'DH000012',N'Bàn 19',N'TK007',N'KH012',DATEADD(hour,-8,SYSUTCDATETIME()),162000,2000,160000,N'TIEN_MAT',200000,40000);

  INSERT [ungdung].[ChiTietHoaDon]([Ma],[MaGianHang],[MaHoaDon],[MaMatHang],[Ten],[DonGia],[SoLuong],[GhiChu],[TrangThai]) VALUES
  (N'HD000001:CT001',N'GH001',N'HD000001',N'SP002',N'Cà phê sữa đá',32000,2,N'',N'DA_PHUC_VU'),
  (N'HD000002:CT001',N'GH001',N'HD000002',N'SP011',N'Trà đào cam sả',45000,1,N'',N'DA_PHUC_VU'),
  (N'HD000002:CT002',N'GH001',N'HD000002',N'SP031',N'Bánh croissant bơ',35000,1,N'',N'DA_PHUC_VU'),
  (N'HD000003:CT001',N'GH001',N'HD000003',N'SP038',N'Mì Ý sốt bò bằm',79000,1,N'',N'DA_PHUC_VU'),
  (N'HD000003:CT002',N'GH001',N'HD000003',N'SP027',N'Nước ép cam',45000,1,N'',N'DA_PHUC_VU'),
  (N'HD000004:CT001',N'GH001',N'HD000004',N'SP017',N'Trà sữa truyền thống',42000,2,N'',N'DA_PHUC_VU'),
  (N'HD000004:CT002',N'GH001',N'HD000004',N'SP018',N'Trà sữa trân châu đường đen',49000,1,N'',N'DA_PHUC_VU'),
  (N'HD000005:CT001',N'GH001',N'HD000005',N'SP039',N'Cơm gà teriyaki',75000,2,N'',N'DA_PHUC_VU'),
  (N'HD000005:CT002',N'GH001',N'HD000005',N'SP029',N'Soda chanh dây',45000,1,N'',N'DA_PHUC_VU'),
  (N'HD000006:CT001',N'GH001',N'HD000006',N'SP001',N'Cà phê đen đá',29000,1,N'',N'DA_PHUC_VU'),
  (N'HD000006:CT002',N'GH001',N'HD000006',N'SP035',N'Khoai tây chiên',45000,1,N'',N'DA_PHUC_VU'),
  (N'HD000007:CT001',N'GH001',N'HD000007',N'SP006',N'Cappuccino',49000,2,N'',N'DA_PHUC_VU'),
  (N'HD000007:CT002',N'GH001',N'HD000007',N'SP033',N'Cheesecake chanh dây',52000,1,N'',N'DA_PHUC_VU'),
  (N'HD000008:CT001',N'GH001',N'HD000008',N'SP040',N'Cá hồi áp chảo',109000,1,N'',N'DA_PHUC_VU'),
  (N'HD000008:CT002',N'GH001',N'HD000008',N'SP015',N'Trà ô long sen',42000,1,N'',N'DA_PHUC_VU'),
  (N'HD000009:CT001',N'GH001',N'HD000009',N'SP003',N'Bạc xỉu',35000,3,N'',N'DA_PHUC_VU'),
  (N'HD000009:CT002',N'GH001',N'HD000009',N'SP032',N'Tiramisu',49000,2,N'',N'DA_PHUC_VU'),
  (N'HD000010:CT001',N'GH001',N'HD000010',N'SP023',N'Cà phê đá xay',55000,2,N'',N'DA_PHUC_VU'),
  (N'HD000010:CT002',N'GH001',N'HD000010',N'SP034',N'Brownie chocolate',45000,1,N'',N'DA_PHUC_VU'),
  (N'HD000011:CT001',N'GH001',N'HD000011',N'SP019',N'Matcha latte',52000,1,N'',N'DA_PHUC_VU'),
  (N'HD000011:CT002',N'GH001',N'HD000011',N'SP028',N'Nước ép dưa hấu',42000,1,N'',N'DA_PHUC_VU'),
  (N'HD000012:CT001',N'GH001',N'HD000012',N'SP037',N'Bánh mì bò trứng',49000,2,N'',N'DA_PHUC_VU'),
  (N'HD000012:CT002',N'GH001',N'HD000012',N'SP002',N'Cà phê sữa đá',32000,2,N'',N'DA_PHUC_VU');

  INSERT [ungdung].[PhieuKho]([Ma],[MaGianHang],[Loai],[SoChungTu],[GhiChu],[MaTaiKhoan],[NgayTao]) VALUES
  (N'PK000001',N'GH001',N'NHAP_KHO',N'NK000001',N'Nhập bổ sung nguyên liệu đầu tuần',N'TK005',DATEADD(day,-5,SYSUTCDATETIME())),
  (N'PK000002',N'GH001',N'KIEM_KE',N'KK000001',N'Kiểm kê cuối ca và ghi nhận hao hụt',N'TK005',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'PK000003',N'GH001',N'NHAP_KHO',N'NK000002',N'Nhập sữa tươi phục vụ cuối tuần',N'TK005',DATEADD(day,-1,SYSUTCDATETIME()));

  INSERT [ungdung].[ChiTietPhieuKho]([Ma],[MaGianHang],[MaPhieuKho],[MaNguyenLieu],[TonTruoc],[SoLuongThayDoi],[TonSau]) VALUES
  (N'CTPK001',N'GH001',N'PK000001',N'NL001',100,250,350),(N'CTPK002',N'GH001',N'PK000001',N'NL009',100,100,200),
  (N'CTPK003',N'GH001',N'PK000002',N'NL024',5,-3,2),(N'CTPK004',N'GH001',N'PK000002',N'NL032',400,-300,100),
  (N'CTPK005',N'GH001',N'PK000003',N'NL003',9000,3000,12000);

  INSERT [ungdung].[BienDongKho]([Ma],[MaGianHang],[MaNguyenLieu],[SoLuongThayDoi],[LyDo],[MaTaiKhoan],[NgayTao]) VALUES
  (N'BDK001',N'GH001',N'NL001',250,N'Phiếu NK000001',N'TK005',DATEADD(day,-5,SYSUTCDATETIME())),
  (N'BDK002',N'GH001',N'NL009',100,N'Phiếu NK000001',N'TK005',DATEADD(day,-5,SYSUTCDATETIME())),
  (N'BDK003',N'GH001',N'NL024',-3,N'Kiểm kê KK000001',N'TK005',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'BDK004',N'GH001',N'NL032',-300,N'Kiểm kê KK000001',N'TK005',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'BDK005',N'GH001',N'NL003',3000,N'Phiếu NK000002',N'TK005',DATEADD(day,-1,SYSUTCDATETIME()));

  -- Sổ quỹ chỉ thêm khoản thủ công; doanh thu được lấy trực tiếp từ hóa đơn.
  INSERT [ungdung].[SoQuy]([Ma],[MaGianHang],[Loai],[DanhMucThuChi],[SoTien],[PhuongThuc],[GhiChu],[MaTaiKhoan],[NgayTao]) VALUES
  (N'SQ001',N'GH001',N'CHI',N'Mua nguyên liệu',850000,N'CHUYEN_KHOAN',N'Nhập nguyên liệu đầu tuần',N'TK006',DATEADD(day,-5,SYSUTCDATETIME())),
  (N'SQ002',N'GH001',N'CHI',N'Vận chuyển',120000,N'TIEN_MAT',N'Phí giao nguyên liệu',N'TK006',DATEADD(day,-4,SYSUTCDATETIME())),
  (N'SQ003',N'GH001',N'CHI',N'Điện nước',650000,N'CHUYEN_KHOAN',N'Tạm ứng chi phí điện nước',N'TK006',DATEADD(day,-3,SYSUTCDATETIME())),
  (N'SQ004',N'GH001',N'CHI',N'Vật tư',180000,N'TIEN_MAT',N'Mua ly giấy và túi mang đi',N'TK006',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'SQ005',N'GH001',N'CHI',N'Mua nguyên liệu',420000,N'CHUYEN_KHOAN',N'Nhập sữa tươi cuối tuần',N'TK006',DATEADD(day,-1,SYSUTCDATETIME()));

  INSERT [ungdung].[NhatKy]([Ma],[MaGianHang],[MaTaiKhoan],[ThaoTac],[MaDoiTuong],[LyDo],[NgayTao]) VALUES
  (N'NKY001',N'GH001',N'TK001',N'catalog.save',N'SP040',N'Cập nhật thực đơn mẫu',DATEADD(day,-7,SYSUTCDATETIME())),
  (N'NKY002',N'GH001',N'TK005',N'stock.document',N'PK000001',N'Nhập kho đầu tuần',DATEADD(day,-5,SYSUTCDATETIME())),
  (N'NKY003',N'GH001',N'TK002',N'order.pay',N'HD000009',N'Thanh toán hóa đơn',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'NKY004',N'GH001',N'TK006',N'cashbook.add',N'SQ004',N'Ghi nhận chi phí vật tư',DATEADD(day,-2,SYSUTCDATETIME())),
  (N'NKY005',N'GH001',N'TK003',N'order.create',N'DH000015',N'Mở order tại bàn 17',DATEADD(minute,-7,SYSUTCDATETIME()));

  -- Sự kiện chờ giúp backend đẩy trạng thái bàn/order sang Firebase ngay lần đầu.
  INSERT [ungdung].[HangDoiDongBo]([Ma],[MaGianHang],[LanThayDoi],[NgayTao],[DaDongBo]) VALUES
  (N'DB000001',N'GH001',100,SYSUTCDATETIME(),0);
  /* 4. View, trigger và stored procedure */
  EXEC sys.sp_executesql N'
CREATE OR ALTER VIEW [ungdung].[v_TonKhoTrangThai]
AS
SELECT [Ma], [MaGianHang], [Ten], [DonVi], [TonKho], [TonToiThieu], [DonGia],
  CASE
    WHEN [TonKho] < [TonToiThieu] THEN N''THIEU''
    WHEN [TonKho] = [TonToiThieu] THEN N''VUA_MUC''
    ELSE N''DU''
  END AS [TrangThaiTonKho],
  CASE WHEN [TonKho] < [TonToiThieu]
       THEN [TonToiThieu] - [TonKho] ELSE 0 END AS [SoLuongCanNhap]
FROM [ungdung].[NguyenLieu];';

  EXEC sys.sp_executesql N'
CREATE OR ALTER VIEW [ungdung].[v_MatHangKhaDung]
AS
SELECT m.[Ma], m.[MaGianHang], m.[Ten], m.[DonGia], m.[DangBan],
  CASE WHEN COUNT(d.[Ma]) = 0 THEN 0
       ELSE CONVERT(int, MIN(FLOOR(n.[TonKho] / d.[SoLuong]))) END AS [SoPhanCoTheBan],
  CASE WHEN COUNT(d.[Ma]) = 0 THEN N''CHUA_CO_CONG_THUC''
       WHEN MIN(FLOOR(n.[TonKho] / d.[SoLuong])) <= 0 THEN N''HET_MON''
       WHEN MIN(FLOOR(n.[TonKho] / d.[SoLuong])) <= 5 THEN N''SAP_HET''
       ELSE N''CON_MON'' END AS [TrangThaiPhucVu]
FROM [ungdung].[MatHang] m
LEFT JOIN [ungdung].[DinhLuong] d ON d.[MaMatHang] = m.[Ma]
LEFT JOIN [ungdung].[NguyenLieu] n ON n.[Ma] = d.[MaNguyenLieu]
GROUP BY m.[Ma], m.[MaGianHang], m.[Ten], m.[DonGia], m.[DangBan];';

  EXEC sys.sp_executesql N'
CREATE OR ALTER VIEW [ungdung].[v_TongHopHoaDon]
AS
SELECT h.[Ma], h.[MaGianHang], h.[SoHoaDon], h.[NgayTao], h.[TenBan],
  h.[TienHang], h.[TienGiam], h.[TongTien], h.[PhuongThuc],
  COUNT(c.[Ma]) AS [SoDongMon], COALESCE(SUM(c.[SoLuong]), 0) AS [TongSoLuong]
FROM [ungdung].[HoaDon] h
LEFT JOIN [ungdung].[ChiTietHoaDon] c ON c.[MaHoaDon] = h.[Ma]
GROUP BY h.[Ma], h.[MaGianHang], h.[SoHoaDon], h.[NgayTao], h.[TenBan],
  h.[TienHang], h.[TienGiam], h.[TongTien], h.[PhuongThuc];';

  -- Trigger chỉ kiểm tra tính nhất quán, không tự sửa số lượng để tránh trừ kho hai lần.
  EXEC sys.sp_executesql N'
CREATE OR ALTER TRIGGER [ungdung].[trg_MatHang_DungDanhMuc]
ON [ungdung].[MatHang]
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN [ungdung].[DanhMuc] d ON d.[Ma] = i.[MaDanhMuc]
    WHERE d.[MaGianHang] <> i.[MaGianHang]
  ) THROW 51010, N''Mặt hàng và danh mục phải thuộc cùng gian hàng.'', 1;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER TRIGGER [ungdung].[trg_DinhLuong_DungGianHang]
ON [ungdung].[DinhLuong]
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN [ungdung].[MatHang] m ON m.[Ma] = i.[MaMatHang]
    JOIN [ungdung].[NguyenLieu] n ON n.[Ma] = i.[MaNguyenLieu]
    WHERE m.[MaGianHang] <> i.[MaGianHang]
       OR n.[MaGianHang] <> i.[MaGianHang]
  ) THROW 51011, N''Món và nguyên liệu phải thuộc cùng gian hàng.'', 1;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER TRIGGER [ungdung].[trg_ChiTietDon_DungGianHang]
ON [ungdung].[ChiTietDonGoiMon]
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN [ungdung].[DonGoiMon] d ON d.[Ma] = i.[MaDonGoiMon]
    JOIN [ungdung].[MatHang] m ON m.[Ma] = i.[MaMatHang]
    WHERE d.[MaGianHang] <> i.[MaGianHang]
       OR m.[MaGianHang] <> i.[MaGianHang]
  ) THROW 51012, N''Chi tiết order không được lấy dữ liệu gian hàng khác.'', 1;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER TRIGGER [ungdung].[trg_ChiTietHoaDon_DungGianHang]
ON [ungdung].[ChiTietHoaDon]
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    JOIN [ungdung].[HoaDon] h ON h.[Ma] = i.[MaHoaDon]
    JOIN [ungdung].[MatHang] m ON m.[Ma] = i.[MaMatHang]
    WHERE h.[MaGianHang] <> i.[MaGianHang]
       OR m.[MaGianHang] <> i.[MaGianHang]
  ) THROW 51013, N''Chi tiết hóa đơn không được lấy dữ liệu gian hàng khác.'', 1;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER TRIGGER [ungdung].[trg_GianHang_DungChuSoHuu]
ON [ungdung].[GianHang]
AFTER INSERT, UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  IF EXISTS (
    SELECT 1 FROM inserted i
    LEFT JOIN [ungdung].[TaiKhoan] t ON t.[Ma] = i.[MaChuSoHuu]
    WHERE t.[Ma] IS NULL OR t.[VaiTro] <> N''QUAN_LY''
       OR t.[MaGianHang] <> i.[Ma]
  ) THROW 51014, N''Chủ sở hữu phải là quản lý của chính gian hàng.'', 1;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER PROCEDURE [ungdung].[sp_BaoCaoDoanhThuGianHang]
  @MaGianHang nvarchar(100), @TuNgay date, @DenNgay date
AS
BEGIN
  SET NOCOUNT ON;
  IF @TuNgay IS NULL OR @DenNgay IS NULL OR @TuNgay > @DenNgay
    THROW 51020, N''Khoảng ngày báo cáo không hợp lệ.'', 1;

  SELECT CONVERT(date, [NgayTao]) AS [Ngay], COUNT(*) AS [SoHoaDon],
         SUM([TongTien]) AS [DoanhThu], SUM([TienGiam]) AS [TienGiam]
  FROM [ungdung].[HoaDon]
  WHERE [MaGianHang] = @MaGianHang
    AND [NgayTao] >= @TuNgay AND [NgayTao] < DATEADD(day, 1, @DenNgay)
  GROUP BY CONVERT(date, [NgayTao])
  ORDER BY [Ngay];

  SELECT TOP (10) c.[MaMatHang], c.[Ten], SUM(c.[SoLuong]) AS [SoLuongBan],
         SUM(c.[SoLuong] * c.[DonGia]) AS [ThanhTien]
  FROM [ungdung].[ChiTietHoaDon] c
  JOIN [ungdung].[HoaDon] h ON h.[Ma] = c.[MaHoaDon]
  WHERE h.[MaGianHang] = @MaGianHang
    AND h.[NgayTao] >= @TuNgay AND h.[NgayTao] < DATEADD(day, 1, @DenNgay)
  GROUP BY c.[MaMatHang], c.[Ten]
  ORDER BY [SoLuongBan] DESC, [ThanhTien] DESC;
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER PROCEDURE [ungdung].[sp_TonKhoCanNhap]
  @MaGianHang nvarchar(100)
AS
BEGIN
  SET NOCOUNT ON;
  SELECT [Ma], [Ten], [DonVi], [TonKho], [TonToiThieu], [SoLuongCanNhap]
  FROM [ungdung].[v_TonKhoTrangThai]
  WHERE [MaGianHang] = @MaGianHang AND [TrangThaiTonKho] IN (N''THIEU'',N''VUA_MUC'')
  ORDER BY [SoLuongCanNhap] DESC, [Ten];
END;';

  EXEC sys.sp_executesql N'
CREATE OR ALTER PROCEDURE [ungdung].[sp_TongQuanGianHang]
  @MaGianHang nvarchar(100)
AS
BEGIN
  SET NOCOUNT ON;
  SELECT
    (SELECT COUNT(*) FROM [ungdung].[Ban] WHERE [MaGianHang]=@MaGianHang AND [HoatDong]=1) AS [TongSoBan],
    (SELECT COUNT(*) FROM [ungdung].[Ban] WHERE [MaGianHang]=@MaGianHang AND [TrangThai]=N''DANG_PHUC_VU'') AS [BanDangPhucVu],
    (SELECT COUNT(*) FROM [ungdung].[DonGoiMon] WHERE [MaGianHang]=@MaGianHang AND [TrangThai]=N''DANG_MO'') AS [DonDangMo],
    (SELECT COUNT(*) FROM [ungdung].[v_TonKhoTrangThai] WHERE [MaGianHang]=@MaGianHang AND [TrangThaiTonKho]=N''THIEU'') AS [NguyenLieuThieu],
    (SELECT COALESCE(SUM([TongTien]),0) FROM [ungdung].[HoaDon]
      WHERE [MaGianHang]=@MaGianHang AND CONVERT(date,[NgayTao])=CONVERT(date,SYSUTCDATETIME())) AS [DoanhThuHomNay];
END;';

  COMMIT TRANSACTION;
END TRY
BEGIN CATCH
  IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
  THROW;
END CATCH;
GO


