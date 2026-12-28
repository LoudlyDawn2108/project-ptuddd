---
output: docs/baocao_doan.docx
toc_title: MỤC LỤC
cover:
  school: TRƯỜNG ĐẠI HỌC THỦY LỢI
  faculty: KHOA CÔNG NGHỆ THÔNG TIN
  logo: images/logo-tlu.png
  kind: BÁO CÁO CUỐI KỲ
  course: "MÔN: PHÁT TRIỂN ỨNG DỤNG DI ĐỘNG"
  title: "ĐỀ TÀI: CHAILISH - ỨNG DỤNG HỌC TIẾNG TRUNG TÍCH HỢP AI CHẤM PHÁT ÂM, LUYỆN VIẾT HÁN TỰ"
  supervisor_label: "Giảng viên hướng dẫn:"
  supervisor: "Thầy Đỗ Oanh Cường"
  group_label: "Nhóm thực hiện:"
  group: "Nhóm 11 - Lớp 65KTPM"
  members_label: "Sinh viên thực hiện:"
  members:
    - ["Nguyễn Hồng Phúc (Nhóm trưởng)", "2351170611"]
    - ["Lê Tuấn Khanh", "2351170601"]
    - ["Đinh Thị Hoa", "2351170593"]
    - ["Chu Hữu Đệ", "2251172273"]
    - ["Phạm Vũ Ngọc Bảo", "2251172249"]
  place_date: Hà Nội, 2026
---

<!-- MUC_LUC -->
**MỤC LỤC**

