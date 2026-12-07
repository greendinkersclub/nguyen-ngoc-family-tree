# Nguyễn Ngọc Family Tree

Gia phả số họ Nguyễn Ngọc — Tam Lộng, Hưng Yên, Việt Nam.

## Phát hành V1.0.2

- GitHub Pages: https://greendinkersclub.github.io/nguyen-ngoc-family-tree/
- Nguồn phát hành: nhánh main, thư mục / (root).
- Entry point: index.html; .nojekyll; manifest.json; sw.js.
- Backend: schema riêng clan_private, dùng chung hạ tầng xác thực The Wolves, không sử dụng bảng nghiệp vụ của CLB.
- Không đưa hồ sơ gia đình, mật khẩu hoặc khóa quản trị Supabase lên GitHub.
- Chỉ thành viên được phê duyệt mới được đọc gia phả qua RPC; Admin được cấp quyền riêng.
- Đăng xuất cục bộ, cache PWA chỉ dành cho tài nguyên tĩnh, không cache dữ liệu gia đình.

## Nghiệm thu

Kiểm thử SQL theo giao dịch có hoàn tác đã đạt các tình huống đăng ký tách biệt, phê duyệt hạt nhân, xác nhận thân tộc và giới hạn quyền truy cập. Chưa xác nhận đăng nhập thật, email xác nhận, GitHub Pages hoặc cài đặt PWA trên thiết bị. Kiểm tra Settings > Pages và Actions trước khi thông báo chính thức. Không sửa hoặc chạy lại migration CLB để xử lý lỗi phát hành tĩnh.
