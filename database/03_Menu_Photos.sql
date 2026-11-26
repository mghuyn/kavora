-- Kavora: chỉ gỡ các URL ảnh mẫu chưa được xác minh từ dữ liệu gốc GH001.
-- Không xóa món, không sửa giá, không thay ảnh đã tải lên /media hoặc URL khác.
-- Các món có ảnh cục bộ khớp tên sẽ dùng tài nguyên Flutter; món khác cần tải ảnh thật.
USE [Kavora];
GO
SET XACT_ABORT ON;
BEGIN TRANSACTION;
UPDATE mh SET DuongDanAnh = N''
FROM ungdung.MatHang AS mh
INNER JOIN (VALUES
    (N'SP001', N'Cà phê đen đá', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP002', N'Cà phê sữa đá', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP003', N'Bạc xỉu', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP004', N'Americano', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP005', N'Espresso', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP006', N'Cappuccino', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP007', N'Latte', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP008', N'Mocha', N'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&q=80'),
    (N'SP009', N'Cold brew cam', N'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&q=80'),
    (N'SP010', N'Cold brew sữa tươi', N'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&q=80'),
    (N'SP011', N'Trà đào cam sả', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP012', N'Trà vải hoa hồng', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP013', N'Trà tắc mật ong', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP014', N'Trà chanh nha đam', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP015', N'Trà ô long sen', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP016', N'Trà hibiscus berry', N'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
    (N'SP017', N'Trà sữa truyền thống', N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
    (N'SP018', N'Trà sữa trân châu đường đen', N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
    (N'SP019', N'Matcha latte', N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
    (N'SP020', N'Matcha dâu', N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
    (N'SP021', N'Chocolate latte', N'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
    (N'SP022', N'Sữa tươi trân châu đường đen', N'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
    (N'SP023', N'Cà phê đá xay', N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
    (N'SP024', N'Cookies & Cream', N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
    (N'SP025', N'Matcha đá xay', N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
    (N'SP026', N'Việt quất yogurt', N'https://images.unsplash.com/photo-1505252585461-04db1eb84625?auto=format&fit=crop&w=900&q=80'),
    (N'SP027', N'Nước ép cam', N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
    (N'SP028', N'Nước ép dưa hấu', N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
    (N'SP029', N'Soda chanh dây', N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
    (N'SP030', N'Soda việt quất', N'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
    (N'SP031', N'Bánh croissant bơ', N'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=900&q=80'),
    (N'SP032', N'Tiramisu', N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
    (N'SP033', N'Cheesecake chanh dây', N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
    (N'SP034', N'Brownie chocolate', N'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
    (N'SP035', N'Khoai tây chiên', N'https://images.unsplash.com/photo-1573080496219-bb080dd4f877?auto=format&fit=crop&w=900&q=80'),
    (N'SP036', N'Gà viên sốt cay', N'https://images.unsplash.com/photo-1562967914-608f82629710?auto=format&fit=crop&w=900&q=80'),
    (N'SP037', N'Bánh mì bò trứng', N'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80'),
    (N'SP038', N'Mì Ý sốt bò bằm', N'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80'),
    (N'SP039', N'Cơm gà teriyaki', N'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=900&q=80'),
    (N'SP040', N'Cá hồi áp chảo', N'https://images.unsplash.com/photo-1467003909585-2f8a72700288?auto=format&fit=crop&w=900&q=80')
) AS seed(Ma, Ten, AnhCu)
 ON mh.Ma = seed.Ma AND mh.Ten = seed.Ten AND mh.DuongDanAnh = seed.AnhCu
WHERE mh.MaGianHang = N'GH001';
SELECT @@ROWCOUNT AS SoMonGoAnhMau;
COMMIT TRANSACTION;
SELECT Ma, Ten, DuongDanAnh FROM ungdung.MatHang WHERE MaGianHang = N'GH001' ORDER BY Ma;
GO
