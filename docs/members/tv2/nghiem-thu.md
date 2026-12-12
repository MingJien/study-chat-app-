# Biên bản kiểm thử TV2

## Tìm tin, hồ sơ và lời mời kết bạn ngày 01/12/2026

- Kiểm tra trên Edge việc gõ và chuyển kết quả bằng mũi tên, mở phần trích dẫn với tin gốc nằm ngoài 30 tin mới nhất và trả biệt danh về tên hồ sơ ngay trong chat.
- Người dùng chọn ảnh từ máy, lưu hồ sơ và thấy ảnh trên trang cá nhân. Hai tài khoản kiểm tra danh sách lời mời đã gửi, số lời mời đến và cập nhật sau khi người nhận xử lý.
- Kiểm tra bôi đoạn chữ, hỏi trên ảnh hoặc tệp, mở lại nguồn câu hỏi và tóm tắt các tin nhận trong lúc vắng. Hai tài khoản thử tiếp luồng chốt lời giải, mở Sổ đáp án, theo dõi câu hỏi và lật Thẻ tự ôn. [Kết quả GitHub Actions](https://github.com/MingJien/study-chat-app-/actions/runs/46579906111)

## Câu hỏi theo vị trí và tóm tắt chat ngày 30/11/2026

- Hai phiên Edge xác nhận người nhận mở lại đúng đoạn chữ được bôi hoặc đúng dấu trên ảnh, trả lời được từ chi tiết câu hỏi và người hỏi chốt được lời giải. [Kịch bản trình duyệt](../../../test/browser/anchors.cjs)
- Khi quay lại phòng, cửa sổ tóm tắt chỉ lấy sau mốc của tài khoản và mở được tin nhắn đã trích. Thử thêm 36 tin xác nhận đọc qua nhiều trang. Thử hơn 120 tin xác nhận giới hạn và dòng báo phạm vi.
- Kiểm thử Firebase xác nhận người ngoài hội thoại không xem được chỉ mục, điểm và phạm vi chữ sai bị từ chối, thu hồi gỡ dấu và tài khoản khác không đọc được mốc cá nhân. [Kết quả GitHub Actions](https://github.com/MingJien/study-chat-app-/actions/runs/46435275267)

## Theo dõi câu hỏi và hẹn ngày ôn

- Ba phiên trình duyệt trong cùng phòng lần lượt đặt câu hỏi, trả lời và bấm **Mình cũng đang bí**. Khi người hỏi chốt lời giải, người theo dõi mở thông báo để đọc đúng câu, chọn ngày ôn, tự lật thẻ và xem lại lịch sau khi tải lại trang. Khi tác giả thu hồi lời giải, màn hình đang mở trở về **Đang chờ người hỏi chốt lời giải**. [Kịch bản ba tài khoản](../../../test/browser/follow.cjs)
- Bộ kiểm thử Firebase xác minh số người theo dõi không tăng khi cùng tài khoản bấm lại, hai chỉ mục được ghi cùng nhau, người ngoài phòng không thể đăng ký và tài khoản khác không thể đọc hoặc sửa lịch riêng. [Kết quả CI](https://github.com/MingJien/study-chat-app-/actions/runs/45597999537)

## Kiểm thử phần mở rộng ngày 25/11/2026

| Luồng | Điều kiện nghiệm thu |
| --- | --- |
| Tài khoản demo | Mỗi nút Minh An, Hải Bình, Lan Chi mở đúng phiên Emulator. Hai hồ sơ trình duyệt có thể nhắn tin cho nhau. |
| Chat học tập | B trả lời câu hỏi của A. A chốt lời giải. Bộ thẻ hiển thị câu hỏi trước, đáp án sau khi lật và ghi nhận lượt tự đánh giá. Sau khi B thu hồi, A thấy trạng thái thu hồi. |
| Tệp đính kèm | A gửi một tệp văn bản UTF-8. B tải xuống được tệp có tên và nội dung từng byte khớp với bản gốc. |
| Liên kết mời và hộp thư | Từ hồ sơ mở bằng liên kết, tài khoản mới gửi tin đầu tiên, quay lại hộp thư, lưu trữ, khôi phục và ghim cuộc chat trong cùng phiên. |
| Quan hệ và nội dung xã hội | Hai phiên Edge gửi và chấp nhận lời mời kết bạn. Story chữ đậm xuất hiện cho người đọc. Bộ test Emulator kiểm tra quyền ghi quan hệ của từng bên và từ chối đọc nội dung story đã hết hạn. |

Kịch bản [chat và ngoại tuyến](../../../test/browser/chat.cjs) và [thẻ tự ôn, thu hồi, tải tệp](../../../test/browser/study.cjs) chạy trên trình duyệt thật. Kết quả theo từng bước nằm trong [GitHub Actions của bản mở rộng](https://github.com/MingJien/study-chat-app-/actions/runs/45592465480).

## Kiểm thử nền ban đầu

Ngày kiểm tra 24/11/2026. Đối tượng kiểm thử là mã nguồn trên nhánh `tv2`, Firebase Auth và Realtime Database Emulator, SQLite và bản Flutter Web release. Các tài khoản thử được tạo ở thời điểm chạy. Máy phát triển dùng Edge và Chrome, hai hồ sơ trình duyệt độc lập và một tab bổ sung để mô phỏng nhiều kết nối của cùng UID.

| Hạng mục | Thao tác và kết quả quan sát | Bằng chứng |
| --- | --- | --- |
| T05–T06 · Định danh | A và B đồng thời mở DM từ hai phía. Cùng ID, cả hai chỉ mục tồn tại. Ký tự phân cách trong UID không tạo va chạm. | Domain test, RTDB test |
| T07–T09 · Gửi nhận | Hai tài khoản gửi hai chiều. Stream của người nhận nhận đủ hai tin. Empty, whitespace, 501 ký tự bị chặn, 500 ký tự hợp lệ. | RTDB test, Edge |
| T10–T12 · Ngoại tuyến | Ghi 35 tin vào SQLite còn đúng 30. Sau upsert tin cuối chỉ có một bản. Ngắt RTDB ở A, A thấy nhãn cache, nút gửi bị khóa. B gửi khi A mất kết nối, A nhận sau khi nối lại. | SQLite test, Edge |
| T13, T15, T17 · Phòng | A tạo phòng, B tham gia, hai tài khoản trao đổi. Ghim từ chủ phòng xuất hiện ở cả hai màn hình. | RTDB test, Edge |
| T16, T18 · Phân quyền | C ngoài phòng bị từ chối đọc và ghi. Thành viên rời phòng mất quyền. Thành viên thường bị từ chối ghi ghim. Tin giả senderId, xóa/sửa tin và truy vấn thiếu giới hạn đều bị Rules từ chối. | RTDB test |
| T19 · Nhiều phiên | Cùng UID có hai tab tạo hai session. Đóng tab phụ còn một session. Đăng xuất phiên cuối đưa số session về 0. | Edge và giá trị RTDB |
| T20, T22 · Theme và phiên | Chuyển sang tối, tải lại trang, ứng dụng khôi phục tài khoản và giao diện. | Edge, Chrome |
| T21 · Tách tài khoản | Sau khi đăng xuất A, C đăng nhập trên cùng trình duyệt. Ngắt RTDB ở C, danh sách C trống, không lộ phòng của A. SQLite test kiểm tra tách hàng theo owner_uid. | SQLite test, Edge |
| T23 · Lỗi | Giao diện giữ được phiên khi mất kết nối. Bộ Rules kiểm tra thao tác bị từ chối. Bài test trình duyệt chặn cả hai máy chủ Auth production để phát hiện cấu hình demo bị sai. | RTDB test, Edge |
| T24 · Màn hẹp | Widget test dùng màn rộng 320 px và tin dài 500 ký tự. Edge rộng 390 px nhận/gửi chat phòng. Vùng soạn tin đã chừa chỗ cho banner Emulator. | Widget test, Edge |

## Môi trường và cách tái hiện

- [CI cho mã nguồn bàn giao](https://github.com/MingJien/study-chat-app-/actions/runs/45408826744) kiểm tra khóa dependency, format, analyzer, unit/widget, SQLite, Rules, build Web và Android. Kết quả từng job có ở mục **Actions** của repo.
- [Bộ test Firebase](../../../test/emulator/chat.test.mjs) chạy với `node --test test/emulator/chat.test.mjs` khi Emulator đang hoạt động. Các assertion kiểm cả kết quả ghi và từ chối từ server.
- [Bộ test trình duyệt](../../../test/browser/chat.cjs) dùng Playwright. CI cài trình điều khiển vào thư mục tạm của runner. Có thể đặt `TV2_PLAYWRIGHT` trỏ đến gói Playwright đã cài, rồi chạy `node test/browser/chat.cjs` khi bản web đang mở cổng 8765. Thêm `--record` để tái hiện kịch bản có phụ đề và lưu video vào `.local-data/evidence`.
- Job Android của workflow CI build APK release cho ARM64 thành công.
- Trên Windows, lần khởi động đầu gặp lỗi chờ preLaunchTask. Sau khi chỉnh bộ khởi động, `python -u tools/preview.py` bật cả hai Emulator và trả `TV2 READY`. Bộ test Firebase đạt đủ 6/6. Nhấn F5 trong VS Code khi dịch vụ đang chạy đã mở cửa sổ Study Chat trong Edge. Luồng hai tài khoản đã được kiểm tra trên Edge và tự động chạy lại trên Chrome trong CI.
- Kiểm thử bàn phím Android thật, xoay máy, lifecycle hệ điều hành và toàn bộ T01–T24 sau khi merge là việc nghiệm thu bản tích hợp của nhóm. Bảng trên ghi rõ phần đã quan sát trên nhánh TV2.

## Hai lỗi được phát hiện trong kiểm thử trình duyệt

1. Banner Auth Emulator che vùng chạm ở màn hẹp. Bản sửa dành riêng 32 px cho banner và giữ nút gửi trong vùng thao tác.
2. Khi tải lại phiên rồi đổi tài khoản, bản web release từng khởi tạo Auth trước khi gắn Emulator. Bản sửa gắn Emulator ngay tại `initializeAuth` của Firebase JS đối với project demo. Kịch bản hồi quy đăng nhập tài khoản thứ ba và chặn mọi request tới Auth production.
