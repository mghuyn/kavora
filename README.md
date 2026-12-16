# KAVORA

Ứng dụng quản lý quán cà phê — Flutter, Node.js, SQL Server, Firebase, SePay.

## 1. Database
Mở SQL Server. Nếu chạy lần đầu, mở `database/Kavora.sql` trong SSMS và nhấn F5.

## 2. Backend
Mở Terminal tại thư mục gốc project (sử dụng file `backend/.env` đã cấu hình cho máy chạy).

```powershell
cd backend
npm install
npm start
```

Kiểm tra: http://localhost:3000/health

## 3. Flutter
Mở máy ảo Android và mở Terminal khác tại thư mục gốc project.

```powershell
flutter pub get
flutter run
```

## 4. Tài khoản demo
- Mã gian hàng: `KAVORA`
- Mật khẩu gian hàng: `BeanFlow@123`
- Tài khoản nhân viên: `quanly`, `thungan`, `phucvu`, `bep`, `thukho`, `ketoan`.
- Mật khẩu nhân viên: `BeanFlow@123`

**Lưu ý:** `npm install` và `flutter pub get` chỉ cần khi chạy lần đầu hoặc thay đổi thư viện. Những lần sau chỉ cần `npm start` và `flutter run`. 
