# API KAVORA 1.4

Các API vận hành chuỗi trong tài liệu này chạy bằng dữ liệu RAM với `STORAGE=demo`, `DEMO_SAMPLE=true`. Từ bản 1.4, module nguồn nhận tiền/phiên QR/webhook SePay Live có thêm bảng SQL riêng; cần cấu hình và thử giao dịch thật theo README. Các module chuỗi khác vẫn chưa lưu SQL/Firebase.

## Đăng nhập và gọi thử từ PowerShell

Giữ terminal chạy `npm run dev`. Mở terminal thứ hai:

```powershell
$base = 'http://localhost:3000'
$shop = Invoke-RestMethod "$base/api/auth/shop" -Method Post -ContentType 'application/json' -Body (@{
  shopCode = 'KAVORA-DEMO'
  password = 'Kavora@123'
} | ConvertTo-Json)

$login = Invoke-RestMethod "$base/api/auth/login" -Method Post -ContentType 'application/json' -Body (@{
  shopToken = $shop.shopToken
  username = 'manager'
  password = 'Kavora@123'
} | ConvertTo-Json)

$headers = @{ Authorization = "Bearer $($login.token)" }
$data = Invoke-RestMethod "$base/api/operations" -Headers $headers
$data.branches | Format-Table
```

Ví dụ tạo phiếu điều chuyển:

```powershell
$headers['Idempotency-Key'] = [guid]::NewGuid().ToString()
$body = @{
  fromShopId = 'gian-hang'
  toShopId = 'kavora-garden'
  note = 'Bo sung ca phe cho Garden'
  lines = @(@{ sku = 'NL001'; quantity = 100 })
} | ConvertTo-Json -Depth 5

$transfer = Invoke-RestMethod "$base/api/operations/commands/transfer.create" `
  -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$transfer
