# Study Chat · Giao diện mobile

```mermaid
flowchart TD
  Nav["Điều hướng chính"] --> Home["Trang chủ"]
  Nav --> People["Bạn học"]
  Nav --> Personal["Cá nhân"]
  Home --> Search["Tìm hội thoại, bạn học và cộng đồng"]
  Home --> Scan["Quét QR"]
  Home --> Inbox["Hội thoại gần đây → Tin nhắn"]
  Home --> Rooms["Cộng đồng"]
  Rooms --> Yours["Của bạn → Tất cả, Của tôi, Lời mời"]
  Rooms --> Discover["Khám phá → Tìm phòng, nhập mã"]
  Rooms --> Detail["Chi tiết phòng → Thảo luận"]
  People --> Contacts["Danh bạ · Tìm bạn · Bạn bè · Lời mời"]
  Personal --> Profile["Hồ sơ sinh viên · Chỉnh sửa · Mã QR · An toàn tài khoản"]
  Personal --> App["Giao diện · Ảnh nền Trang chủ · Cập nhật ứng dụng"]
  Personal --> SignOut["Đăng xuất"]
```

| Trước | Vị trí sau khi redesign | Thao tác được giữ |
| --- | --- | --- |
| Trang chủ có banner và lặp danh sách lớp | Trang chủ có QR, tìm kiếm, hai lối vào chức năng và sáu hội thoại gần nhất có tin nhắn | Mở hội thoại gần đây. Ảnh banner đã lưu có thể xem, đổi hoặc xóa trong Cá nhân |
| Tin nhắn là một tab | Trang chủ → Tin nhắn | Tìm, bắt đầu chat, lời mời kết bạn, câu hỏi theo dõi, ghim, lưu trữ, xóa lịch sử ở phía mình và cài đặt |
| Phòng học là một tab | Trang chủ → Cộng đồng | Tạo phòng, nhập mã, tìm theo tên/môn/mã, xem chi tiết, tham gia, lời mời và thảo luận theo quyền hiện có |
| Bạn học | Tab Bạn học | Danh bạ riêng, tìm theo tên/lớp, danh sách bạn bè, yêu thích, lọc lớp, sắp xếp, mã mời, lời mời đã nhận và đã gửi |
| QR | Quét ở Trang chủ, mở mã cá nhân ở Cá nhân | Quét bằng camera, đọc ảnh QR, dán liên kết và chia sẻ mã cá nhân như hiện có |
| Hồ sơ và Cài đặt có thao tác trùng | Tab Cá nhân | Hồ sơ sinh viên, ảnh và avatar mặc định, chỉnh sửa tên/lớp/giới thiệu, email theo quyền, bảo mật tài khoản, ba chế độ màu, kiểm tra GitHub Releases và một vị trí đăng xuất |

Tìm kiếm dùng danh mục hội thoại, tìm sinh viên và danh sách phòng theo quyền sẵn có. Firebase hiện cấp quyền đọc phòng qua tư cách thành viên hoặc lời mời. Khám phá dùng dữ liệu đó và hỗ trợ nhập mã phòng. Việc tạo danh mục phòng công khai sẽ cần một thay đổi nghiệp vụ riêng về quyền hiển thị phòng.

Ảnh nền cuộc trò chuyện nằm trong **Công cụ hội thoại → Ảnh nền cuộc trò chuyện**. Ảnh được lưu theo tài khoản và hội thoại trên thiết bị. Có thể chọn ảnh mới hoặc dùng lại nền mặc định.

**Công cụ hội thoại → Giải tán nhóm** dành cho trưởng nhóm hiện tại và yêu cầu xác nhận. Một cập nhật nguyên tử gỡ metadata phòng, chỉ mục thành viên, lời mời và yêu cầu gia nhập. Mã phòng đã giải tán được giữ dưới dạng dấu chặn để không thể tạo lại. Nội dung chat cũ được giữ trong cơ sở dữ liệu và mất quyền truy cập qua nhóm đó. Nhóm cần triển khai [Firebase Rules](../firebase/database.rules.json) trước khi dùng thao tác này trên Firebase chính thức.

Ảnh nền Trang chủ tiếp tục dùng kho lưu cũ để nhóm có thể quyết định sau có dùng lại ảnh ở một vị trí khác hay không.