- [BẢNG PHÂN CÔNG NHIỆM VỤ](#bảng-phân-công-nhiệm-vụ)
- [TÓM TẮT NỘI DUNG (ABSTRACT)](#tóm-tắt-nội-dung-abstract)
- [DANH MỤC HÌNH ẢNH](#danh-mục-hình-ảnh)
- [DANH MỤC BẢNG BIỂU](#danh-mục-bảng-biểu)
- [DANH MỤC TỪ VIẾT TẮT VÀ THUẬT NGỮ](#danh-mục-từ-viết-tắt-và-thuật-ngữ)
- [CHƯƠNG 1. MỞ ĐẦU](#chương-1-mở-đầu)
  - [1.1. Lý do chọn đề tài](#11-lý-do-chọn-đề-tài)
  - [1.2. Mục tiêu chính](#12-mục-tiêu-chính)
  - [1.3. Kết quả dự kiến](#13-kết-quả-dự-kiến)
- [CHƯƠNG 2. PHÂN TÍCH VÀ THIẾT KẾ HỆ THỐNG](#chương-2-phân-tích-và-thiết-kế-hệ-thống)
  - [2.1. Công nghệ sử dụng](#21-công-nghệ-sử-dụng)
    - [2.1.1. Kiến trúc tổng thể](#211-kiến-trúc-tổng-thể)
    - [2.1.2. Dart](#212-dart)
    - [2.1.3. Flutter SDK](#213-flutter-sdk)
    - [2.1.4. Các thư viện Flutter chính](#214-các-thư-viện-flutter-chính)
    - [2.1.5. FastAPI và PostgreSQL](#215-fastapi-và-postgresql)
    - [2.1.6. Mô hình ngôn ngữ lớn và dịch vụ giọng nói](#216-mô-hình-ngôn-ngữ-lớn-và-dịch-vụ-giọng-nói)
    - [2.1.7. Dữ liệu mở và công cụ khác](#217-dữ-liệu-mở-và-công-cụ-khác)
  - [2.2. Quản lý trạng thái (State Management)](#22-quản-lý-trạng-thái-state-management)
    - [2.2.1. Các đặc điểm của Dart được khai thác](#221-các-đặc-điểm-của-dart-được-khai-thác)
    - [2.2.2. Cách Flutter dựng giao diện](#222-cách-flutter-dựng-giao-diện)
    - [2.2.3. So sánh các giải pháp](#223-so-sánh-các-giải-pháp)
    - [2.2.4. Vì sao chọn Riverpod mà không phải BLoC, Provider hay GetX](#224-vì-sao-chọn-riverpod-mà-không-phải-bloc-provider-hay-getx)
    - [2.2.5. Riverpod được dùng trong ChaiLish như thế nào](#225-riverpod-được-dùng-trong-chailish-như-thế-nào)
    - [2.2.6. Cấu trúc mã nguồn ứng dụng](#226-cấu-trúc-mã-nguồn-ứng-dụng)
  - [2.3. Phân tích Usecase](#23-phân-tích-usecase)
    - [2.3.1. Tác nhân và sơ đồ Usecase tổng quát](#231-tác-nhân-và-sơ-đồ-usecase-tổng-quát)
    - [2.3.2. Các chức năng chính của người dùng](#232-các-chức-năng-chính-của-người-dùng)
    - [2.3.3. Đặc tả ba ca sử dụng tiêu biểu](#233-đặc-tả-ba-ca-sử-dụng-tiêu-biểu)
  - [2.4. Thiết kế điều hướng (Navigation Flow) và cấu trúc widget (Widget Tree)](#24-thiết-kế-điều-hướng-navigation-flow-và-cấu-trúc-widget-widget-tree)
    - [2.4.1. Luồng điều hướng (Navigation Flow)](#241-luồng-điều-hướng-navigation-flow)
    - [2.4.2. Cấu trúc widget (Widget Tree)](#242-cấu-trúc-widget-widget-tree)
  - [2.5. Thiết kế cơ sở dữ liệu](#25-thiết-kế-cơ-sở-dữ-liệu)
    - [2.5.1. SQLite trên thiết bị](#251-sqlite-trên-thiết-bị)
    - [2.5.2. PostgreSQL trên server](#252-postgresql-trên-server)
- [CHƯƠNG 3. KẾT QUẢ CÀI ĐẶT VÀ TRÌNH DIỄN](#chương-3-kết-quả-cài-đặt-và-trình-diễn)
  - [3.1. Mô tả cài đặt các chức năng cốt lõi](#31-mô-tả-cài-đặt-các-chức-năng-cốt-lõi)
    - [3.1.1. Trò chuyện với AI: xử lý trạng thái theo luồng](#311-trò-chuyện-với-ai-xử-lý-trạng-thái-theo-luồng)
    - [3.1.2. Chấm phát âm đến từng âm tiết](#312-chấm-phát-âm-đến-từng-âm-tiết)
    - [3.1.3. Kiểm tra từng nét viết Hán tự](#313-kiểm-tra-từng-nét-viết-hán-tự)
    - [3.1.4. Lưu trữ và đồng bộ offline-first](#314-lưu-trữ-và-đồng-bộ-offline-first)
    - [3.1.5. Ôn tập ngắt quãng với thuật toán SM-2](#315-ôn-tập-ngắt-quãng-với-thuật-toán-sm-2)
    - [3.1.6. Mở khóa lộ trình và cá nhân hóa](#316-mở-khóa-lộ-trình-và-cá-nhân-hóa)
  - [3.2. Demo giao diện (UI Gallery)](#32-demo-giao-diện-ui-gallery)
    - [3.2.1. Tài khoản và cài đặt (UC01, UC02, UC13)](#321-tài-khoản-và-cài-đặt-uc01-uc02-uc13)
    - [3.2.2. Trang chủ](#322-trang-chủ)
    - [3.2.3. Kiểm tra đầu vào (UC03)](#323-kiểm-tra-đầu-vào-uc03)
    - [3.2.4. Lộ trình, bài học và kiểm tra cuối chặng (UC04, UC05)](#324-lộ-trình-bài-học-và-kiểm-tra-cuối-chặng-uc04-uc05)
    - [3.2.5. Luyện phát âm (UC06)](#325-luyện-phát-âm-uc06)
    - [3.2.6. Luyện viết Hán tự (UC07)](#326-luyện-viết-hán-tự-uc07)
    - [3.2.7. Flashcard (UC08)](#327-flashcard-uc08)
    - [3.2.8. Trợ lý AI ôn bài (UC09, UC10)](#328-trợ-lý-ai-ôn-bài-uc09-uc10)
    - [3.2.9. Thống kê, huy hiệu và xếp hạng (UC11, UC12)](#329-thống-kê-huy-hiệu-và-xếp-hạng-uc11-uc12)
  - [3.3. Đánh giá tính đáp ứng (Responsiveness)](#33-đánh-giá-tính-đáp-ứng-responsiveness)
    - [3.3.1. Cách giao diện tự thích ứng](#331-cách-giao-diện-tự-thích-ứng)
    - [3.3.2. Kết quả trên các cỡ màn hình](#332-kết-quả-trên-các-cỡ-màn-hình)
- [KẾT LUẬN VÀ HƯỚNG PHÁT TRIỂN](#kết-luận-và-hướng-phát-triển)
  - [1. Kết quả đạt được](#1-kết-quả-đạt-được)
  - [2. Hạn chế](#2-hạn-chế)
  - [3. Hướng phát triển](#3-hướng-phát-triển)
- [PHỤ LỤC. TIẾN ĐỘ THỰC HIỆN](#phụ-lục-tiến-độ-thực-hiện)
- [TÀI LIỆU THAM KHẢO](#tài-liệu-tham-khảo)
<!-- /MUC_LUC -->

# BẢNG PHÂN CÔNG NHIỆM VỤ

| STT | Họ và tên | Mã sinh viên | Nhiệm vụ | Mức độ hoàn thành |
|:-:|----|:-:|----------|:-:|
| 1 | Nguyễn Hồng Phúc (Nhóm trưởng) | 2351170611 | Thiết kế giao diện, dựng khung ứng dụng Flutter (Riverpod, GoRouter, theme); khung server FastAPI, CSDL PostgreSQL, xác thực JWT; Docker; trọn tính năng trợ lý AI ôn bài (server, màn trò chuyện, phân tích ngữ pháp, tổng kết, ngữ pháp hay sai). | 100% |
| 2 | Lê Tuấn Khanh | 2351170601 | Thu âm, nhận dạng giọng nói zh-CN, đọc mẫu TTS, tra pinyin bằng CC-CEDICT; engine chấm phát âm offline; API chấm phát âm online và cơ chế tự chuyển về offline; màn luyện phát âm và màn phản hồi. | 100% |
| 3 | Đinh Thị Hoa | 2351170593 | Soạn 298 từ vựng theo chủ đề kèm âm Hán Việt và ví dụ; định dạng dữ liệu bài học và script nạp; màn danh sách bài, chi tiết bài, chi tiết từ; flashcard và thuật toán SM-2; mẹo phát âm và bộ dữ liệu kiểm thử engine. | 100% |
| 4 | Chu Hữu Đệ | 2251172273 | CSDL SQLite trên máy; màn đăng ký, đăng nhập, quên mật khẩu, hồ sơ, cài đặt; đồng bộ offline-first; màn luyện viết Hán tự và thuật toán kiểm tra nét; thông báo nhắc học; bảng xếp hạng. | 100% |
| 5 | Phạm Vũ Ngọc Bảo | 2251172249 | Bản đồ lộ trình và luật mở khóa; bài kiểm tra đầu vào; Trang chủ và kế hoạch học hằng ngày; bài kiểm tra cuối chặng; thống kê tiến độ; huy hiệu; điều phối kiểm thử, slide và kịch bản demo. | 100% |

# TÓM TẮT NỘI DUNG (ABSTRACT)

**ChaiLish** là ứng dụng di động giúp người Việt tự học tiếng Trung từ con số 0 đến trình độ sơ cấp (HSK 1 và HSK 2). Ứng dụng nhắm vào ba khó khăn mà người Việt thường gặp: phát âm sai thanh điệu và các cặp âm dễ nhầm, viết Hán tự sai thứ tự nét, và nhanh quên từ vựng vì không ôn đúng lúc.

Giải pháp của nhóm gồm hai phần. Phần chính là **ứng dụng Android viết bằng Flutter**, quản lý trạng thái bằng **Riverpod**, điều hướng bằng **GoRouter** và lưu dữ liệu trên máy bằng **SQLite**. Phần hỗ trợ là **máy chủ FastAPI với PostgreSQL**, lo tài khoản, đồng bộ dữ liệu và làm trung gian gọi mô hình ngôn ngữ lớn. Các chức năng nổi bật:

- **Chấm phát âm đến từng âm tiết**: tách phụ âm đầu, vần, thanh điệu; chỉ rõ sai ở đâu và gợi ý cách sửa. Bộ chấm chạy ngay trên máy, không cần mạng để tính điểm.
- **Luyện viết Hán tự có kiểm tra từng nét**: phát hiện nét sai hướng, sai thứ tự hoặc lệch vị trí ngay khi nhấc tay.
- **Trợ lý AI ôn bài**: trò chuyện theo đúng chủ đề vừa học, phân tích ngữ pháp từng câu trả lời và gom lại các điểm ngữ pháp hay sai để ôn riêng.
- **Lộ trình học có sẵn** gồm 30 bài với 298 từ vựng, mở khóa theo kết quả; flashcard theo thuật toán lặp lại ngắt quãng SM-2; bài kiểm tra đầu vào và cuối chặng; thống kê, chuỗi ngày học, huy hiệu, bảng xếp hạng.
- **Hoạt động offline-first**: mất mạng vẫn học được, có mạng thì dữ liệu tự đồng bộ và không bị ghi trùng.

Kết quả: toàn bộ luồng học chạy được trên điện thoại Android, nối với server FastAPI chạy trên máy tính của nhóm; bộ kiểm thử tự động gồm 425 ca cho ứng dụng và 206 ca cho server đều đạt. Báo cáo cũng nêu rõ các phần chưa hoàn thành so với đề cương, chủ yếu là triển khai lên Internet, bật chấm phát âm online bằng Azure và kiểm thử với nhóm người dùng thật.

**Từ khóa:** Flutter; Dart; Riverpod; GoRouter; SQLite; offline-first; chấm phát âm; Hán tự; SM-2; mô hình ngôn ngữ lớn; FastAPI.

# DANH MỤC HÌNH ẢNH

<!-- DANH_MUC_HINH -->
- Hình 1. Kiến trúc tổng thể hệ thống ChaiLish
- Hình 2. Quan hệ phụ thuộc giữa các provider: đổi người dùng thì mọi màn liên quan tự cập nhật
- Hình 3. Luồng dữ liệu một chiều ở màn trò chuyện AI
- Hình 4. Phân lớp mã nguồn trong ứng dụng Flutter
- Hình 5. Sơ đồ Usecase tổng quát
- Hình 6. Sơ đồ điều hướng giữa các màn hình
- Hình 7. Luật kiểm tra đăng nhập khi chuyển màn hình
- Hình 8. Cây widget gốc và Trang chủ
- Hình 9. Cây widget màn trò chuyện AI
- Hình 10. Lược đồ SQLite trên thiết bị
- Hình 11. Lược đồ PostgreSQL: tài khoản, nội dung, lộ trình
- Hình 12. Lược đồ PostgreSQL: kết quả học tập và trợ lý AI
- Hình 13. Trình tự xử lý một lượt trò chuyện với AI
- Hình 14. Quy trình chấm phát âm trên máy
- Hình 15. Ghi dữ liệu khi mất mạng và đồng bộ khi có mạng lại
- Hình 16. Đăng nhập, đăng ký và quên mật khẩu
- Hình 17. Hồ sơ cá nhân và hai phần của màn cài đặt
- Hình 18. Trang chủ của người mới, của người đã học và phần tính năng
- Hình 19. Câu hỏi nghe, giải thích sau khi trả lời và kết quả
- Hình 20. Bản đồ lộ trình, chi tiết bài học và chi tiết từ vựng
- Hình 21. Luyện tập cuối bài, bài kiểm tra cuối chặng và kết quả
- Hình 22. Đang nghe, kết quả chấm và chi tiết từng âm tiết
- Hình 23. Xem thứ tự nét, báo sai thứ tự và kết quả viết chữ 你
- Hình 24. Ba loại thẻ: nhớ nghĩa, nghe chọn chữ và viết chữ
- Hình 25. Mở đầu theo tình huống, đang phân tích và kết quả trong khung chat
- Hình 26. Phân tích ngữ pháp, danh sách lỗi và tổng kết phiên
- Hình 27. Ngữ pháp hay sai và lịch sử trò chuyện
- Hình 28. Thống kê phút học, độ chính xác thanh điệu và lịch học
- Hình 29. Bộ sưu tập huy hiệu và bảng xếp hạng theo tuần
- Hình 30. Trang chủ trên màn hình 360 × 640, 411 × 823 và 800 × 1280 dp
- Hình 31. Màn luyện viết trên màn hình 360 × 640, 800 × 1280 và 800 × 411 dp
- Hình 32. Trang chủ, thống kê và huy hiệu khi đặt cỡ chữ hệ thống 140%
<!-- /DANH_MUC_HINH -->

# DANH MỤC BẢNG BIỂU

<!-- DANH_MUC_BANG -->
- Bảng 1. Danh mục từ viết tắt và thuật ngữ
- Bảng 2. Các tính năng cần đạt theo đề cương
- Bảng 3. Thư viện Flutter sử dụng trong ứng dụng
- Bảng 4. Ba cây trong Flutter
- Bảng 5. So sánh các giải pháp quản lý trạng thái phổ biến
- Bảng 6. Các loại provider và cách dùng trong dự án
- Bảng 7. Danh sách ca sử dụng
- Bảng 8. Đặc tả UC06 - Luyện phát âm
- Bảng 9. Đặc tả UC07 - Luyện viết Hán tự
- Bảng 10. Đặc tả UC09 - Trò chuyện ôn bài cùng AI
- Bảng 11. Các bảng SQLite
- Bảng 12. Cơ chế thích ứng màn hình
- Bảng 13. Kết quả kiểm tra hiển thị
- Bảng 14. Đối chiếu tiến độ thực tế với đề cương theo từng tính năng
- Bảng 15. Các mốc thực hiện
- Bảng 16. Những điểm khác so với đề cương
- Bảng 17. Vị trí mã nguồn của từng chức năng
<!-- /DANH_MUC_BANG -->

# DANH MỤC TỪ VIẾT TẮT VÀ THUẬT NGỮ

**Bảng 1. Danh mục từ viết tắt và thuật ngữ**

| Viết tắt / thuật ngữ | Diễn giải |
|----|--------|
| AI, LLM | Trí tuệ nhân tạo; mô hình ngôn ngữ lớn (Large Language Model) |
| API, REST API | Giao diện lập trình ứng dụng; ở đây là các địa chỉ HTTP mà ứng dụng gọi tới server |
| BLoC | Business Logic Component, một mẫu quản lý trạng thái của Flutter |
| CSDL | Cơ sở dữ liệu |
| HSK | Kỳ thi năng lực Hán ngữ; ChaiLish dùng "HSK1/HSK2" để đặt tên hai khóa học nội bộ |
| JWT | JSON Web Token, chuỗi có chữ ký dùng để xác thực người dùng |
| Offline-first | Cách thiết kế ưu tiên ghi dữ liệu trên máy trước, đồng bộ sau |
| Outbox | Hàng đợi lưu các thay đổi chưa gửi được lên server |
| Pinyin | Hệ phiên âm Latinh của tiếng Trung |
| SM-2 | Thuật toán lặp lại ngắt quãng, tính ngày ôn tiếp theo cho mỗi thẻ |
| SSE | Server-Sent Events, cách server gửi dữ liệu về dần trên một kết nối HTTP |
| SRS | Spaced Repetition System, hệ thống ôn tập ngắt quãng |
| STT / TTS | Nhận dạng giọng nói thành chữ / đọc chữ thành giọng nói |
| XP, streak | Điểm kinh nghiệm; chuỗi số ngày học liên tiếp |

# CHƯƠNG 1. MỞ ĐẦU

## 1.1. Lý do chọn đề tài

Người Việt học tiếng Trung vì nhiều mục đích: thi chứng chỉ HSK, du học, làm việc trong doanh nghiệp Trung Quốc và Đài Loan, buôn bán, du lịch. Người tự học thường chỉ có những khoảng thời gian ngắn trong ngày, và điện thoại là thiết bị luôn mang theo. Vì vậy ứng dụng di động là hình thức phù hợp.

Khi tự học, người Việt thường gặp ba khó khăn mà sách và video không giải quyết được, vì cả ba đều cần **phản hồi ngay cho từng người**:

1. **Phát âm.** Tiếng Trung có bốn thanh điệu và thanh nhẹ, cùng các cặp âm dễ nhầm như zh/z, ch/c, sh/s, j/q/x và nguyên âm ü. Người tự học đọc sai mà không biết mình sai ở phụ âm, vần hay thanh.
2. **Chữ viết.** Hán tự có nhiều nét, phải viết đúng hướng và đúng thứ tự. Tập viết trên giấy thì không có ai kiểm tra từng nét.
3. **Ghi nhớ.** Từ vựng không được ôn đúng lúc sẽ quên rất nhanh. Người học cũng khó tự biết hôm nay cần ôn từ nào.

Ngoài ra, một ứng dụng dành cho người Việt nên giải thích lỗi bằng tiếng Việt, hiển thị âm Hán Việt (một lợi thế riêng của người Việt) và dùng được khi mất mạng. Người học cũng cần một lộ trình có sẵn để biết nên học gì trước, học gì sau.

Từ đó nhóm chọn xây dựng ChaiLish. Đề tài vừa có nhu cầu thực tế, vừa phù hợp với học phần vì phải dùng nhiều khả năng của thiết bị di động: micro, nhận dạng giọng nói, vẽ bằng cảm ứng, lưu trữ trên máy, thông báo hệ thống, làm việc khi mất mạng và gọi API theo luồng.

## 1.2. Mục tiêu chính

**Mục tiêu tổng quát:** xây dựng hệ thống gồm ứng dụng di động hỗ trợ người Việt tự học tiếng Trung (phát âm, thanh điệu, chữ viết, từ vựng) và máy chủ quản lý người dùng, đồng bộ dữ liệu học tập, phân phối bài học.

**Mục tiêu cụ thể** lấy từ đề cương cuối môn học:

**Bảng 2. Các tính năng cần đạt theo đề cương**

| Mã | Tính năng cần đạt |
|:-:|--------|
| MT1 | Lộ trình học có sẵn từ người mới đến HSK 2, chia thành chặng và bài, mở khóa theo kết quả |
| MT2 | Bộ từ vựng sơ cấp khoảng 300 từ có Hán tự, pinyin, nghĩa tiếng Việt, âm Hán Việt và câu ví dụ |
| MT3 | Đăng ký, đăng nhập, đăng xuất, quên mật khẩu; tài khoản quản lý trên server |
| MT4 | Luyện phát âm: nghe mẫu, thu âm, nhận dạng giọng nói, chấm theo phụ âm đầu, vần, thanh điệu |
| MT5 | Luyện viết Hán tự: xem thứ tự nét, tô theo nét mờ, viết tự do, kiểm tra từng nét |
| MT6 | Trợ lý ôn bài AI: trò chuyện theo chủ đề, câu trả lời mẫu, phân tích và chỉ ra lỗi ngữ pháp |
| MT7 | Flashcard ôn từ vựng theo thuật toán SM-2 |
| MT8 | Bài kiểm tra ngắn theo dạng đề HSK (nghe, đọc, chọn Hán tự) |
| MT9 | Tạo động lực: streak, mục tiêu hằng ngày, thống kê, nhắc nhở, gợi ý theo lỗi hay sai |
| MT10 | Đồng bộ offline-first giữa ứng dụng và server |
| MT11 | Server REST API, PostgreSQL, xác thực JWT, mỗi người chỉ truy cập dữ liệu của mình |
| MT12 | Bảng xếp hạng và huy hiệu |
| MT13 | Đóng gói bằng Docker, triển khai có HTTPS, kiểm thử tự động cho cả ứng dụng và server |

## 1.3. Kết quả dự kiến

Theo đề cương, sản phẩm hoàn thiện gồm:

- Ứng dụng Android chạy ổn định, giao diện tiếng Việt, có đủ các chức năng trong Bảng 2.
- Bộ nội dung khoảng 300 từ vựng, đầy đủ pinyin, nghĩa và âm Hán Việt, xếp thành lộ trình đến HSK 2.
- Người dùng đăng nhập và đồng bộ được dữ liệu giữa nhiều thiết bị.
- Server REST API có tài liệu Swagger, bảo vệ dữ liệu theo từng tài khoản, đóng gói bằng Docker và triển khai lên Internet với HTTPS.
- Kiểm thử tự động cho engine chấm điểm, thuật toán kiểm tra nét viết và API.
- Kiểm thử với tối thiểu 15 người dùng và so sánh kết quả chấm offline với Azure.

Kết quả thực tế đối chiếu với từng mục nằm ở phần Kết luận và Phụ lục.

# CHƯƠNG 2. PHÂN TÍCH VÀ THIẾT KẾ HỆ THỐNG

## 2.1. Công nghệ sử dụng

### 2.1.1. Kiến trúc tổng thể

ChaiLish theo mô hình client - server. Ứng dụng tự làm được phần lớn việc học (chấm phát âm, kiểm tra nét, tính lịch ôn, tính chuỗi ngày học). Server chỉ cần thiết khi đăng nhập, đồng bộ và trò chuyện với AI. Cách chia này giúp người học không bị gián đoạn khi mạng yếu.

```mermaid
%% Hình 1. Kiến trúc tổng thể hệ thống ChaiLish
%% width: 15.5cm
flowchart LR
  subgraph APP["Ứng dụng Flutter (Android)"]
    direction TB
    UI["Giao diện<br/>Widget, CustomPainter"]
    RP["Riverpod<br/>Controller, Provider"]
    DO["Thuật toán trên máy<br/>chấm âm, nét viết, SM-2"]
    DB[("SQLite")]
    UI <--> RP
    RP --> DO
    RP <--> DB
  end
  subgraph SV["Máy chủ (Docker Compose)"]
    direction TB
    NG["Nginx"]
    FA["FastAPI"]
    PG[("PostgreSQL 16")]
    NG --> FA
    FA <--> PG
  end
  GG["Dịch vụ giọng nói<br/>Android, zh-CN"]
  LLM["Mô hình ngôn ngữ<br/>Nemotron"]
  AZ["Azure AI Speech<br/>(tùy chọn)"]
  APP <-->|"REST + SSE,<br/>JWT"| SV
  APP <--> GG
  SV <--> LLM
  SV -.-> AZ
```

*Hình 1. Kiến trúc tổng thể hệ thống ChaiLish*

### 2.1.2. Dart

**Định nghĩa.** Dart là ngôn ngữ lập trình hướng đối tượng, kiểu tĩnh do Google phát triển và là ngôn ngữ chính thức của Flutter. Dự án dùng Dart 3.13.

**Ưu điểm.** Biên dịch được theo hai cách: JIT khi phát triển (cho phép *hot reload*, sửa code thấy ngay kết quả) và AOT khi phát hành (mã máy, khởi động nhanh). *Null safety* bắt lỗi giá trị rỗng ngay lúc biên dịch. Lập trình bất đồng bộ có sẵn trong ngôn ngữ.

**Nhược điểm.** Cộng đồng nhỏ hơn Java/Kotlin hay JavaScript, hầu như chỉ dùng cùng Flutter. Mỗi isolate chỉ có một luồng nên việc tính toán nặng phải được chia nhỏ hoặc chuyển sang isolate khác.

**Ứng dụng trong đề tài.** Toàn bộ ứng dụng, kể cả ba thuật toán lõi, được viết bằng Dart thuần nên kiểm thử được mà không cần máy ảo.

### 2.1.3. Flutter SDK

**Định nghĩa.** Flutter là bộ công cụ xây dựng giao diện đa nền tảng của Google. Flutter không dùng các thành phần giao diện của hệ điều hành mà tự vẽ từng điểm ảnh bằng engine đồ họa riêng (Impeller hoặc Skia).

**Ưu điểm.** Giao diện giống nhau trên mọi máy; hiệu năng gần với ứng dụng gốc; có thể vẽ tự do bằng `CustomPainter` và shader; một mã nguồn cho nhiều nền tảng.

**Nhược điểm.** Kích thước gói cài lớn hơn ứng dụng gốc; tính năng riêng của hệ điều hành phải qua plugin; giao diện tự vẽ nên lập trình viên phải tự chăm sóc trải nghiệm cho từng nền tảng.

**Ứng dụng trong đề tài.** Khung luyện viết Hán tự, hoạt ảnh thứ tự nét, biểu đồ mạng nhện thanh điệu và hiệu ứng kính khúc xạ đều dựa vào khả năng tự vẽ này. Nếu dùng bộ công cụ phụ thuộc thành phần có sẵn thì rất khó làm.

### 2.1.4. Các thư viện Flutter chính

**Bảng 3. Thư viện Flutter sử dụng trong ứng dụng**

| Thư viện | Vai trò | Lý do chọn |
|----|------|------|
| `flutter_riverpod` 3.5 | Quản lý trạng thái, tiêm phụ thuộc | Trình bày kỹ ở mục 2.2 |
| `go_router` 18.1 | Điều hướng khai báo theo đường dẫn | Truyền tham số qua URL, có chỗ đặt luật chặn truy cập chung |
| `sqflite` 2.4 | CSDL SQLite trên máy | Truy vấn có cấu trúc, có transaction, phù hợp làm hàng đợi đồng bộ |
| `flutter_secure_storage` | Lưu token đăng nhập | Token được mã hóa bằng khóa của hệ điều hành, không để trong file thường |
| `http` | Gọi REST API và đọc luồng SSE | Gọn, hỗ trợ đọc phản hồi theo luồng |
| `speech_to_text`, `record` | Nhận dạng giọng nói zh-CN, thu âm WAV | Dùng bộ nhận dạng có sẵn của Android, miễn phí |
| `flutter_tts` | Đọc mẫu tiếng Trung ở hai tốc độ 1.0x và 0.7x | Dùng giọng đọc có sẵn trên máy |
| `fl_chart` | Biểu đồ phút học và độ chính xác thanh điệu | Tùy biến được theo theme của ứng dụng |
| `flutter_local_notifications`, `timezone` | Nhắc học hằng ngày, cảnh báo sắp mất streak | Hẹn giờ trên máy, không cần server đẩy thông báo |

### 2.1.5. FastAPI và PostgreSQL

**Định nghĩa.** FastAPI là framework viết API bằng Python, dựa trên khai báo kiểu dữ liệu và chuẩn bất đồng bộ ASGI. PostgreSQL là hệ quản trị CSDL quan hệ mã nguồn mở.

**Ưu điểm.** FastAPI kiểm tra dữ liệu đầu vào tự động nhờ Pydantic, tự sinh tài liệu Swagger, hỗ trợ trả dữ liệu theo luồng nên hợp với việc chuyển tiếp câu trả lời của AI. PostgreSQL có khóa ngoại, transaction và kiểu JSONB để lưu dữ liệu có cấu trúc linh hoạt như danh sách lỗi ngữ pháp.

**Nhược điểm.** Python chậm hơn các ngôn ngữ biên dịch; nhóm phải tự vận hành server, trong khi Firebase có sẵn hạ tầng.

**Vì sao không dùng Firebase.** Firebase giúp làm nhanh phần đăng nhập và lưu dữ liệu. Tuy nhiên, ChaiLish cần một nơi giữ bí mật khóa gọi AI, dựng ngữ cảnh bài học, giới hạn số lượt và tính lại điểm thưởng ở phía server. Các truy vấn thống kê, xếp hạng và ngữ pháp hay sai cũng cần kết nối nhiều bảng, vốn là thế mạnh của CSDL quan hệ. Tự viết server còn giúp nhóm thực hành xác thực JWT và phân quyền.

### 2.1.6. Mô hình ngôn ngữ lớn và dịch vụ giọng nói

**Mô hình ngôn ngữ lớn (LLM)** sinh văn bản dựa trên ngữ cảnh được cung cấp. Ưu điểm là hội thoại tự nhiên và giải thích được ngữ pháp bằng tiếng Việt. Nhược điểm là có thể sai, có độ trễ và khó kiểm soát định dạng. Ba nhược điểm này được xử lý như sau: luôn kèm cảnh báo "AI có thể sai", trả chữ về dần, và bắt buộc AI trả lời theo khuôn JSON cố định. Ứng dụng không gọi thẳng AI mà đi qua server, nhờ đó khóa không nằm trong gói cài. Đề cương dự kiến dùng Claude; server hỗ trợ cả giao thức Anthropic lẫn OpenAI, và bản hiện tại chạy mô hình **NVIDIA Nemotron** qua cổng tương thích OpenAI. Đổi mô hình chỉ cần sửa cấu hình.

**Dịch vụ giọng nói** gồm bộ nhận dạng và đọc văn bản có sẵn của Android. Phần chấm online bằng Azure AI Speech đã được lập trình ở server nhưng cần khóa trả phí. Khi chưa có khóa, ứng dụng tự dùng bộ chấm trên máy.

### 2.1.7. Dữ liệu mở và công cụ khác

- **CC-CEDICT**: từ điển Trung - Anh mở. Ứng dụng dùng bản rút gọn 682 mục để đổi chữ Hán nhận dạng được sang pinyin.
- **Make Me a Hanzi**: dữ liệu mở về đường nét và đường trung tâm (*median*) của chữ Hán. Ứng dụng đóng gói dữ liệu của 434 chữ, đủ cho mọi chữ trong 30 bài học.
- **Docker Compose và Nginx**: đóng gói server, CSDL và cổng HTTPS thành một lệnh khởi động.
- **Git và GitHub**: mỗi tính năng là một issue, làm trên nhánh riêng và gộp bằng Pull Request.

## 2.2. Quản lý trạng thái (State Management)

### 2.2.1. Các đặc điểm của Dart được khai thác

**Null safety.** Kiểu `String` không bao giờ rỗng, còn `String?` buộc người viết phải xử lý trường hợp rỗng. Ví dụ `GrammarFeedback? grammar` trong một bong bóng chat cho biết câu này có thể chưa được phân tích.

**Lập trình bất đồng bộ.** Dart dùng một vòng lặp sự kiện (*event loop*) cho mỗi isolate. `Future` đại diện cho một kết quả sẽ có sau (gọi API, đọc SQLite), `Stream` là chuỗi nhiều kết quả theo thời gian. ChaiLish dùng `Stream` ở những chỗ dữ liệu đến dần: chữ AI đang gõ, mức âm lượng micro, số mục chờ đồng bộ, danh sách sự kiện học tập.

**Lớp `sealed` và so khớp mẫu.** Từ Dart 3, lớp `sealed` cho trình biên dịch biết toàn bộ lớp con. Khi dùng `switch`, nếu quên một trường hợp thì code không biên dịch được. Nhóm dùng cách này cho các sự kiện mà AI gửi về (`AiChatStreamEvent`) nên không thể bỏ sót trường hợp lỗi.

**Record.** Hàm trả về nhiều giá trị mà không cần tạo lớp riêng, ví dụ `({int hour, int minute}) parseReminderTime(...)` tách chuỗi giờ nhắc học.

**Mixin.** `SingleTickerProviderStateMixin` cấp nhịp cho hoạt ảnh; `FakeImplementation` đánh dấu các bản giả dùng khi phát triển song song.

### 2.2.2. Cách Flutter dựng giao diện

Trong Flutter, mọi thứ trên màn hình đều là **widget**, và widget là **bất biến**: nó chỉ là bản mô tả. Khi dữ liệu đổi, hàm `build()` tạo ra bản mô tả mới, Flutter so sánh và chỉ cập nhật phần khác. Công thức quen thuộc là *UI = f(state)*: giao diện là kết quả của trạng thái. Phía sau có ba cây:

**Bảng 4. Ba cây trong Flutter**

| Cây | Vai trò | Vòng đời |
|----|--------|------|
| Widget tree | Bản mô tả giao diện, rẻ để tạo lại | Tạo mới mỗi lần `build()` |
| Element tree | Nối widget với vị trí của nó trên cây, giữ `State` | Tồn tại lâu, được dùng lại nếu cùng kiểu và cùng `key` |
| RenderObject tree | Tính kích thước, vị trí và vẽ | Tồn tại lâu, chỉ cập nhật khi thuộc tính đổi |

Quy tắc bố cục của Flutter là "ràng buộc đi xuống, kích thước đi lên": cha truyền giới hạn cho con, con tự chọn kích thước trong giới hạn đó. Đây là nền tảng của phần thích ứng màn hình ở mục 3.3.

Từ cơ chế trên nảy sinh câu hỏi trung tâm: **trạng thái nên đặt ở đâu, và khi nó đổi thì những widget nào phải dựng lại?** Flutter chia trạng thái thành hai loại:

- **Trạng thái cục bộ** (*ephemeral state*) chỉ một widget cần, ví dụ vị trí cuộn, nét đang vẽ dở, thẻ đang lật. Dùng `StatefulWidget` và `setState()` là đủ.
- **Trạng thái ứng dụng** (*app state*) được nhiều màn hình dùng chung hoặc phải tồn tại sau khi rời màn, ví dụ người dùng hiện tại, danh sách sự kiện học tập, phiên trò chuyện AI. Loại này cần một giải pháp quản lý riêng.

### 2.2.3. So sánh các giải pháp

**Bảng 5. So sánh các giải pháp quản lý trạng thái phổ biến**

| Tiêu chí | `setState` | Provider | BLoC | GetX | Riverpod |
|---|---|---|---|---|---|
| Ý tưởng | Dựng lại widget chứa trạng thái | Bọc `InheritedWidget`, đọc qua `context` | Sự kiện vào, trạng thái ra qua `Stream` | Biến phản ứng và bộ chứa toàn cục | Provider khai báo ngoài cây widget, đọc qua `ref` |
| Phụ thuộc `BuildContext` | Có | Có | Có (để tìm BLoC) | Không | Không |
| Lỗi thiếu provider | Không áp dụng | Lúc chạy | Lúc chạy | Lúc chạy | Không xảy ra: provider luôn tồn tại, chỉ cần một `ProviderScope` ở gốc |
| Lượng code mẫu | Rất ít | Ít | Nhiều: lớp sự kiện, lớp trạng thái, lớp BLoC | Rất ít | Ít |
| Dữ liệu bất đồng bộ | Tự viết | Tự viết | Tự viết các trạng thái tải, lỗi | Có hỗ trợ | `FutureProvider`, `AsyncValue` có sẵn ba trạng thái: đang tải, có dữ liệu, lỗi |
| Trạng thái phụ thuộc nhau | Khó | `ProxyProvider`, khá rối | Phải tự lắng nghe BLoC khác | Tự quản lý | `ref.watch` provider khác, tự tính lại |
| Thay bản giả khi kiểm thử | Khó | Được, cần dựng cây widget | Tốt | Khó vì toàn cục | Tốt: `overrideWith` một dòng |
| Phù hợp nhất | Một màn nhỏ | Ứng dụng nhỏ | Nhóm lớn, cần lưu vết mọi sự kiện | Làm nhanh bản thử | Ứng dụng vừa, nhiều dữ liệu bất đồng bộ phụ thuộc nhau |

### 2.2.4. Vì sao chọn Riverpod mà không phải BLoC, Provider hay GetX

**So với BLoC.** BLoC là lựa chọn tốt: luồng một chiều rõ ràng và lưu vết được từng sự kiện. Nhưng với ChaiLish, chi phí lớn hơn lợi ích:

- Phần lớn màn hình chỉ *tải dữ liệu rồi hiển thị* (bài học, lộ trình, thống kê, xếp hạng, lịch sử). Với BLoC mỗi màn cần một lớp sự kiện, một nhóm lớp trạng thái và một lớp BLoC. Với Riverpod chỉ cần một `FutureProvider` vài dòng. Dự án có 22 chỗ dùng `FutureProvider`, tức là tránh được khoảng ngần ấy bộ ba lớp lặp lại.
- Dữ liệu của ứng dụng **phụ thuộc dây chuyền**: người dùng đổi thì sự kiện học tập đổi, kéo theo lộ trình, thống kê, huy hiệu, kế hoạch hôm nay. Riverpod diễn đạt quan hệ này bằng `ref.watch`. Với BLoC phải tự đăng ký lắng nghe chéo giữa các BLoC và tự hủy đăng ký.
- Nhóm vẫn giữ được ưu điểm chính của BLoC: các màn phức tạp dùng `Notifier` với một lớp trạng thái bất biến và luồng một chiều (Hình 3).

**So với Provider.** Riverpod do cùng tác giả viết để khắc phục hạn chế của Provider. Provider tìm dữ liệu theo *kiểu* trên cây widget, nên hai provider cùng kiểu sẽ che nhau, và đọc ngoài phạm vi thì lỗi lúc chạy. Riverpod khai báo provider thành biến riêng nên không có hai lỗi này. Lớp nền như bộ đồng bộ, vốn không có `BuildContext`, cũng dùng được.

**So với GetX.** GetX viết nhanh nhưng gộp cả điều hướng, tiêm phụ thuộc và trạng thái vào một thư viện, dựa nhiều vào đối tượng toàn cục. Điều này khó kiểm thử và khó kiểm soát vòng đời khi năm người cùng làm.

**Nhược điểm của Riverpod mà nhóm gặp:** phải học các khái niệm `watch`, `read`, `listen` và dễ dùng nhầm; `autoDispose` hủy trạng thái ngay khi rời màn nên sau mỗi `await` phải kiểm tra `ref.mounted`; tài liệu trên mạng lẫn lộn nhiều phiên bản.

### 2.2.5. Riverpod được dùng trong ChaiLish như thế nào

**Bảng 6. Các loại provider và cách dùng trong dự án**

| Loại | Dùng khi | Ví dụ trong mã nguồn |
|----|------|------|
| `Provider` | Dịch vụ, kho dữ liệu, giá trị suy ra | `apiClientProvider`, `outboxProvider`, `pathRepositoryProvider` |
| `FutureProvider` | Tải một lần, có trạng thái tải và lỗi | `statisticsProvider`, `grammarReviewProvider` |
| `FutureProvider.family` | Tải theo tham số | `lessonDetailProvider(id)`, `hanziStrokesProvider('你')` |
| `StreamProvider` | Dữ liệu thay đổi liên tục | `learningEventsProvider` |
| `NotifierProvider` | Màn hình có nhiều hành động | `aiChatControllerProvider`, `pronunciationControllerProvider` |
| `.autoDispose` | Hủy khi rời màn | Phiên trò chuyện AI, thẻ đến hạn |

Quy ước ba cách đọc: `ref.watch` trong `build()` để tự dựng lại; `ref.read` trong hàm xử lý bấm nút; `ref.listen` cho tác dụng phụ như hiện thông báo hay cuộn xuống cuối.

```mermaid
%% Hình 2. Quan hệ phụ thuộc giữa các provider: đổi người dùng thì mọi màn liên quan tự cập nhật
%% width: 15cm
flowchart LR
  U["currentUserProvider<br/>(người dùng)"] --> E["learningEventsProvider<br/>(sự kiện học tập)"]
  U --> G["grammarReviewProvider"]
  OB["outboxProvider"] --> PS["progressServiceProvider"]
  DB["databaseProvider"] --> PS
  API["apiClientProvider"] --> PS
  PS --> E
  E --> PA["pathRepositoryProvider"]
  E --> ST["statisticsProvider"]
  E --> BD["badgesProvider"]
  E --> DP["dailyPlanProvider"]
  PA --> S1["Màn Lộ trình"]
  ST --> S2["Màn Thống kê"]
  BD --> S3["Màn Huy hiệu"]
  DP --> S4["Trang chủ"]
  G --> S4
```

*Hình 2. Quan hệ phụ thuộc giữa các provider: đổi người dùng thì mọi màn liên quan tự cập nhật*

Ở các màn phức tạp, dữ liệu đi theo **một chiều**. Widget không tự sửa trạng thái mà gọi hàm của controller; controller tạo trạng thái mới bằng `copyWith`; widget đang `watch` được dựng lại.

```mermaid
%% Hình 3. Luồng dữ liệu một chiều ở màn trò chuyện AI
%% width: 14cm
flowchart LR
  V["AiChatScreen<br/>ref.watch"] -->|"send(câu trả lời)"| C["AiChatController<br/>extends Notifier"]
  C -->|"gọi"| R["AiChatRepository"]
  R -->|"Stream sự kiện"| C
  C -->|"state = state.copyWith(...)"| S["AiChatState<br/>(bất biến)"]
  S -->|"dựng lại"| V
```

*Hình 3. Luồng dữ liệu một chiều ở màn trò chuyện AI*

**Riverpod làm khung để năm người làm song song.** Nhóm định nghĩa 11 "hợp đồng" là các lớp trừu tượng ở `core/contracts/`, mỗi hợp đồng gắn với một provider ban đầu trả về bản giả. Ai làm xong bản thật thì thay tại một chỗ trong `main.dart`, các màn khác không phải sửa:

```dart
runApp(
  ProviderScope(
    overrides: [
      srsServiceProvider.overrideWith((ref) => ref.watch(localSrsServiceProvider)),
      if (!AppConfig.fakeData) ...[
        pinyinServiceProvider.overrideWith((ref) => ref.watch(cedictPinyinServiceProvider)),
        voiceRecorderProvider.overrideWith((ref) => ref.watch(realVoiceRecorderProvider)),
        pronunciationScorerProvider.overrideWith((ref) => ref.watch(hybridPronunciationScorerProvider)),
      ],
    ],
    child: const ChaiLishApp(),
  ),
);
```

Cùng cơ chế đó được dùng trong kiểm thử: mỗi ca kiểm thử giao diện thay server, micro hoặc đồng hồ bằng bản giả rồi kiểm tra màn hình, không cần mạng hay thiết bị.

### 2.2.6. Cấu trúc mã nguồn ứng dụng

Mã nguồn chia theo **tính năng**, trong mỗi tính năng chia theo **lớp**. Mũi tên trong Hình 4 là chiều phụ thuộc: giao diện biết tới nghiệp vụ, còn nghiệp vụ không biết tới giao diện.

```mermaid
%% Hình 4. Phân lớp mã nguồn trong ứng dụng Flutter
%% width: 14.5cm
flowchart TB
  subgraph F["lib/features/<tính năng>/"]
    direction LR
    P["presentation<br/>màn hình, widget"] --> A["application<br/>controller, provider"]
    A --> D["domain<br/>luật nghiệp vụ, thuật toán"]
    A --> T["data<br/>repository, model"]
  end
  subgraph K["lib/core/"]
    direction LR
    CT["contracts<br/>hợp đồng + bản giả"]
    NW["network<br/>ApiClient, SSE"]
    SG["storage<br/>SQLite, Outbox, Sync"]
    TH["theme, widgets, motion"]
    RO["routing"]
  end
  F --> K
```

*Hình 4. Phân lớp mã nguồn trong ứng dụng Flutter*

Ứng dụng có 14 thư mục tính năng cho người học (tài khoản, trang chủ, lộ trình, bài học, phát âm, viết, flashcard, trợ lý AI, kiểm tra đầu vào, kiểm tra cuối chặng, thống kê, huy hiệu, xếp hạng, thông báo) và một menu dành cho nhà phát triển. Tổng cộng khoảng 29.000 dòng Dart, chưa kể kiểm thử.

## 2.3. Phân tích Usecase

### 2.3.1. Tác nhân và sơ đồ Usecase tổng quát

Hệ thống phục vụ một nhóm người dùng là **người học**. Hai tác nhân phụ là **dịch vụ giọng nói** và **mô hình ngôn ngữ**. Người chưa đăng nhập vẫn học được phần không cần tài khoản (bài học, viết, flashcard, phát âm); trợ lý AI và đồng bộ cần đăng nhập.

![Hình 5. Sơ đồ Usecase tổng quát](images/use-case.png)<!-- width=15cm -->

*Hình 5. Sơ đồ Usecase tổng quát*

### 2.3.2. Các chức năng chính của người dùng

**Bảng 7. Danh sách ca sử dụng**

| Mã | Ca sử dụng | Mô tả ngắn |
|:-:|----|--------|
| UC01 | Đăng ký, đăng nhập, quên mật khẩu | Tạo tài khoản bằng email; đăng nhập nhận token; đặt lại mật khẩu bằng mã OTP |
| UC02 | Quản lý hồ sơ, cài đặt | Sửa tên, ảnh đại diện, mục tiêu phút học; giờ nhắc học; chế độ chấm phát âm; đăng xuất |
| UC03 | Làm bài kiểm tra đầu vào | 15 câu, xếp vào một trong ba bậc: người mới, HSK1, HSK2 và mở khóa lộ trình tương ứng |
| UC04 | Học theo lộ trình | Xem bản đồ chặng và bài, trạng thái khóa/mở, số sao; làm bài kiểm tra cuối chặng |
| UC05 | Học bài và từ vựng | Xem từ, pinyin, nghĩa, âm Hán Việt, ví dụ, điểm ngữ pháp; làm luyện tập cuối bài |
| UC06 | Luyện phát âm | Nghe mẫu, thu âm, xem điểm từng âm tiết và mẹo sửa |
| UC07 | Luyện viết Hán tự | Xem nét mẫu, tô theo, viết tự do; xin gợi ý nét tiếp theo |
| UC08 | Ôn flashcard | Ôn các thẻ đến hạn, tự đánh giá mức nhớ |
| UC09 | Trò chuyện ôn bài cùng AI | Trả lời bằng chữ hoặc giọng nói, xem phân tích ngữ pháp, xem tổng kết |
| UC10 | Ôn điểm ngữ pháp hay sai | Xem các điểm sai lặp lại và mở phiên AI chỉ luyện điểm đó |
| UC11 | Xem thống kê, huy hiệu | Phút học, độ chính xác từng thanh, lịch học; 16 huy hiệu |
| UC12 | Xem bảng xếp hạng | Xếp hạng XP theo tuần hoặc toàn thời gian |
| UC13 | Nhận nhắc học hằng ngày | Thông báo theo giờ đã chọn và cảnh báo sắp mất streak lúc 20:00 |

### 2.3.3. Đặc tả ba ca sử dụng tiêu biểu

**Bảng 8. Đặc tả UC06 - Luyện phát âm**

| Mục | Nội dung |
|----|--------|
| Điều kiện trước | Đã cấp quyền micro; máy có gói nhận dạng tiếng Trung |
| Luồng chính | (1) Chọn từ, nghe mẫu ở tốc độ thường hoặc chậm. (2) Bấm micro và đọc. (3) Ứng dụng nhận dạng, đổi sang pinyin, căn chỉnh với từ mẫu. (4) Hiện điểm tổng, điểm từng âm tiết, lỗi và mẹo. (5) Ghi sự kiện học tập và cộng XP |
| Luồng phụ | Không nghe thấy tiếng: báo "Chưa nghe rõ", không ghi điểm. Bị từ chối quyền micro: hướng dẫn cấp quyền. Thiếu gói tiếng Trung: hướng dẫn cài. Chấm online lỗi: tự chấm trên máy |
| Kết quả | Lượt luyện được lưu trên máy và xếp hàng đồng bộ |

**Bảng 9. Đặc tả UC07 - Luyện viết Hán tự**

| Mục | Nội dung |
|----|--------|
| Điều kiện trước | Chữ có trong bộ dữ liệu nét |
| Luồng chính | (1) Chọn chữ. (2) Xem hoạt ảnh thứ tự nét. (3) Chuyển sang tô theo hoặc viết tự do. (4) Mỗi khi nhấc tay, nét được so với nét mẫu. (5) Đủ nét thì hiện điểm |
| Luồng phụ | Nét sai hướng, sai thứ tự hoặc lệch: báo lỗi, bỏ nét đó, tính một lỗi. Xin gợi ý: hiện nét tiếp theo, trừ 5 điểm |
| Kết quả | Điểm được lưu; chữ dưới 70 điểm xuất hiện ở kế hoạch hôm nay để ôn lại |

**Bảng 10. Đặc tả UC09 - Trò chuyện ôn bài cùng AI**

| Mục | Nội dung |
|----|--------|
| Điều kiện trước | Đã đăng nhập, có mạng, còn lượt trong ngày |
| Luồng chính | (1) Mở từ bài học hoặc Trang chủ. (2) AI chào và hỏi theo tình huống của bài. (3) Người học gõ, chọn câu mẫu hoặc nói. (4) AI trả lời hiện dần, đồng thời câu của người học được phân tích ngữ pháp. (5) Sau tối đa 8 lượt, xem tổng kết |
| Luồng phụ | Mất mạng giữa chừng: trả câu vừa gõ về ô nhập và không tính lượt. Phân tích lỗi: hội thoại vẫn tiếp tục. Kết thúc sớm: vẫn có tổng kết |
| Kết quả | Phiên được lưu trên server; lỗi lặp lại được đưa vào mục Ngữ pháp hay sai |

## 2.4. Thiết kế điều hướng (Navigation Flow) và cấu trúc widget (Widget Tree)

### 2.4.1. Luồng điều hướng (Navigation Flow)

Ứng dụng dùng `go_router`: mỗi màn hình là một đường dẫn, tham số nằm ngay trong đường dẫn. Ví dụ `/writing?hanzi=你` mở thẳng màn luyện viết với chữ 你. Nhờ đó từ bất kỳ đâu cũng mở được đúng nội dung cần luyện mà không phải truyền đối tượng qua nhiều lớp.

```mermaid
%% Hình 6. Sơ đồ điều hướng giữa các màn hình
%% width: 15.5cm
flowchart TB
  LG["Đăng nhập, đăng ký,<br/>quên mật khẩu"] --> H(["Trang chủ"])
  H --> PF["Hồ sơ,<br/>cài đặt"]
  H --> PT["Kiểm tra<br/>đầu vào"]
  H --> LS["Danh sách<br/>bài học"]
  H --> FC["Flashcard, thống kê,<br/>huy hiệu, xếp hạng"]
  H --> GR["Ngữ pháp<br/>hay sai"]
  H --> RM["Lộ trình"]
  PT --> RM
  RM --> SQ["Kiểm tra<br/>cuối chặng"]
  RM --> LD["Chi tiết bài học"]
  LS --> LD
  LD --> WD["Chi tiết từ"]
  LD --> LP["Luyện tập<br/>cuối bài"]
  LD --> AI["Trò chuyện AI"]
  GR --> AI
  WD --> PR["Luyện phát âm"]
  WD --> WR["Luyện viết"]
  AI --> SM["Tổng kết,<br/>lịch sử trò chuyện"]
```

*Hình 6. Sơ đồ điều hướng giữa các màn hình*

Trang chủ là trung tâm: từ đây tới bất kỳ chức năng nào chỉ mất một đến hai lần chạm. Thẻ "Kế hoạch học hôm nay" dẫn thẳng tới bài tiếp theo, thẻ đến hạn và chữ viết yếu, nên người học không phải tự tìm.

**Chặn truy cập khi chưa đăng nhập** đặt tại một chỗ là hàm `redirect` của router, không phải ở từng màn. Khi bật cờ `REQUIRE_AUTH`, mọi lần chuyển trang đều đi qua luật ở Hình 7. Router cũng lắng nghe `currentUserProvider`, nên khi phiên hết hạn người dùng được đưa về màn đăng nhập ngay.

```mermaid
%% Hình 7. Luật kiểm tra đăng nhập khi chuyển màn hình
%% width: 12.5cm
flowchart TD
  A["Chuyển tới một đường dẫn"] --> B{"Đang tải thông tin<br/>người dùng?"}
  B -->|"Có"| K["Giữ nguyên, chờ"]
  B -->|"Không"| C{"Đã đăng nhập?"}
  C -->|"Chưa"| D{"Là màn đăng nhập,<br/>đăng ký, quên mật khẩu?"}
  D -->|"Phải"| O["Cho đi tiếp"]
  D -->|"Không"| L["Chuyển về Đăng nhập"]
  C -->|"Rồi"| E{"Là màn đăng nhập,<br/>đăng ký, quên mật khẩu?"}
  E -->|"Phải"| H["Chuyển về Trang chủ"]
  E -->|"Không"| O
```

*Hình 7. Luật kiểm tra đăng nhập khi chuyển màn hình*

### 2.4.2. Cấu trúc widget (Widget Tree)

Mọi màn hình dùng chung một bộ khung: `GlassScaffold` vẽ nền loang màu và `GlassAppBar` là thanh tiêu đề kính. Nhóm xây dựng thư viện widget dùng chung (`GlassCard`, `GlassButton`, `CookieIcon`, `Pressable`, `EntranceAnimation`) để năm người làm mà giao diện vẫn thống nhất.

```mermaid
%% Hình 8. Cây widget gốc và Trang chủ
%% width: 15.5cm
flowchart LR
  APP["ProviderScope<br/>ChaiLishApp<br/>MaterialApp.router"] --> HS["HomeScreen<br/>GlassScaffold"]
  HS --> BG["LiquidBackground<br/>(CustomPaint)"]
  HS --> AB["GlassAppBar"]
  HS --> SV["SingleChildScrollView<br/>Column"]
  SV --> HERO["_StreakHero<br/>lời chào, streak, XP"]
  SV --> PB["_PlacementBanner<br/>khi chưa kiểm tra đầu vào"]
  SV --> DPS["_DailyPlanSection<br/>kế hoạch hôm nay"]
  SV --> GRC["GrammarReviewCard<br/>ngữ pháp hay sai"]
  SV --> FAC["_FeaturedAiCard<br/>trợ lý AI"]
  SV --> GV["GridView<br/>các _FeatureCard"]
  SV --> STC["GlassCard<br/>thống kê, huy hiệu, xếp hạng"]
```

*Hình 8. Cây widget gốc và Trang chủ*

```mermaid
%% Hình 9. Cây widget màn trò chuyện AI
%% width: 15cm
flowchart TD
  CS["AiChatScreen"] --> GS["GlassScaffold"]
  GS --> AB["GlassAppBar"]
  AB --> TP["_TurnProgress<br/>số lượt đã dùng"]
  GS --> AS["AnimatedSwitcher<br/>theo ChatPhase"]
  AS --> ST["_CenteredStatus<br/>đang mở / lỗi"]
  AS --> CO["Column"]
  CO --> LV["ListView<br/>(Expanded)"]
  LV --> SC["_ScenarioCard<br/>tình huống"]
  LV --> AU["AssistantBubble<br/>chữ Hán, pinyin, nghĩa, loa"]
  LV --> UB["UserBubble<br/>điểm ngữ pháp, điểm phát âm"]
  CO --> SG["Câu trả lời mẫu"]
  CO --> IB["ChatInputBar<br/>ô nhập + micro"]
```

*Hình 9. Cây widget màn trò chuyện AI*

Ba nguyên tắc nhóm áp dụng khi chia widget:

- **Chia nhỏ để dựng lại ít.** Dự án có hơn 100 `StatelessWidget` nhỏ. Khi AI gõ thêm một chữ, chỉ danh sách bong bóng đổi nội dung.
- **Mỗi trạng thái có giao diện riêng.** Màn nào tải dữ liệu cũng có đủ ba dạng: đang tải, lỗi kèm nút thử lại, và có dữ liệu.
- **Lớp vẽ tách khỏi lớp tính.** `HanziWritingCanvas` chỉ vẽ, còn đúng sai do `StrokeMatcher` quyết định.

## 2.5. Thiết kế cơ sở dữ liệu

Hệ thống có hai CSDL. **SQLite** trên máy giúp học khi mất mạng. **PostgreSQL** trên server là nơi lưu lâu dài, dùng khi đổi máy và cho các chức năng nhiều người dùng.

### 2.5.1. SQLite trên thiết bị

```mermaid
%% Hình 10. Lược đồ SQLite trên thiết bị
%% width: 15.5cm
erDiagram
  local_user {
    TEXT id PK
    TEXT email
    TEXT display_name
    TEXT level
    INTEGER xp_total
  }
  local_events {
    TEXT id PK "UUID sinh trên máy"
    TEXT type
    TEXT occurred_at
    INTEGER xp
    INTEGER duration_sec
    REAL score
    TEXT ref_id
    TEXT synced_at
  }
  local_srs_cards {
    TEXT id PK
    TEXT word_key
    TEXT card_type
    REAL ease_factor
    INTEGER interval_days
    INTEGER repetitions
    TEXT due_date
  }
  local_writing_attempts {
    TEXT id PK
    TEXT hanzi
    TEXT mode
    INTEGER wrong_strokes
    INTEGER hints_used
    REAL score
  }
  sync_outbox {
    TEXT id PK
    TEXT kind
    TEXT payload "JSON"
    TEXT created_at
    INTEGER attempts
  }
  local_events ||--o| sync_outbox : "chờ gửi"
  local_srs_cards ||--o| sync_outbox : "chờ gửi"
  local_writing_attempts ||--o| sync_outbox : "chờ gửi"
```

*Hình 10. Lược đồ SQLite trên thiết bị*

**Bảng 11. Các bảng SQLite**

| Bảng | Nội dung |
|----|--------|
| `local_user` | Hồ sơ người dùng hiện tại, để mở ứng dụng khi không có mạng |
| `local_events` | Mọi hoạt động học: làm bài, ôn thẻ, phát âm, viết, phiên AI, bài kiểm tra |
| `local_srs_cards` | Thẻ ôn tập cùng trạng thái SM-2 |
| `local_writing_attempts` | Từng lượt viết và danh sách lỗi nét |
| `sync_outbox` | Hàng đợi các thay đổi chưa gửi lên server |
| `schema_migrations` | Phiên bản lược đồ, để nâng cấp mà không mất dữ liệu |

Hai quyết định thiết kế đáng chú ý:

- **Mọi hoạt động đều là một sự kiện.** Thống kê, streak, huy hiệu, lộ trình và kế hoạch hôm nay đều tính từ `local_events`, không lưu số liệu rời rạc ở từng màn. Thêm một loại thống kê mới không phải đổi lược đồ.
- **Mã định danh sinh trên máy.** Mỗi sự kiện có UUID ngay khi tạo. Nếu mạng chập chờn làm ứng dụng gửi lại, server thấy trùng mã và bỏ qua, nên XP không bị cộng hai lần.

### 2.5.2. PostgreSQL trên server

Server có 21 bảng nghiệp vụ, chia thành bốn nhóm: tài khoản, nội dung và lộ trình, kết quả học tập, trợ lý AI. Hình 11 và Hình 12 vẽ các bảng và cột chính.

```mermaid
%% Hình 11. Lược đồ PostgreSQL: tài khoản, nội dung, lộ trình
%% width: 15.5cm
erDiagram
  users ||--o{ refresh_tokens : "phiên đăng nhập"
  users ||--o{ password_reset_otps : "mã OTP"
  users ||--o{ user_path_progress : "tiến độ"
  courses ||--o{ lessons : "gồm"
  lessons ||--o{ words : "gồm"
  path_stages ||--o{ path_nodes : "gồm"
  lessons |o--o{ path_nodes : "là bài của"
  path_nodes ||--o{ user_path_progress : "trạng thái"
  users {
    uuid id PK
    string email UK
    string password_hash
    string display_name
    string level
    int xp_total
    bool placement_done
  }
  lessons {
    int id PK
    int course_id FK
    string code UK
    jsonb grammar_points
    jsonb ai_scenario
  }
  words {
    int id PK
    int lesson_id FK
    string hanzi
    string pinyin
    string han_viet
    string meaning_vi
  }
  path_nodes {
    int id PK
    int stage_id FK
    int lesson_id FK
    string node_type
    int xp_reward
  }
  user_path_progress {
    int id PK
    uuid user_id FK
    int node_id FK
    string status
    float best_score
    int stars
  }
```

*Hình 11. Lược đồ PostgreSQL: tài khoản, nội dung, lộ trình*

```mermaid
%% Hình 12. Lược đồ PostgreSQL: kết quả học tập và trợ lý AI
%% width: 15.5cm
erDiagram
  users ||--o{ learning_events : "ghi"
  users ||--o{ daily_stats : "tổng hợp ngày"
  users ||--|| streaks : "chuỗi ngày"
  users ||--o{ srs_cards : "thẻ ôn"
  users ||--o{ writing_attempts : "lượt viết"
  users ||--o{ attempts : "lượt phát âm"
  attempts ||--o{ syllable_results : "từng âm tiết"
  users ||--o{ ai_conversations : "phiên AI"
  ai_conversations ||--o{ ai_messages : "gồm"
  ai_messages ||--o| grammar_feedback : "phân tích"
  learning_events {
    uuid id PK "do ứng dụng sinh"
    uuid user_id FK
    string type
    datetime occurred_at
    int xp
    float score
    string ref_id
  }
  ai_conversations {
    uuid id PK
    uuid user_id FK
    int lesson_id FK
    string status
    int turn_count
    jsonb focus
    jsonb summary
  }
  ai_messages {
    uuid id PK
    uuid conversation_id FK
    string role
    text content
    string pinyin
    jsonb pronunciation
  }
  grammar_feedback {
    uuid id PK
    uuid message_id FK
    text corrected_sentence
    jsonb components
    jsonb errors
    int score
  }
```

*Hình 12. Lược đồ PostgreSQL: kết quả học tập và trợ lý AI*

**Bảo vệ dữ liệu.** Mật khẩu được băm bằng bcrypt; refresh token và mã OTP chỉ lưu dạng băm. Server lấy mã người dùng từ token chứ không tin mã do ứng dụng gửi. Khi truy cập dữ liệu của người khác, server trả lỗi 404 như thể dữ liệu không tồn tại. Đăng nhập sai quá 5 lần trong 15 phút sẽ bị tạm chặn. Bảng xếp hạng chỉ trả tên hiển thị và XP, không có email.

# CHƯƠNG 3. KẾT QUẢ CÀI ĐẶT VÀ TRÌNH DIỄN

## 3.1. Mô tả cài đặt các chức năng cốt lõi

Mục này trình bày sáu phần xử lý tiêu biểu của ứng dụng. Các đoạn mã được rút gọn cho dễ đọc và ghi rõ tệp nguồn; vị trí mã nguồn của mọi chức năng nằm ở Bảng 17.

### 3.1.1. Trò chuyện với AI: xử lý trạng thái theo luồng

Đây là đoạn mã tiêu biểu nhất của đề tài vì kết hợp cả gọi API, lập trình bất đồng bộ và quản lý trạng thái.

**Bài toán.** Sau khi người học gửi một câu, có hai việc cần làm: AI trả lời để hội thoại tiếp tục, và câu của người học được phân tích ngữ pháp. Nếu chờ xong cả hai rồi mới hiển thị thì người học phải nhìn vòng xoay nhiều giây.

**Giải pháp.** Server chạy hai việc **song song** và gửi kết quả về dần trên một kết nối SSE. Việc nào có trước thì gửi trước.

```mermaid
%% Hình 13. Trình tự xử lý một lượt trò chuyện với AI
%% width: 15.5cm
sequenceDiagram
  participant N as Người học
  participant A as Ứng dụng
  participant S as FastAPI
  participant L as Mô hình ngôn ngữ
  N->>A: Gửi câu trả lời
  A->>S: POST /ai/conversations/{id}/messages
  S-->>A: user_message (mã tin nhắn)
  par Trả lời hội thoại
    S->>L: ngữ cảnh bài + lịch sử
    L-->>S: từng đoạn chữ
    S-->>A: delta, delta, ...
    S-->>A: message (pinyin, nghĩa, câu mẫu)
    S-->>A: done (số lượt)
  and Phân tích ngữ pháp
    S->>L: câu hỏi + câu trả lời
    L-->>S: JSON theo khuôn
    S-->>A: grammar (lỗi, câu sửa, điểm)
  end
  A-->>N: Chữ hiện dần, sau đó hiện điểm ngữ pháp
```

*Hình 13. Trình tự xử lý một lượt trò chuyện với AI*

Phía ứng dụng, `AiChatController` lắng nghe luồng và đổi trạng thái theo từng sự kiện (rút gọn từ `ai_chat_controller.dart`):

```dart
_repo.sendMessage(conversationId, content, inputMethod: inputMethod).listen((event) {
  if (!ref.mounted) return;                       // đã rời màn hình thì bỏ qua
  switch (event) {
    case UserMessageSaved(:final id):             // server đã ghi nhận câu trả lời
      updateBubble(userBubbleId, (b) => b.copyWith(id: id));
      userBubbleId = id;
    case ReplyDelta(:final text):                 // AI gõ thêm một đoạn
      updateBubble(_pendingAiId, (b) => b.copyWith(text: b.text + text));
      if (state.phase != ChatPhase.streaming) {
        state = state.copyWith(phase: ChatPhase.streaming);
      }
    case GrammarReceived(:final feedback):        // có kết quả phân tích ngữ pháp
      updateBubble(userBubbleId,
          (b) => b.copyWith(grammar: feedback, grammarStatus: GrammarStatus.done));
      ref.invalidate(grammarReviewProvider);      // Trang chủ tải lại mục cần ôn
    case TurnDone(:final turnCount, :final maxTurns, :final shouldFinish):
      state = state.copyWith(
        turnCount: turnCount,
        maxTurns: maxTurns,
        phase: shouldFinish ? ChatPhase.finished : ChatPhase.ready,
      );
    case StreamFailed(:final message):
      finished ? settleGrammar() : fail(message);
    // ... các trường hợp còn lại
  }
});
```

Giải thích:

- `AiChatStreamEvent` là lớp `sealed` nên `switch` phải xử lý đủ mọi sự kiện. Cú pháp `ReplyDelta(:final text)` vừa kiểm tra kiểu vừa lấy dữ liệu ra.
- Trạng thái luôn được thay bằng **đối tượng mới** (`copyWith`), không sửa tại chỗ. Riverpod nhờ đó biết có thay đổi và chỉ dựng lại widget đang theo dõi.
- `ChatPhase` là một máy trạng thái: đang mở, sẵn sàng, đang nghĩ, đang gõ, kết thúc. Nút gửi chỉ bật ở pha sẵn sàng nên không thể gửi hai câu chồng nhau.
- `ref.mounted` ngăn lỗi cập nhật trạng thái sau khi người học đã rời màn.
- `ref.invalidate(...)` là chỗ hai màn hình không biết nhau vẫn phối hợp được: phiên chat có câu sai thì thẻ "Ngữ pháp hay sai" ở Trang chủ tự làm mới.
- Khi lỗi giữa chừng, `fail()` xóa hai bong bóng tạm và trả câu vừa gõ về ô nhập. Phía server cũng xóa câu đó nên lượt lỗi không bị tính.

**Điều khiển AI.** Để AI không nói lan man, server dựng ngữ cảnh gồm từ vựng, điểm ngữ pháp và tình huống của đúng bài đang học, kèm yêu cầu chỉ dùng từ trong phạm vi đó. Kết quả phân tích ngữ pháp phải theo khuôn JSON do Pydantic định nghĩa: câu đã sửa, các thành phần câu (chủ ngữ, vị ngữ, ...), danh sách lỗi kèm giải thích tiếng Việt, và điểm. Kết quả sai khuôn bị loại, hội thoại vẫn tiếp tục.

**Ngữ pháp hay sai.** Server gom lỗi trong 60 câu trả lời gần nhất theo điểm ngữ pháp. Một điểm vào danh sách khi người học dùng sai và tự rời danh sách khi đã dùng đúng lại hai câu liên tiếp. Bấm "Ôn điểm này cùng AI" sẽ mở một phiên chỉ xoay quanh điểm đó.

### 3.1.2. Chấm phát âm đến từng âm tiết

**Ý tưởng.** Bộ nhận dạng giọng nói chỉ trả về chữ Hán, không cho biết đọc sai ở đâu. Ứng dụng đổi chữ nhận được sang pinyin, tách mỗi âm tiết thành ba phần (phụ âm đầu, vần, thanh điệu) rồi so với từ mẫu.

```mermaid
%% Hình 14. Quy trình chấm phát âm trên máy
%% width: 15cm
flowchart TB
  subgraph R1[" "]
    direction LR
    A["Thu âm +<br/>nhận dạng zh-CN"] --> B{"Có nghe<br/>thấy chữ?"}
    B -->|"Không"| X["Báo 'Chưa nghe rõ'<br/>không tính điểm"]
    B -->|"Có"| C["Đổi sang pinyin<br/>(CC-CEDICT)"]
  end
  subgraph R2[" "]
    direction LR
    D["Căn chỉnh âm tiết<br/>(quy hoạch động)"] --> E["So phụ âm đầu,<br/>vần, thanh điệu"]
    E --> F["Trừ điểm theo<br/>mức độ nhầm"]
    F --> G["Kết quả, lỗi<br/>và mẹo sửa"]
  end
  R1 --> R2
  style R1 fill:none,stroke:none
  style R2 fill:none,stroke:none
```

*Hình 14. Quy trình chấm phát âm trên máy*

**Căn chỉnh trước khi so.** Nếu người học đọc thiếu chữ đầu, ví dụ đọc "hǎo" thay vì "nǐ hǎo", so theo vị trí sẽ báo sai cả hai âm tiết. Hàm `_alignSyllables` dùng quy hoạch động (cùng họ với thuật toán Levenshtein) để ghép "hǎo" với "hǎo" và chỉ báo thiếu "nǐ".

**Trừ điểm theo mức độ.** Không phải lỗi nào cũng nặng như nhau. Nhóm lập bảng các cặp âm người Việt hay nhầm; nhầm trong cặp này bị trừ nhẹ hơn (rút gọn từ `offline_pronunciation_engine.dart`):

```dart
if (expected.initial != actual.initial) {
  errors.add(PronunciationError.initial);
  if (_confusableInitials[expected.initial]?.contains(actual.initial) == true) {
    initialPen = 15.0;     // cặp dễ nhầm: zh/z, sh/s, l/n...
  } else {
    initialPen = 40.0;     // sai hẳn
  }
}
// ... tương tự với vần: 15 hoặc 40
if (expected.tone != actual.tone) {
  errors.add(PronunciationError.tone);
  if ((expected.tone == 2 && actual.tone == 3) || (expected.tone == 3 && actual.tone == 2)) {
    tonePen = 35.0;        // thanh 2 và thanh 3 hay lẫn nhau
  } else {
    tonePen = 50.0;
  }
}
// ... sai cả phụ âm đầu lẫn vần thì âm tiết được 0 điểm, còn lại:
final wordPenalty = initialPen * 0.40 + finalPen * 0.40 + tonePen * 0.50;
score = max(0.0, 100.0 - wordPenalty);
```

Mỗi âm tiết được tô xanh, vàng hoặc đỏ theo điểm và loại lỗi, kèm mẹo phát âm tương ứng trong 33 mẹo nhóm đã soạn.

**Tự chuyển từ online về offline.** `HybridPronunciationScorer` thử chấm bằng Azure qua server trước; nếu chưa cấu hình, mất mạng hoặc lỗi thì gọi bộ chấm trên máy. Hai bộ chấm trả về cùng một kiểu `PronunciationResult`, nên màn hình không cần biết kết quả đến từ đâu và chỉ ghi nguồn chấm.

**Giới hạn cần nói rõ.** Bộ chấm offline chỉ biết *chữ mà bộ nhận dạng trả về*. Bộ nhận dạng thường tự sửa về từ gần đúng, nên lỗi thanh điệu nhẹ có thể không bị phát hiện. Đây là lý do nhóm thiết kế thêm chế độ online chấm trực tiếp từ âm thanh.

### 3.1.3. Kiểm tra từng nét viết Hán tự

**Ý tưởng.** Mỗi nét mẫu trong Make Me a Hanzi có một đường trung tâm (*median*). Khi người học nhấc tay, nét vừa vẽ được so với đường trung tâm của nét *đáng lẽ phải viết*.

Các bước trong `StrokeMatcher`:

1. **Chuẩn hóa.** Tọa độ chạm được đổi về hệ 1024 x 1024, nên kết quả không phụ thuộc kích thước màn hình.
2. **Lấy mẫu lại.** Nét vẽ và nét mẫu cùng được chia thành 32 điểm cách đều. Viết nhanh hay chậm không ảnh hưởng.
3. **Đo bốn đại lượng**: khoảng cách hai đầu nét, khoảng cách trung bình, khoảng cách Fréchet (độ giống nhau về hình dáng) và cosin góc hướng đi.
4. **Phân loại** theo thứ tự ở đoạn mã sau (rút gọn từ `stroke_matcher.dart`; bản đầy đủ trả kèm các số đo):

```dart
final forward = _evaluate(userResampled, userLen, expectedResampled, expectedLen);
if (forward.passes) return StrokeMatchStatus.matched;            // đúng nét

final reversedUser = userResampled.reversed.toList(growable: false);
final reversed = _evaluate(reversedUser, userLen, expectedResampled, expectedLen);
if (clearlyReversed) return StrokeMatchStatus.wrongDirection;    // viết ngược hướng

for (var j = 0; j < strokes.medians.length; j++) {               // khớp với nét khác của chữ?
  if (j == expectedIndex) continue;
  final candidate = _evaluate(userResampled, userLen, otherResampled, otherLen);
  if (candidate.passes) bestOtherIndex = j;
}
if (bestOtherIndex != null) return StrokeMatchStatus.wrongOrder; // đúng nét nhưng sai thứ tự
return StrokeMatchStatus.offPath;                                // lệch vị trí hoặc hình dáng
```

Nhờ phân loại như vậy, ứng dụng nói được "nét này viết ngược hướng" thay vì chỉ "sai". Mỗi nét sai trừ từ 8 đến 20 điểm tùy số nét của chữ, mỗi lần xin gợi ý trừ 5 điểm.

Phần vẽ dùng `CustomPainter`: lưới chữ Mễ hoặc chữ Điền, nét mờ phía dưới, nét người dùng và hoạt ảnh nét mẫu là các lớp riêng.

### 3.1.4. Lưu trữ và đồng bộ offline-first

**Nguyên tắc.** Mọi kết quả được ghi xuống SQLite **trước**, giao diện cập nhật ngay, sau đó mới thử gửi lên server. Người học không bao giờ phải chờ mạng.

```mermaid
%% Hình 15. Ghi dữ liệu khi mất mạng và đồng bộ khi có mạng lại
%% width: 15.5cm
sequenceDiagram
  participant M as Màn hình
  participant P as ProgressService
  participant Q as SQLite (sync_outbox)
  participant S as Server
  M->>P: record(sự kiện)
  P->>Q: lưu sự kiện + xếp hàng gửi
  P-->>M: streak, XP cập nhật ngay
  Q-xS: gửi thất bại (mất mạng)
  Note over Q: giữ nguyên, thử lại sau 2s, 4s, 8s... tối đa 5 phút
  Note over Q,S: Có mạng trở lại hoặc mở lại ứng dụng
  Q->>S: POST /events (cả lô, kèm UUID)
  S->>S: bỏ qua mã đã có, tính lại XP và streak
  S-->>Q: thành công
  Q->>Q: xóa khỏi hàng đợi
```

*Hình 15. Ghi dữ liệu khi mất mạng và đồng bộ khi có mạng lại*

Hai hàm chính trong `sqlite_outbox.dart`:

```dart
Future<void> enqueue(OutboxItem item) async {
  await db.insert('sync_outbox', {
    'id': item.id,
    'kind': item.kind,
    'payload': jsonEncode(item.payload),
    'created_at': item.createdAt.toUtc().toIso8601String(),
    'attempts': item.attempts,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  _emitCount(await pendingCount());
  unawaited(flush());        // lưu xong mới thử gửi, không bắt giao diện chờ
}

static Duration defaultBackoff(int attempts) {       // 2s, 4s, 8s... tối đa 5 phút
  if (attempts <= 0) return Duration.zero;
  final exponent = (attempts - 1).clamp(0, 10);
  final duration = Duration(seconds: 2 * (1 << exponent));
  return duration > maxBackoff ? maxBackoff : duration;
}
```

Ba điểm bảo đảm tính đúng đắn:

- **Không mất dữ liệu:** hàng đợi nằm trong SQLite nên tắt ứng dụng vẫn còn. Khi gửi được một mục, các mục đang chờ vì mất kết nối được gửi ngay, không đợi hết giờ thử lại.
- **Không ghi trùng:** server bỏ qua sự kiện có UUID đã tồn tại.
- **Không cộng điểm sai:** XP của bài học do server quyết định và chỉ thưởng một lần cho mỗi bài; chuỗi ngày học được tính lại theo múi giờ của người dùng. Hai yêu cầu đến cùng lúc được xếp lần lượt bằng khóa dòng trong PostgreSQL.

### 3.1.5. Ôn tập ngắt quãng với thuật toán SM-2

Mỗi từ sinh ba thẻ: nhìn chữ Hán nhớ nghĩa, nghe âm chọn chữ Hán, nhìn pinyin viết chữ. Trả lời xong mỗi thẻ, người học tự đánh giá mức nhớ, tương ứng chất lượng *q* từ 0 đến 5. Hệ số dễ mới tính theo công thức:

EF' = EF + 0,1 − (5 − q) × (0,08 + (5 − q) × 0,02), không nhỏ hơn 1,3.

Cách tính khoảng cách ngày ôn (rút gọn từ `sm2.dart`):

```dart
final passed = quality >= 3;
final repetitions = passed ? previous.repetitions + 1 : 0;   // quên thì học lại từ đầu
final intervalDays = !passed
    ? 1
    : switch (repetitions) {
        1 => 1,                                              // lần đầu: ngày mai
        2 => 6,                                              // lần hai: 6 ngày
        _ => (previous.intervalDays * easeFactor).round(),   // về sau: giãn dần
      };
```

Hàm này là hàm thuần (cùng đầu vào luôn cho cùng kết quả), nên kiểm thử được mọi trường hợp mà không cần giao diện hay CSDL. Từ nào càng nhớ tốt thì càng lâu mới gặp lại; từ nào quên thì quay lại ngay ngày hôm sau.

### 3.1.6. Mở khóa lộ trình và cá nhân hóa

Bài kế tiếp mở khi bài trước đạt từ 70 điểm; điểm từ 85 được hai sao, từ 95 được ba sao. Bài kiểm tra đầu vào xếp người học vào một trong ba bậc và mở khóa phần đã biết, để không phải học lại từ đầu.

Kế hoạch học hôm nay ở Trang chủ gộp bốn nguồn: bài tiếp theo trên lộ trình, số thẻ đến hạn, các chữ Hán viết dưới 70 điểm ở lần gần nhất, và điểm ngữ pháp hay sai. Đây là phần trả lời câu hỏi "hôm nay học gì".

## 3.2. Demo giao diện (UI Gallery)

Toàn bộ ảnh trong mục này chụp từ ứng dụng chạy trên điện thoại Samsung Galaxy Note 9 (Android 10), nối với server FastAPI chạy trên máy tính của nhóm. Các ảnh được xếp theo ca sử dụng ở Bảng 7; trong mỗi hình, thứ tự các màn là từ trái sang phải.

### 3.2.1. Tài khoản và cài đặt (UC01, UC02, UC13)

![Hình 16. Đăng nhập, đăng ký và quên mật khẩu](images/ui-tai-khoan.jpg)<!-- width=15.5cm -->

*Hình 16. Đăng nhập, đăng ký và quên mật khẩu*

Ba màn dùng chung một bố cục: tiêu đề, khung nhập liệu và một nút chính. Lỗi nhập sai (email không hợp lệ, mật khẩu dưới 8 ký tự) hiện ngay dưới ô tương ứng. Người dùng có thể bỏ qua bước này để xem trước bài học.

![Hình 17. Hồ sơ cá nhân và hai phần của màn cài đặt](images/ui-ho-so.jpg)<!-- width=15.5cm -->

*Hình 17. Hồ sơ cá nhân và hai phần của màn cài đặt*

Hồ sơ cho phép đổi tên hiển thị, ảnh đại diện và mục tiêu số phút học mỗi ngày. Màn cài đặt có hai chế độ chấm phát âm, giờ nhắc học hằng ngày và cảnh báo sắp mất chuỗi ngày học.

### 3.2.2. Trang chủ

![Hình 18. Trang chủ của người mới, của người đã học và phần tính năng](images/ui-trang-chu.jpg)<!-- width=15.5cm -->

*Hình 18. Trang chủ của người mới, của người đã học và phần tính năng*

Trang chủ trả lời câu hỏi "hôm nay học gì". Người mới thấy lời mời làm bài kiểm tra đầu vào. Người đã học thấy bài tiếp theo, số thẻ đến hạn và những chữ Hán viết chưa tốt để bấm vào ôn ngay.

### 3.2.3. Kiểm tra đầu vào (UC03)

![Hình 19. Câu hỏi nghe, giải thích sau khi trả lời và kết quả](images/ui-dau-vao.jpg)<!-- width=15.5cm -->

*Hình 19. Câu hỏi nghe, giải thích sau khi trả lời và kết quả*

Mỗi câu có giải thích ngay sau khi chọn. Kết quả tách theo ba phần Pinyin, HSK 1, HSK 2 và cho biết bắt đầu từ bài nào.

### 3.2.4. Lộ trình, bài học và kiểm tra cuối chặng (UC04, UC05)

![Hình 20. Bản đồ lộ trình, chi tiết bài học và chi tiết từ vựng](images/ui-lo-trinh.jpg)<!-- width=15.5cm -->

*Hình 20. Bản đồ lộ trình, chi tiết bài học và chi tiết từ vựng*

Trên bản đồ, màu xanh lá là bài đã đạt kèm số sao, xanh dương là bài đang học, xám là bài còn khóa. Chi tiết bài học có từ vựng, ngữ pháp, hội thoại và lối vào các bài luyện.

![Hình 21. Luyện tập cuối bài, bài kiểm tra cuối chặng và kết quả](images/ui-kiem-tra.jpg)<!-- width=15.5cm -->

*Hình 21. Luyện tập cuối bài, bài kiểm tra cuối chặng và kết quả*

Bài kiểm tra cuối chặng gồm 12 câu làm trong 8 phút, có bốn dạng theo đề HSK: nghe rồi chọn, đọc đúng/sai, chọn pinyin cho chữ Hán và điền từ. Đạt từ 70% thì mở chặng tiếp theo và được thưởng 50 XP.

### 3.2.5. Luyện phát âm (UC06)

![Hình 22. Đang nghe, kết quả chấm và chi tiết từng âm tiết](images/ui-phat-am.jpg)<!-- width=15.5cm -->

*Hình 22. Đang nghe, kết quả chấm và chi tiết từng âm tiết*

Trong lúc thu âm, ứng dụng hiện ngay chữ nghe được. Kết quả nêu điểm tổng, điểm từng âm tiết và chỉ ra sai ở phụ âm đầu, vần hay thanh điệu, kèm mẹo sửa cho người Việt.

### 3.2.6. Luyện viết Hán tự (UC07)

![Hình 23. Xem thứ tự nét, báo sai thứ tự và kết quả viết chữ 你](images/ui-luyen-viet.jpg)<!-- width=15.5cm -->

*Hình 23. Xem thứ tự nét, báo sai thứ tự và kết quả viết chữ 你*

Khi viết sai thứ tự, ứng dụng bỏ nét vừa viết, báo lỗi và tô nổi nét cần viết. Viết đủ nét thì hiện điểm, số lỗi và số lần xin gợi ý.

### 3.2.7. Flashcard (UC08)

![Hình 24. Ba loại thẻ: nhớ nghĩa, nghe chọn chữ và viết chữ](images/ui-flashcard.jpg)<!-- width=15.5cm -->

*Hình 24. Ba loại thẻ: nhớ nghĩa, nghe chọn chữ và viết chữ*

Trả lời xong, người học chọn một trong bốn mức Lại, Khó, Tốt, Dễ. Thuật toán SM-2 dùng mức này để tính ngày ôn tiếp theo.

### 3.2.8. Trợ lý AI ôn bài (UC09, UC10)

![Hình 25. Mở đầu theo tình huống, đang phân tích và kết quả trong khung chat](images/ui-chat-ai.jpg)<!-- width=15.5cm -->

*Hình 25. Mở đầu theo tình huống, đang phân tích và kết quả trong khung chat*

Trong ảnh, người học nói câu 你好我是很好. Ứng dụng nhận dạng câu, chấm phát âm và phân tích ngữ pháp cùng lúc; nhãn dưới câu cho biết có 2 lỗi, 75 điểm. AI vẫn trả lời để hội thoại không bị ngắt.

![Hình 26. Phân tích ngữ pháp, danh sách lỗi và tổng kết phiên](images/ui-ngu-phap.jpg)<!-- width=15.5cm -->

*Hình 26. Phân tích ngữ pháp, danh sách lỗi và tổng kết phiên*

Bấm vào nhãn điểm sẽ mở bảng phân tích: câu chuẩn, thành phần câu và từng lỗi kèm lý do bằng tiếng Việt. Cuối phiên, ứng dụng gom các lỗi lại.

![Hình 27. Ngữ pháp hay sai và lịch sử trò chuyện](images/ui-on-ngu-phap.jpg)<!-- width=10.2cm -->

*Hình 27. Ngữ pháp hay sai và lịch sử trò chuyện*

Màn Ngữ pháp hay sai liệt kê điểm sai lặp lại, câu đã sai và câu đúng. Bấm "Ôn điểm này cùng AI" để mở một phiên chỉ luyện điểm đó. Dùng đúng lại vài lần thì điểm đó tự rời danh sách.

### 3.2.9. Thống kê, huy hiệu và xếp hạng (UC11, UC12)

![Hình 28. Thống kê phút học, độ chính xác thanh điệu và lịch học](images/ui-thong-ke.jpg)<!-- width=10.2cm -->

*Hình 28. Thống kê phút học, độ chính xác thanh điệu và lịch học*

![Hình 29. Bộ sưu tập huy hiệu và bảng xếp hạng theo tuần](images/ui-huy-hieu.jpg)<!-- width=15.5cm -->

*Hình 29. Bộ sưu tập huy hiệu và bảng xếp hạng theo tuần*

Biểu đồ phút học và độ chính xác của từng thanh giúp người học thấy mình yếu ở đâu. Bảng xếp hạng tính XP của 7 ngày gần nhất hoặc toàn thời gian; các tài khoản trong ảnh là dữ liệu mẫu.

## 3.3. Đánh giá tính đáp ứng (Responsiveness)

### 3.3.1. Cách giao diện tự thích ứng

Flutter đo kích thước bằng điểm ảnh logic (dp), nên cùng một bố cục cho kết quả gần như nhau trên các máy có mật độ điểm ảnh khác nhau. Phần khác biệt về bề rộng, chiều cao và thiết lập của từng máy được xử lý như sau:

**Bảng 12. Cơ chế thích ứng màn hình**

| Tình huống | Cách xử lý trong mã nguồn |
|-----|---------|
| Tai thỏ, thanh điều hướng | Mọi màn đọc `MediaQuery.paddingOf` để chừa đúng phần bị che |
| Màn hình thấp, bàn phím đang mở | Nội dung nằm trong vùng cuộn; ô nhập được đẩy lên trên bàn phím |
| Màn hình rộng | Giới hạn bề rộng: màn tài khoản 440 dp, hồ sơ 420 dp, bong bóng chat 480 đến 520 dp |
| Lưới tính năng và huy hiệu | Số cột tính theo bề rộng: 2 cột trên điện thoại, 3 cột trên máy tính bảng |
| Khung viết chữ | `LayoutBuilder` lấy cạnh ngắn hơn làm cạnh khung vuông, tối đa 600 dp; khi xoay ngang, khung nằm bên trái và phần điều khiển nằm bên phải |
| Nút bấm hẹp | Chữ trong nút tự thu nhỏ cho vừa, không bị cắt bằng dấu ba chấm |
| Lịch học trong thống kê | Cỡ ô tự tính theo bề rộng, từ 12 đến 28 dp; thiếu chỗ thì cuộn ngang |
| Cỡ chữ lớn của hệ thống | Chữ theo thiết lập của máy; chiều cao thẻ và lề biểu đồ tăng theo cỡ chữ |
| Giao diện sáng, tối | Hai bộ màu, tự đổi theo thiết lập của máy |

Khung viết chữ là nơi cần thích ứng nhất, vì nét của người dùng phải khớp với nét mẫu ở mọi cỡ màn hình (rút gọn từ `writing_screen.dart`):

```dart
Expanded(
  child: Center(
    child: LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, box.maxHeight).clamp(160.0, 600.0);
        return buildCanvas(side);        // khung luôn vuông và vừa màn hình
      },
    ),
  ),
)
```

Tọa độ chạm được đổi về hệ tọa độ của dữ liệu nét trước khi so sánh, nên kết quả chấm không phụ thuộc cỡ màn hình. Khi màn hình thấp và khung viết nằm trong vùng cuộn, ngưỡng nhận nét được đặt nhỏ hơn ngưỡng cuộn trang, nhờ đó nét sổ dọc không bị hiểu nhầm thành thao tác cuộn.

### 3.3.2. Kết quả trên các cỡ màn hình

Nhóm kiểm tra bốn cỡ màn hình tiêu biểu: 360 × 640 dp (điện thoại nhỏ), 411 × 823 dp (điện thoại phổ biến), 800 × 1280 dp (máy tính bảng) và 800 × 411 dp (điện thoại xoay ngang). Ảnh chụp trên một máy thật là Samsung Galaxy Note 9; ứng dụng được dựng trong khung có đúng kích thước dp của từng loại máy. Trong Hình 30 và Hình 31, các ảnh giữ cùng tỉ lệ để thấy chênh lệch kích thước thật.

![Hình 30. Trang chủ trên màn hình 360 × 640, 411 × 823 và 800 × 1280 dp](images/man-hinh-trang-chu.jpg)<!-- width=15.5cm -->

*Hình 30. Trang chủ trên màn hình 360 × 640, 411 × 823 và 800 × 1280 dp*

Ở màn 360 dp, lời chào và hai nhãn xuống dòng nhưng không bị cắt. Ở máy tính bảng, lưới tính năng chuyển từ hai sang ba cột và phần Kế hoạch học hôm nay hiện đủ trong một màn hình.

![Hình 31. Màn luyện viết trên màn hình 360 × 640, 800 × 1280 và 800 × 411 dp](images/man-hinh-luyen-viet.jpg)<!-- width=15.5cm -->

*Hình 31. Màn luyện viết trên màn hình 360 × 640, 800 × 1280 và 800 × 411 dp*

Khung viết luôn vuông và lớn nhất có thể. Khi xoay ngang, người học vẫn thấy cả khung viết lẫn các nút mà không phải cuộn trang.

![Hình 32. Trang chủ, thống kê và huy hiệu khi đặt cỡ chữ hệ thống 140%](images/man-hinh-co-chu.jpg)<!-- width=15.5cm -->

*Hình 32. Trang chủ, thống kê và huy hiệu khi đặt cỡ chữ hệ thống 140%*

Với cỡ chữ 140%, chữ dài tự xuống dòng, thẻ cao thêm theo nội dung và nhãn trục biểu đồ không bị vỡ.

Bảng 13 tóm tắt kết quả kiểm tra. Hạn chế còn lại là máy tính bảng mới được tăng số cột và kích thước khung, chưa có bố cục hai khung hiển thị danh sách bên cạnh nội dung chi tiết.

**Bảng 13. Kết quả kiểm tra hiển thị**

| Cấu hình | Màn đã kiểm tra | Kết quả |
|------|--------|-------|
| 360 × 640 dp | Trang chủ, luyện viết, thống kê, huy hiệu, danh sách bài | Đủ nội dung, không tràn chữ |
| 411 × 823 dp, cỡ chữ 140% | Như trên | Chữ xuống dòng, thẻ cao thêm |
| 800 × 1280 dp | Như trên | Lưới ba cột, khung viết lớn hơn |
| 800 × 411 dp (xoay ngang) | Như trên | Khung viết và điều khiển nằm cạnh nhau |


# KẾT LUẬN VÀ HƯỚNG PHÁT TRIỂN

## 1. Kết quả đạt được

Nhóm đã xây dựng được một hệ thống học tiếng Trung chạy trọn vẹn từ ứng dụng đến server, gồm:

- **Ứng dụng Android** với 14 nhóm chức năng, giao diện tiếng Việt, có giao diện sáng và tối, chạy được trên máy thật.
- **Nội dung học** gồm 30 bài, 298 từ vựng, 80 điểm ngữ pháp, 15 câu kiểm tra đầu vào và 24 câu kiểm tra cuối chặng.
- **Ba chức năng nổi bật** đều hoạt động với dữ liệu thật: chấm phát âm đến từng âm tiết ngay trên máy, kiểm tra từng nét viết Hán tự, và trợ lý AI trò chuyện kèm phân tích ngữ pháp.
- **Server REST API** có xác thực JWT, tài liệu Swagger, đồng bộ dữ liệu không ghi trùng.
- **Kiểm thử tự động** gồm 425 ca cho ứng dụng và 206 ca cho server, bao phủ engine chấm phát âm, thuật toán kiểm tra nét, SM-2, đồng bộ và API.

Về kiến thức, qua đề tài các thành viên nắm được cách tổ chức một ứng dụng Flutter nhiều chức năng, quản lý trạng thái bất đồng bộ bằng Riverpod, vẽ và xử lý cử chỉ bằng CustomPainter, thiết kế dữ liệu offline-first, và cách đưa mô hình ngôn ngữ lớn vào ứng dụng sao cho kết quả luôn đúng cấu trúc và có phương án dự phòng.

## 2. Hạn chế

- **Chưa triển khai lên Internet.** Server đã đóng gói bằng Docker Compose và có cấu hình Nginx, nhưng mới chạy trong mạng nội bộ của nhóm.
- **Chưa bật chấm phát âm online.** Phần gọi Azure AI Speech đã viết xong nhưng nhóm chưa có khóa dịch vụ, nên hiện mọi lần chấm dùng engine trên máy. Vì vậy cũng chưa có số liệu so sánh offline với Azure.
- **Chấm offline phụ thuộc bộ nhận dạng giọng nói của máy.** Bộ nhận dạng trả về chữ chứ không trả về âm thanh đã phân tích, nên thanh điệu được suy ra từ chữ nhận được. Máy có thể tự "sửa" một câu đọc chưa chuẩn thành từ đúng.
- **Phân tích của AI có thể sai.** Ứng dụng luôn ghi chú để người học đối chiếu với bài học.
- **Mã OTP quên mật khẩu chưa gửi qua email**, vì chưa cấu hình máy chủ thư. Ở bản phát triển, mã được ghi trong nhật ký server.
- **Chưa thử nghiệm với nhóm 15 người dùng** như đề cương đặt ra.
- **Máy tính bảng chưa có bố cục riêng.** Lưới và khung viết đã tự mở rộng, nhưng chưa có dạng hai khung danh sách và chi tiết (xem mục 3.3).

## 3. Hướng phát triển

1. Triển khai server lên máy chủ có tên miền và HTTPS, cấu hình gửi email, phát hành bản thử nghiệm qua Google Play.
2. Bật chấm phát âm online, thu mẫu giọng của người học thật và so sánh hai cách chấm để chỉnh lại trọng số.
3. Phân tích cao độ trực tiếp từ âm thanh để vẽ đường thanh điệu của người học cạnh đường mẫu.
4. Mở rộng nội dung lên HSK 3 đến HSK 6; cho giáo viên tự soạn bài.
5. Nhận dạng chữ viết tay để tra từ; hội thoại tự do với AI bằng giọng nói.
6. Thêm bố cục hai cột cho máy tính bảng và phát hành trên iOS.

# PHỤ LỤC. TIẾN ĐỘ THỰC HIỆN

Nhóm chia công việc thành các issue trên GitHub, mỗi issue làm trên một nhánh riêng và hợp nhất bằng Pull Request sau khi được kiểm tra. Ngày trong các bảng dưới đây là ngày hợp nhất vào nhánh chung `nhom/nhom11-65ktpm`, năm 2026.

**Bảng 14. Đối chiếu tiến độ thực tế với đề cương theo từng tính năng**

| Mã | Tính năng theo đề cương | Thực tế | Trạng thái | Hợp nhất |
|:-:|-------|----------|:---:|:---:|
| MT1 | Lộ trình học đến HSK 2, mở khóa theo kết quả | 2 chặng, 30 bài, mở khóa từ 70 điểm, xếp hạng 1 đến 3 sao | Hoàn thành | 26/11, 30/11 |
| MT2 | Khoảng 300 từ có âm Hán Việt, ví dụ | 298 từ, 80 điểm ngữ pháp | Hoàn thành | 27/11 |
| MT3 | Tài khoản trên server | Đăng ký, đăng nhập, đăng xuất, đổi hồ sơ; quên mật khẩu bằng OTP chưa gửi qua email | Hoàn thành phần lớn | 30/11 |
| MT4 | Luyện phát âm, chấm theo âm đầu, vần, thanh | Chấm trên máy, phản hồi từng âm tiết, 33 mẹo; chấm online đã viết, chưa có khóa dịch vụ | Hoàn thành phần lớn | 26/11 – 29/11 |
| MT5 | Luyện viết Hán tự | 434 chữ, ba chế độ, kiểm tra từng nét | Hoàn thành | 29/11, 30/11 |
| MT6 | Trợ lý ôn bài AI | Trò chuyện theo bài, câu mẫu, phân tích ngữ pháp, tổng kết; bổ sung chấm phát âm trong chat và ôn ngữ pháp hay sai | Hoàn thành, vượt đề cương | 21/11, 27/12, 28/12 |
| MT7 | Flashcard SM-2 | Ba loại thẻ, bốn mức tự đánh giá | Hoàn thành | 29/11 |
| MT8 | Kiểm tra ngắn dạng HSK | Hai bài cuối chặng, mỗi bài 12 câu, bốn dạng câu hỏi | Hoàn thành | 30/11 |
| MT9 | Tạo động lực | Streak, mục tiêu ngày, thống kê, nhắc học, gợi ý theo lỗi hay sai | Hoàn thành | 29/11, 30/11 |
| MT10 | Đồng bộ offline-first | Hàng đợi SQLite, chống ghi trùng bằng UUID, kéo dữ liệu khi đăng nhập | Hoàn thành | 29/11, 30/11 |
| MT11 | Server, PostgreSQL, JWT | 30 điểm cuối API, 21 bảng, xoay vòng refresh token | Hoàn thành | 21/11 |
| MT12 | Bảng xếp hạng, huy hiệu | Xếp hạng tuần theo XP, 16 huy hiệu | Hoàn thành | 30/11 |
| MT13 | Docker, HTTPS, kiểm thử tự động | Docker Compose và Nginx chạy nội bộ; 631 ca kiểm thử; chưa đưa lên Internet | Hoàn thành một phần | 21/11 – 28/12 |

**Bảng 15. Các mốc thực hiện**

| Giai đoạn | Công việc đã hợp nhất | Phụ trách chính |
|:--:|------------|------|
| 21/11 | Khung ứng dụng, bộ giao diện chung; khung server, CSDL, JWT, Docker; trợ lý AI phiên bản đầu và màn phân tích ngữ pháp | Phúc |
| 26/11 – 29/11 | Thu âm, nhận dạng, TTS, tra pinyin, engine chấm phát âm, màn luyện phát âm và phản hồi | Khanh |
| 27/11 – 29/11 | 298 từ vựng, định dạng và nạp bài học, các màn bài học, flashcard SM-2, mẹo phát âm và 56 ca kiểm thử engine | Hoa |
| 29/11 – 30/11 | CSDL SQLite, màn tài khoản, đồng bộ, luyện viết Hán tự, nhắc học và xếp hạng | Đệ |
| 26/11 – 30/11 | Bản đồ lộ trình, kiểm tra đầu vào, Trang chủ, bài kiểm tra cuối chặng, thống kê, huy hiệu | Bảo |
| 30/11 | Kiểm thử toàn hệ thống, kịch bản demo | Cả nhóm |
| 27/12 – 28/12 | Rà soát luồng học, hoàn thiện AI; chấm phát âm trong chat và màn Ngữ pháp hay sai | Phúc |

**Bảng 16. Những điểm khác so với đề cương**

| Nội dung | Theo đề cương | Thực tế và lý do |
|-----|-----|---------|
| Mô hình AI | Claude API | Nhóm dùng Nemotron qua giao diện tương thích OpenAI; server vẫn hỗ trợ Claude, đổi mô hình chỉ cần sửa cấu hình |
| Chấm phát âm online | Dùng Azure khi có mạng | Mã đã có, chưa có khóa dịch vụ; ứng dụng tự dùng bộ chấm trên máy |
| Triển khai | Internet, có HTTPS | Mới chạy nội bộ bằng Docker Compose |
| Tải bài học theo phiên bản | `GET /api/lessons?since_version=` | Chưa lọc theo phiên bản; ứng dụng tải lại toàn bộ 30 bài |
| Khảo sát người dùng | Tối thiểu 15 người | Chưa thực hiện; các chức năng được kiểm tra bằng kiểm thử tự động và chạy trên máy thật |
| So sánh offline với Azure | Có số liệu so sánh | Chưa thực hiện vì chưa có khóa dịch vụ |
| Trợ lý AI | Trò chuyện, phân tích ngữ pháp | Làm thêm: chấm phát âm câu nói trong chat, màn Ngữ pháp hay sai, lịch sử trò chuyện |

**Bảng 17. Vị trí mã nguồn của từng chức năng**

| Chức năng | Mã nguồn chính | Kiểm thử |
|-----|---------|--------------|
| Tài khoản, cài đặt (MT3) | `features/auth/`; server: `routes/auth.py`, `routes/me.py` | `auth_screens_test.dart`, `test_auth.py`, `test_me.py` |
| Trang chủ, kế hoạch ngày (MT9) | `features/home/`; server: `routes/daily_plan.py` | `home_dashboard_test.dart`, `test_daily_plan_api.py` |
| Lộ trình, bài học (MT1, MT2) | `features/roadmap/`, `features/lessons/`; dữ liệu: `data/lessons/` | `roadmap_stage_map_test.dart`, `lesson_feature_test.dart`, `test_path_logic.py` |
| Kiểm tra đầu vào, cuối chặng (MT8) | `features/placement/`, `features/stage_quiz/` | `placement_evaluator_test.dart`, `stage_quiz_evaluator_test.dart` |
| Luyện phát âm (MT4) | `features/pronunciation/engine/` | `pronunciation_engine_test.dart`, `pronunciation_test_cases_test.dart` |
| Luyện viết Hán tự (MT5) | `features/writing/domain/stroke_matcher.dart` | `stroke_matcher_test.dart`, `writing_screen_test.dart` |
| Trợ lý AI, ngữ pháp hay sai (MT6) | `features/ai_chat/`; server: `services/ai/` | `ai_chat_controller_test.dart`, `grammar_review_test.dart`, `test_ai_api.py` |
| Flashcard SM-2 (MT7) | `features/flashcard/domain/sm2.dart` | `sm2_test.dart`, `local_srs_service_test.dart` |
| Đồng bộ offline-first (MT10) | `core/storage/`; server: `routes/sync.py`, `routes/events.py` | `sqlite_outbox_test.dart`, `test_sync_api.py`, `test_events.py` |
| Thống kê, huy hiệu, xếp hạng (MT9, MT12) | `features/statistics/`, `features/badges/`, `features/leaderboard/` | `statistics_screen_test.dart`, `badges_test.dart`, `test_leaderboard_api.py` |
| Nhắc học (MT9) | `features/notifications/` | `notification_logic_test.dart` |

Đường dẫn mã ứng dụng tính từ `src/app/lib/`, mã server tính từ `src/server/app/` (tệp `routes/` nằm trong `api/`). Kiểm thử nằm trong `src/app/test/` và `src/server/tests/`.

# TÀI LIỆU THAM KHẢO

\[1\] Google, "Flutter documentation". <https://docs.flutter.dev>

\[2\] Google, "Dart documentation". <https://dart.dev/guides>

\[3\] R. Rousselet, "Riverpod documentation". <https://riverpod.dev>

\[4\] Flutter team, "go_router package". <https://pub.dev/packages/go_router>

\[5\] Tekartik, "sqflite package". <https://pub.dev/packages/sqflite>

\[6\] S. Ramírez, "FastAPI documentation". <https://fastapi.tiangolo.com>

\[7\] The PostgreSQL Global Development Group, "PostgreSQL 16 Documentation". <https://www.postgresql.org/docs/16/>

\[8\] M. Jones, J. Bradley, N. Sakimura, "JSON Web Token (JWT)", RFC 7519, IETF, 2015.

\[9\] WHATWG, "Server-sent events", *HTML Living Standard*. <https://html.spec.whatwg.org/multipage/server-sent-events.html>

\[10\] P. A. Woźniak, "Application of a computer to improve the results obtained in working with the SuperMemo method" (thuật toán SM-2), 1990. <https://super-memory.com/english/ol/sm2.htm>

\[11\] V. I. Levenshtein, "Binary codes capable of correcting deletions, insertions, and reversals", *Soviet Physics Doklady*, vol. 10, no. 8, pp. 707–710, 1966.

\[12\] T. Eiter, H. Mannila, "Computing Discrete Fréchet Distance", Technical Report CD-TR 94/64, Technische Universität Wien, 1994.

\[13\] S. Kishore, "Make Me a Hanzi: dữ liệu nét và thứ tự nét chữ Hán". <https://github.com/skishore/makemeahanzi>

\[14\] MDBG, "CC-CEDICT: từ điển Trung - Anh mở". <https://cc-cedict.org>

\[15\] Microsoft, "Pronunciation assessment, Azure AI Speech documentation". <https://learn.microsoft.com/azure/ai-services/speech-service/how-to-pronunciation-assessment>

\[16\] NVIDIA, "Nemotron: họ mô hình ngôn ngữ mở". <https://developer.nvidia.com/nemotron>

\[17\] Docker Inc., "Docker Compose documentation". <https://docs.docker.com/compose/>