```

Khi không nhận được phản hồi, gửi lại **cùng body và cùng Idempotency-Key**. Với thao tác mới, tạo key mới. Dùng key cũ cho nội dung khác trả 409. Không dùng một key cố định cho tất cả yêu cầu. Nhật ký này chỉ tồn tại trong RAM, không bảo đảm chống lặp qua lần khởi động lại backend demo.

## Quy ước

- Tất cả `/api/operations…` yêu cầu Bearer token nhân viên. Luồng shop-token chỉ để đăng nhập, không được dùng làm user-token.
- Mọi POST `/api/operations/commands/:command` yêu cầu `Idempotency-Key` gồm 16–100 ký tự chữ, số, `_`, `-`. UUID phù hợp.
- Tiền là số nguyên VND. Số lượng kho cho phép tối đa ba chữ số thập phân, theo đơn vị nguyên liệu. Không tự quy đổi g ↔ kg.
- Mã hiển thị: `DC000001`, `CA000001`, `VC000001`, `GH000001`, `YC000001`. Trường `id` là khóa nội bộ, không dùng làm mã hiển thị.
- Sửa trạng thái phiếu chuyển, giao hàng và job phải gửi `version` hiện tại. Bản cũ trả 409 để tránh ghi đè thao tác người khác.
- 401: phiên không hợp lệ; 403: thiếu quyền; 404: không tồn tại trong phạm vi; 409: trùng/xung đột nghiệp vụ; 422: dữ liệu không hợp lệ; 503: module chưa hỗ trợ cấu hình đang chạy.
- Kho chuỗi, công thức, ca làm và đối soát chạy trong transaction của MemoryStore. Một bước thất bại không lưu nửa phiếu.

## Các tuyến đọc

| Method / đường dẫn | Nội dung |
| --- | --- |
| GET `/health` | Chế độ lưu trữ và realtime |
| GET `/api/bootstrap` | Dữ liệu POS theo gian hàng; thêm `operationsDemo`, `vouchers` khả dụng |
| GET `/api/operations` | Chi nhánh, quyền, kho, phiếu, công thức, thành viên, ca, giao hàng, job đã lọc theo tài khoản |
| GET `/api/operations/payroll?month=2026-10` | Lương dự kiến từ ca đã duyệt; cần quản lý |
| GET `/api/operations/analytics?from=2026-10-01&to=2026-10-31` | Doanh thu/món bán chạy theo các chi nhánh được cấp |
| GET `/api/operations/caller?phone=0901000001` | Tra cứu khách và 10 hóa đơn gần nhất trong phạm vi; chưa kết nối tổng đài |
| GET `/api/integrations` | Kết nối đối tác, phiên QR và nhật ký thông báo; cần quản lý |
| GET `/api/payment-source` | Nguồn nhận tiền của gian hàng; cần quyền quản lý; không trả khóa webhook |
| GET `/api/payments/order/:orderId/current` | Phiên QR đang mở của một order; cần quyền thanh toán |

`POST /api/payment-source` lưu mã ngân hàng, số tài khoản, tên chủ tài khoản, kiểu xác thực, khóa webhook và mật khẩu xác nhận. Khóa được mã hóa bằng `PAYMENT_ENCRYPTION_KEY` trước khi lưu SQL. `POST /api/payments` tạo phiên QR theo số tiền order, cần `Idempotency-Key`; `POST /webhooks/sepay/:shopId` nhận webhook Live có HMAC/API Key và không dùng Bearer token. Chỉ webhook khớp tài khoản, nội dung, số tiền, thời hạn mới tạo hóa đơn. Không gửi giao dịch thật vào `POST /webhooks/sepay-test`.

## Tuyến đối tác gắn vào nghiệp vụ

Các tuyến sau chỉ hoạt động với `STORAGE=demo`, người dùng đã đăng nhập và chi nhánh chủ quản khớp `INTEGRATION_SHOP_ID`. Không đặt token, API key hoặc service account trong ứng dụng Flutter.

| Method / đường dẫn | Quyền và kết quả |
| --- | --- |
| POST `/api/operations/deliveries/:id/estimate` body `{}` | Quyền order; lấy đơn giao của đúng gian hàng, gọi AhaMove v3 **STG** để báo cước. Không đặt tài xế, không cộng bill. Cần `AHAMOVE_STAGING_TOKEN`, `AHAMOVE_SERVICE_ID` và địa chỉ lấy hàng. |
| POST `/api/operations/analytics/export` body `{"from":"2026-10-01","to":"2026-10-07"}` | Quyền report; tính lại số liệu trên server trong phạm vi được cấp rồi ghi một dòng vào BigQuery `tabledata.insertAll`. Cần service account và bảng tạo sẵn. Không tin số doanh thu do Flutter gửi. |

`GET /api/operations` trả thêm `connectors.ahamove` và `connectors.bigquery`: chỉ báo các biến cần thiết đã được khai báo cho gian hàng hiện tại, **không xác nhận khóa đối tác còn hiệu lực**. Hai tuyến có giới hạn 10 yêu cầu/phút/IP. Kiểm thử tự động dùng mock HTTP, chưa xác nhận tài khoản đối tác thật.

Ngày báo cáo dùng múi giờ Việt Nam. Số liệu món bán chạy là trước giảm giá; tổng doanh thu hóa đơn là sau giảm giá. Chưa có giá vốn chốt theo thời điểm nên không công bố lãi/lỗ thực tế.

## POST `/api/operations/commands/:command`

Các mã trong ví dụ thuộc dữ liệu dựng sẵn. Với phiếu mới, dùng ID/version trả về từ server.

| command | Body mẫu | Điều kiện |
| --- | --- | --- |
| `grant.save` | `{"userId":"garden-manager","role":"regional","shopIds":["gian-hang","kavora-garden"]}` | Chỉ chủ chuỗi; role `regional`, `branch`, `employee`; không cấp admin hệ thống |
| `transfer.create` | `{"fromShopId":"gian-hang","toShopId":"kavora-garden","note":"Bổ sung","lines":[{"sku":"NL001","quantity":100}]}` | Quyền kho ở cả nguồn/đích, 1–40 dòng; liên kết hàng và đơn vị phải khớp |
| `transfer.dispatch` | `{"id":"<id>","version":1}` | Phiếu đang soạn; trừ nguồn; không vượt phần tồn chưa giữ cho order |
| `transfer.receive` | `{"id":"<id>","version":2}` | Phiếu đã xuất; cộng đích đúng một lần |
| `transfer.cancel` | `{"id":"<id>","version":2,"reason":"Không giao nữa"}` | Chưa nhận; nếu đã xuất thì hoàn lại nguồn |
| `recipe.publish` | `{"productId":"p1","shopIds":["gian-hang","kavora-garden"]}` | Quyền thực đơn ở tất cả chi nhánh; danh mục đã có liên kết chung |
| `member.create` | `{"name":"Khách mới","phone":"0901112233"}` | Quyền order; số điện thoại không trùng trong chuỗi; không tự gộp hồ sơ đã có lịch sử riêng |
| `member.update` | `{"id":"member-1","name":"Minh Anh","phone":"0901000001"}` | Sửa tên/số điện thoại ở hồ sơ liên kết toàn chuỗi |
| `member.redeem` | `{"memberId":"member-1","points":50}` | Quyền thanh toán; đổi 50 hoặc 100 điểm; tạo voucher 5.000 hoặc 10.000đ |
| `staff.assign` | `{"userId":"u3","shopIds":["gian-hang","kavora-garden"]}` | Quản lý có quyền tại các chi nhánh; chỉ cấp nơi chấm công, không cấp quyền dữ liệu quán khác |
| `staff.rate` | `{"userId":"u3","hourlyRate":35000}` | Quản lý; chỉ ảnh hưởng ca mở sau đó |
| `shift.in` | `{"shopId":"gian-hang"}` | Chấm ca của chính mình, có nơi làm việc được cấp, không có ca mở |
| `shift.out` | `{"id":"<id>","breakMinutes":30}` | Chỉ chính nhân viên; thời gian nghỉ không vượt thời gian ca |
| `shift.approve` | `{"id":"<id>"}` | Quản lý chi nhánh ca làm; không tự duyệt ca |
| `delivery.import` | Xem mẫu bên dưới | Nhận đơn mô phỏng vào POS/bếp; chống lặp `provider + externalId + shopId` |
| `delivery.dispatch` | `{"id":"<id>","version":1,"carrier":"ahamove_demo","distanceKm":3}` | Tất cả món đã sẵn sàng/đã phục vụ; carrier `ahamove_demo` hoặc `lalamove_demo` |
| `delivery.advance` | `{"id":"<id>","version":2}` | Có tài xế → đang giao → đã giao. Giao xong không tự thu tiền |
| `job.enqueue` | `{"kind":"einvoice","provider":"vnpt_demo","invoiceId":"demo-invoice-1"}` | Quản lý, hóa đơn đã chốt, job trùng trả lại job hiện có |
| `job.process` | `{"id":"<id>","version":1,"scenario":"failure"}` | `success`/`failure`; job đã hoàn tất không chạy lần nữa |
| `edge.order` | `{"tableId":"t4","items":[{"productId":"p1","quantity":1,"expectedPrice":32000}]}` | Giá phải khớp giá hiện tại, bàn trống và kho đủ; lấy giá chính xác từ bootstrap |

`recipe.publish` sao chép toàn bộ định lượng của món nguồn thành một phiên bản. Không sao chép giá bán/ảnh/tên. Món mới tạo riêng ở hai quán chưa tự thành một món chung; không ghép chỉ vì vô tình cùng mã SP.

Mẫu nhận đơn giao hàng:

```json
{
  "provider": "grabfood_demo",
  "externalId": "TEST-GRAB-001",
  "customerName": "Minh Anh",
  "phone": "0901000001",
  "address": "25 Nguyễn Văn Cừ, TP.HCM",
  "items": [{ "productId": "p1", "quantity": 1 }]
}
```

Nguồn còn có `shopeefood_demo`, `phone_demo`. Cùng mã nguồn nhưng khác nội dung trả 409; không sửa lặng lẽ đơn đã vào bếp. Món và giá lấy từ danh mục server, không tin số tiền do nguồn gửi.

Các job thử:

| kind | provider |
| --- | --- |
| `cloud_print` | `cloud_printer_demo` |
| `einvoice` | `viettel_demo`, `vnpt_demo`, `minvoice_demo` |
| `customer_message` | `zns_demo`, `zalo_mini_demo` |
| `warehouse_export` | `bigquery_demo`, `redshift_demo` |

Job chỉ mô phỏng, không gọi API hãng. Kết quả có `mode: demo`, mã `DEMO-YC…`, thông báo rõ không phải hóa đơn thuế/tin Zalo/lệnh in thật.

## Thanh toán, voucher và ví thử

POST `/api/payments` yêu cầu Idempotency-Key, body:

```json
{
  "orderId": "<order-id>",
  "version": 4,
  "customerId": "cst001",
  "discount": 0,
  "discountReason": "",
  "voucherCode": "VC000001",
  "gateway": "momo_demo"
}
```

`voucherCode`/`customerId` có thể bỏ qua. Giá trị đơn và số tiền được server tính. `gateway`: `qr`, `momo_demo`, `zalopay_demo`, `vnpay_demo`, `casso_demo`. Bốn giá trị `_demo` chỉ mô phỏng chung một luồng thanh toán, không phải adapter sandbox của từng hãng. Trong `sepay_test` chỉ dùng `qr`.

| Tuyến | Công dụng |
| --- | --- |
| GET `/api/payments/order/:orderId/current` | Mở lại phiên hiện có |
| GET `/api/payments/:id` | Trạng thái/nhật ký; có invoice sau khi đã thanh toán |
| POST `/api/payments/:id/cancel`, body `{}` | Hủy phiên chưa thanh toán và giải phóng giữ voucher |
| POST `/api/payments/:id/simulate` | Body `{"scenario":"matched"}`; còn có `underpaid`, `wrong_memo`, `duplicate`; cần Idempotency-Key |

Khách phải sở hữu voucher. Voucher đang giữ cho phiên QR ở quán A không được dùng ở quán B. Voucher chỉ chuyển sang used khi hóa đơn đã được tạo cùng transaction. Tích điểm theo thực thu sau giảm giá; chạy lặp không cộng lần nữa.

Thanh toán tiền mặt/chuyển khoản thủ công vẫn dùng `/api/commands/order.pay`, có thể gửi thêm `voucherCode`. Chuyển khoản thủ công vẫn cần `transferConfirmed:true`; không có cơ chế xác minh ngân hàng thật trong nhánh đó.

## Ranh giới bản demo

58 kiểm thử backend đã chạy thành công trong lần bàn giao này, gồm giữ kho, xử lý đồng thời, voucher xuyên chi nhánh, RBAC, chấm công, giao hàng, retry và HTTP. Lời gọi bốn adapter thật dùng mock trong kiểm thử, chưa gọi bằng tài khoản của người dùng. Flutter chưa được analyze/build ở môi trường soạn vì không có SDK.

Chưa có: SQL cho các module chuỗi ngoài thanh toán, triển khai HTTPS công khai, kiểm chứng giao dịch ngân hàng Live, hoàn tiền/điểm, Zalo Mini App, hóa đơn thuế, tài xế/máy in thật và đồng bộ phân tán toàn bộ POS. BigQuery mới có bộ ghi báo cáo khi cấu hình riêng. Không ghi các phần mô phỏng là đã tích hợp đối tác thật khi làm báo cáo.
