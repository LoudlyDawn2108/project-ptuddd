# Kế hoạch kiểm thử hệ thống (E2E) ChaiLish

Issue: #34. Kế hoạch này kiểm thử liên thông giữa app Flutter và FastAPI backend trước buổi nghiệm thu: từng tính năng được chạy trên máy thật, nối với server thật, theo đúng luồng người học dùng.

Tài liệu liên quan:
- [Kịch bản demo nghiệm thu](kich-ban-demo.md)
- [Checklist nộp bài & nghiệm thu](checklist-nghiem-thu.md)
- [Làm việc song song](lam-viec-song-song.md) (menu dev, bản giả / bản thật)
- [Hướng dẫn setup](huong-dan-setup.md), [Triển khai Docker](trien-khai-docker.md)

---

## 1. Phạm vi

**Kiểm thử:**
- Luồng chính của 5 lát dọc: tài khoản và đồng bộ (Đệ), bài học và flashcard (Hoa), phát âm (Khanh), lộ trình, kiểm tra, trang chủ, thống kê, huy hiệu (Bảo), trợ lý AI (Phúc).
- Liên thông app ↔ server: đăng nhập JWT, đồng bộ sự kiện học tập, lộ trình, chấm phát âm online, trợ lý AI.
- Học offline rồi đồng bộ lại (Outbox).
- Bảo vệ dữ liệu: API cần token, người này không đọc được dữ liệu người kia.

**Không kiểm thử trong đợt này:**
- iOS (đề tài chỉ làm Android).
- Hiệu năng / tải lớn trên server.
- Độ chính xác tuyệt đối của Azure và mô hình AI (chỉ kiểm tra app gọi đúng và hiển thị đúng kết quả trả về).

## 2. Môi trường

| Thành phần | Cấu hình |
|---|---|
| Server | Nhánh `nhom/nhom11-65ktpm` mới nhất. `alembic upgrade head && python -m scripts.seed_dev --reset`, chạy `uvicorn` hoặc Docker Compose (`docs/trien-khai-docker.md`). |
| App | Bản debug build từ cùng commit với server, chạy trên **máy Android thật** (cần micro và gói giọng nói tiếng Trung). Máy ảo chỉ dùng cho luồng không cần micro. |
| Kết nối | Máy thật: `adb reverse tcp:8000 tcp:8000` rồi `--dart-define=API_BASE_URL=http://localhost:8000/api`. |
| Tài khoản | `demo@chailish.dev` (có 30 ngày tiến độ) và `new@chailish.dev` (mới tinh), mật khẩu chung `Demo12345`. Đăng ký thêm tài khoản mới khi test luồng đăng ký. |
| Khoá dịch vụ | Cấu hình trợ lý AI (`AI_PROVIDER=openai`, `OPENAI_*`, dùng Nemotron) và `AZURE_SPEECH_KEY` (chấm online, tuỳ chọn) đặt trong `src/server/.env` trên máy chạy server. **Không commit `.env`.** Thiếu khoá thì ghi rõ trong kết quả là test ở chế độ dự phòng. |

**Trạng thái đầu giống nhau cho mọi người:** trước mỗi đợt test chạy `python -m scripts.seed_dev --reset`, trong app vào menu dev (nút cờ lê) → **Xoá trên máy**, rồi đăng nhập lại.

**Hai chế độ:** mỗi tính năng chạy một lần bằng bản giả (`flutter run --dart-define=FAKE_DATA=true`) và một lần bằng bản thật. Mục *Hợp đồng giữa các tính năng* trong menu dev cho biết hợp đồng nào đang **GIẢ** / **THẬT**: chụp lại mỗi tuần và dán vào issue #34 để theo dõi tiến độ tích hợp.

## 3. Tiêu chí vào / ra

**Bắt đầu một đợt test khi:**
- `bash nhom11-65ktpm/scripts/ci.sh` xanh trên commit được test (pytest, `flutter analyze`, `flutter test`).
- Server seed được, app build và cài được trên máy thật.

**Kết thúc, đủ điều kiện nghiệm thu khi:**
- 100% ca mức **P1** (mục 6) đạt trên bản thật.
- Không còn bug mức **Nghiêm trọng** hoặc **Cao** đang mở.
- 4 kịch bản demo trong [kich-ban-demo.md](kich-ban-demo.md) chạy trọn vẹn 2 lần liên tiếp trên máy dùng để thuyết trình.
- CI xanh trên commit cuối của nhánh nhóm.

## 4. Phân công kiểm thử chéo

Mỗi người test tính năng của người khác, không test tính năng của mình. Người phụ trách sửa bug của tính năng mình.

| Người test | Test tính năng của | Nhóm ca (mục 6) |
|---|---|---|
| Lê Tuấn Khanh | Chu Hữu Đệ | AUTH, SYNC, WRITE, NOTI, RANK |
| Chu Hữu Đệ | Phạm Vũ Ngọc Bảo | PATH, PLACE, QUIZ, HOME, STAT, BADGE |
| Phạm Vũ Ngọc Bảo | Đinh Thị Hoa | LESSON, FLASH |
| Đinh Thị Hoa | Nguyễn Hồng Phúc | AI, SEC |
| Nguyễn Hồng Phúc | Lê Tuấn Khanh | PRON |

Bảo (phụ trách #34) theo dõi tiến độ trên bảng ở mục 8 và nhắc người test / người sửa.

## 5. Ghi nhận và theo dõi bug

Mỗi bug là một issue trên kho `LoudlyDawn2108/project-ptuddd`:
- Nhãn `type:testing` + nhãn thành viên phụ trách (`member:...`).
- Tiêu đề: `[Bug][<Mã ca>] <mô tả ngắn>`, ví dụ `[Bug][PRON-05] Mất mạng giữa lúc chấm thì app treo ở "Đang chấm"`.
- Gán (assign) người phụ trách tính năng, tag người test.
- PR sửa bug ghi `Fixes #<số issue>`. Người test kiểm lại trên bản build mới rồi mới đóng issue.

**Mẫu nội dung issue bug:**

```markdown
**Mã ca:** PRON-05
**Mức độ:** Nghiêm trọng / Cao / Trung bình / Thấp
**Commit / bản build:** <mã commit>
**Máy:** <tên máy, Android x>, chế độ: THẬT / GIẢ, tài khoản: demo@ / new@ / ...

**Các bước tái hiện**
1. ...
2. ...

**Kết quả thực tế:** ...
**Kết quả mong đợi:** ...
**Ảnh / video:** (kéo thả vào đây)
```

**Mức độ:**

| Mức | Ý nghĩa | Ví dụ |
|---|---|---|
| Nghiêm trọng | App crash, mất dữ liệu học tập, lộ dữ liệu người khác, chặn demo | Đồng bộ xong mất lịch sử; đọc được tiến độ người khác |
| Cao | Luồng chính không hoàn thành được, có cách vòng nhưng người học không tự tìm ra | Đạt 80 điểm mà bài sau không mở khóa |
| Trung bình | Sai kết quả hoặc giao diện ở luồng phụ | Thống kê lệch 1 ngày theo múi giờ |
| Thấp | Lỗi chữ, căn lề, màu | Sai chính tả, nút lệch |

## 6. Danh sách ca kiểm thử

**Ưu tiên:** P1 = bắt buộc đạt trước nghiệm thu (nằm trong luồng demo hoặc liên quan dữ liệu), P2 = nên đạt.

**Chế độ:** T = bản thật (server thật), G = bản giả, O = tắt mạng.

### 6.1. Tài khoản (AUTH): Đệ

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| AUTH-01 | P1 | T | Đăng ký email mới, mật khẩu ≥ 8 ký tự | Vào app ở trạng thái đã đăng nhập; `GET /api/me` trả đúng email |
| AUTH-02 | P1 | T | Đăng ký lại bằng email đã có; mật khẩu < 8 ký tự | Báo lỗi rõ ràng bằng tiếng Việt, không tạo tài khoản |
| AUTH-03 | P1 | T | Đăng nhập `demo@`, tắt hẳn app, mở lại | Tự đăng nhập lại, không hỏi mật khẩu |
| AUTH-04 | P2 | T | Nhập sai mật khẩu 6 lần liên tiếp | Từ lần thứ 6 bị chặn tạm thời (giới hạn 5 lần / 15 phút) |
| AUTH-05 | P1 | T | Quên mật khẩu → nhận OTP qua email → đặt mật khẩu mới → đăng nhập bằng mật khẩu mới | Đổi được mật khẩu; OTP cũ / sai bị từ chối |
| AUTH-06 | P2 | T | Để access token hết hạn (30 phút) rồi thao tác tiếp | App tự làm mới token, không văng ra màn đăng nhập |
| AUTH-07 | P1 | T | Sửa hồ sơ: tên hiển thị, ảnh đại diện, mục tiêu phút/ngày | Lưu được, mở lại app vẫn giữ; Trang chủ hiện mục tiêu mới |
| AUTH-08 | P1 | T | Đăng xuất | Về trạng thái khách; dữ liệu của tài khoản cũ không còn hiện trên Trang chủ |
| AUTH-09 | P1 | T | Đăng xuất rồi đăng ký tài khoản khác; sau đó đăng nhập lại tài khoản đầu | Tài khoản mới bắt đầu từ 0 XP, không có thẻ ôn; tài khoản đầu có lại đủ XP, thẻ ôn và bài học tiếp theo |
| AUTH-10 | P2 | O | Mất mạng, học 1 bài rồi bấm Đăng xuất | Hiện cảnh báo còn kết quả chưa đồng bộ; bấm **Ở lại** thì vẫn đăng nhập |

### 6.2. Đồng bộ offline-first (SYNC): Đệ

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| SYNC-01 | P1 | O→T | Đăng nhập, tắt Wi-Fi và dữ liệu di động, học 1 bài + viết 2 chữ + ôn 3 thẻ | Học được bình thường; menu dev: **Outbox đang chờ gửi** tăng |
| SYNC-02 | P1 | O→T | Bật mạng lại | Outbox về 0 trong vòng vài giây; Thống kê / Trang chủ hiện số liệu mới |
| SYNC-03 | P1 | T | Đăng nhập `demo@` trên máy thứ hai (hoặc **Xoá trên máy** rồi đăng nhập lại) | Kéo lại toàn bộ lịch sử: streak, XP, tiến độ lộ trình khớp máy thứ nhất |
| SYNC-04 | P2 | O | Tắt mạng giữa lúc đang gửi Outbox (bật chế độ máy bay ngay sau khi có mạng) | Không mất sự kiện, không gửi trùng; có mạng lại thì gửi nốt |
| SYNC-05 | P2 | T | Ghi cùng sự kiện hai lần (menu dev → **Ghi 1 sự kiện thử** khi mạng chập chờn) | Server không cộng XP hai lần cho cùng một sự kiện |

### 6.3. Bài học & flashcard (LESSON, FLASH): Hoa

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| LESSON-01 | P1 | T | Mở Danh sách bài học → một bài HSK1 | Hiện từ vựng: Hán tự, pinyin có dấu, nghĩa, âm Hán Việt, ví dụ; có nút nghe mẫu |
| LESSON-02 | P1 | T | Mở bài đang khóa | Báo *Bài học đang bị khóa*, giải thích phải đạt bài trước |
| LESSON-03 | P2 | T | Mở chi tiết một từ → nghe mẫu | Đọc đúng tiếng Trung |
| FLASH-01 | P1 | T | Học xong bài → mở Flashcard | Từ của bài vừa học có trong bộ thẻ |
| FLASH-02 | P1 | T | Ôn thẻ, chọn các mức nhớ khác nhau (*Lại · 0–1*, *Khó · 2–3*, *Tốt · 4*, *Dễ · 5*) | Thẻ chọn *Lại* quay lại sớm; thẻ *Dễ* có ngày ôn xa hơn (SM-2) |
| FLASH-03 | P2 | T | Ôn hết thẻ đến hạn | Hiện *Bạn đã ôn xong hôm nay!*; Trang chủ báo 0 thẻ cần ôn |

### 6.4. Phát âm (PRON): Khanh

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| PRON-01 | P1 | T | Server có `AZURE_SPEECH_KEY`, Cài đặt → **Ưu tiên Online**, luyện "你好", đọc đúng | Kết quả ghi nguồn *Azure Speech (Online)*, điểm cao, âm tiết tô xanh |
| PRON-02 | P1 | T | Cùng câu, cố ý đọc sai thanh (nǐ hào) | Âm tiết sai bị tô đỏ, chỉ rõ sai thanh, hiện mẹo phát âm |
| PRON-03 | P1 | O | Tắt mạng, chấm lại | Tự chuyển sang *Engine Offline*, không treo, vẫn có điểm |
| PRON-04 | P1 | T | Cài đặt → **Luôn Offline** | Không gửi âm thanh lên server (`pronunciation_requests` không có dòng mới) |
| PRON-05 | P1 | T | Từ chối quyền micro | Báo cần cấp quyền micro, không ghi âm, không crash |
| PRON-06 | P2 | T | Máy chưa có gói nhận dạng tiếng Trung | Hiện hướng dẫn cài gói; cài xong quay lại bấm mic dùng được ngay |
| PRON-07 | P2 | T | Server thiếu `AZURE_SPEECH_KEY` | Nhãn góc phải hiện *Offline*, tự dùng engine offline, ghi rõ nguồn chấm |
| PRON-08 | P2 | T | Câu có số ("我有3个苹果") | Pinyin mẫu đọc số đúng (sān gè) |

### 6.5. Luyện viết (WRITE): Đệ

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| WRITE-01 | P1 | G/T | Chọn chữ 口 → **Xem lại** | Hoạt ảnh vẽ đúng thứ tự nét |
| WRITE-02 | P1 | G/T | **Tập tô**, tô đúng từng nét | Mỗi nét đúng được chấp nhận, xong chữ hiện *Hoàn thành!* và điểm |
| WRITE-03 | P1 | G/T | Viết nét thứ 2 trước nét thứ 1 | Báo *Sai thứ tự nét!*, nhấp nháy nét đúng |
| WRITE-04 | P1 | G/T | Viết ngược hướng một nét | Báo *Sai hướng nét!* |
| WRITE-05 | P2 | G/T | **Viết tự do** từ trí nhớ, dùng **Gợi ý** 1 lần | Điểm bị trừ theo số lần gợi ý |
| WRITE-06 | P2 | T | Viết một chữ dưới 70 điểm | Chữ đó xuất hiện trong *chữ Hán cần viết lại* ở Trang chủ |

### 6.6. Lộ trình, kiểm tra, trang chủ, thống kê, huy hiệu: Bảo

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| PLACE-01 | P1 | T | Tài khoản `new@` → làm Kiểm tra đầu vào | Có kết quả trình độ, lộ trình mở đến chặng phù hợp; banner đầu vào ở Trang chủ biến mất |
| PATH-01 | P1 | T | Bản đồ lộ trình của `new@` | Bài đầu mở, các bài sau khóa, có % hoàn thành chặng |
| PATH-02 | P1 | T | Hoàn thành bài với điểm ≥ 70 | Bài được đánh dấu xong, có 1–3 sao, bài tiếp theo mở khóa |
| PATH-03 | P1 | T | Hoàn thành bài với điểm < 70 | Bài sau vẫn khóa, báo cần tối thiểu 70 điểm |
| QUIZ-01 | P1 | T | Làm bài kiểm tra cuối chặng | Có câu nghe, đọc, chọn Hán tự; chấm ngay, hiện đáp án và giải thích |
| QUIZ-02 | P1 | T | Đạt ≥ 70% bài cuối chặng | Mở chặng tiếp theo; dưới 70% thì không mở |
| HOME-01 | P1 | T | Trang chủ `demo@` | Lời chào theo giờ, streak, XP, vòng mục tiêu phút; *Kế hoạch học hôm nay* có bài tiếp theo, số thẻ cần ôn, chữ cần viết lại |
| HOME-02 | P1 | T | Bấm từng mục trong Kế hoạch học hôm nay | Mở đúng bài / Flashcard / Luyện viết với đúng chữ; bài kiểm tra chặng mở đúng trình độ (HSK1/HSK2) |
| STAT-01 | P1 | T | Thống kê của `demo@` | Biểu đồ phút học, điểm trung bình, lịch học, độ chính xác theo thanh điệu |
| STAT-02 | P2 | T | Học thêm 5 phút → mở lại Thống kê | Số phút hôm nay tăng đúng |
| BADGE-01 | P2 | T | Đạt điều kiện một huy hiệu (vd. 7 ngày liên tiếp với `demo@`) | Huy hiệu mở, có hiệu ứng nhận huy hiệu |

### 6.7. Thông báo & bảng xếp hạng (NOTI, RANK): Đệ

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| NOTI-01 | P2 | T | Bật *Nhắc Học Hằng Ngày*, chưa học gì trong ngày | Có thông báo lúc 20:00 |
| NOTI-02 | P2 | T | Từ chối quyền thông báo rồi bật nhắc học | Báo cần cấp quyền trong cài đặt thiết bị |
| RANK-01 | P1 | T | Mở Bảng xếp hạng tuần | Có các tài khoản `leaderboard-0x@`, `demo@` đúng thứ hạng theo XP tuần; chỉ hiện tên hiển thị và XP, không hiện email |

### 6.8. Trợ lý AI (AI): Phúc

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| AI-01 | P1 | T | Chi tiết bài học → **Trò chuyện cùng AI** | AI mở đầu đúng chủ đề bài; câu AI có Hán tự, pinyin, nút nghe, bật/tắt nghĩa |
| AI-02 | P1 | T | Trả lời một câu đúng ngữ pháp | Câu trả lời tiếp theo hiện dần (streaming); phân tích báo câu đúng |
| AI-03 | P1 | T | Trả lời câu sai (vd. "我没是学生") | Chỉ ra đoạn sai, cách sửa, loại lỗi, giải thích tiếng Việt |
| AI-04 | P1 | T | Trả lời bằng giọng nói | Nhận dạng thành chữ Hán và gửi được |
| AI-05 | P1 | T | **Kết thúc & tổng kết** | Có điểm, các lỗi ngữ pháp, lịch sử câu trả lời |
| AI-06 | P2 | T | Gửi câu dài hơn 120 ký tự; dùng quá 10 phiên / 40 câu trong ngày | Bị chặn với thông báo rõ ràng |
| AI-07 | P2 | O | Tắt mạng rồi mở trò chuyện | Báo không bắt đầu được phiên, có nút *Thử lại* |

### 6.9. Bảo mật (SEC): Phúc

| Mã | Ưu tiên | Chế độ | Các bước | Kết quả mong đợi |
|---|---|---|---|---|
| SEC-01 | P1 | T | Gọi `GET /api/me`, `/api/path`, `/api/events` không kèm token (Swagger `/docs` hoặc `curl`) | 401 |
| SEC-02 | P1 | T | Dùng token của `new@` gọi `GET /api/ai/conversations/{id}` với phiên của `demo@` | 404 hoặc 403, không trả nội dung |
| SEC-03 | P1 | T | Giải nén APK release, tìm chuỗi khoá Azure / AI | Không có khoá nào trong APK |

## 7. Kiểm thử với người dùng thật

Theo đề cương mục 9.6 và 10: cả nhóm kiểm thử với **tối thiểu 15 người dùng**, nhiều giọng khác nhau, và so sánh kết quả chấm offline với Azure.
- Mỗi thành viên mời 3 người (bạn cùng lớp, người thân). Mỗi người dùng cài bản debug và làm luồng Demo 1 + Demo 2 trong khoảng 10 phút.
- Với mỗi người dùng, đọc cùng 5 câu mẫu ở cả hai chế độ chấm (**Ưu tiên Online** và **Luôn Offline**). Ghi điểm hai bên vào bảng dưới để đưa vào báo cáo và slide.
- Hỏi 3 câu sau buổi dùng: tính năng thích nhất, chỗ khó dùng nhất, có muốn dùng tiếp không (1–5).

| # | Người dùng (viết tắt) | Câu mẫu | Điểm Offline | Điểm Azure | Âm tiết hai bên chấm khác nhau | Góp ý |
|---|---|---|---|---|---|---|
| 1 | | 你好 | | | | |
| 2 | | 谢谢 | | | | |
| 3 | | 我是学生 | | | | |
| 4 | | 你叫什么名字 | | | | |
| 5 | | 今天星期几 | | | | |

Không ghi họ tên đầy đủ, số điện thoại hay email của người dùng thử vào repo.

## 8. Theo dõi tiến độ

Bảng này được cập nhật trực tiếp trên issue #34, sau mỗi đợt test:

| Nhóm ca | Người test | Tổng ca | Đạt | Lỗi | Chưa chạy | Bug đang mở |
|---|---|---|---|---|---|---|
| AUTH, SYNC, WRITE, NOTI, RANK | Khanh | 24 | | | 24 | |
| PATH, PLACE, QUIZ, HOME, STAT, BADGE | Đệ | 11 | | | 11 | |
| LESSON, FLASH | Bảo | 6 | | | 6 | |
| AI, SEC | Hoa | 10 | | | 10 | |
| PRON | Phúc | 8 | | | 8 | |
| **Tổng** | | **59** | | | **59** | |

Đợt kiểm thử chéo bằng tay này chưa thực hiện. Đến 28/12/2026, các chức năng được kiểm tra bằng kiểm thử tự động (425 ca cho app, 206 ca cho server) và chạy thử trên điện thoại Samsung Galaxy Note 9; luồng chính được ghi lại trong [video demo](video/ChaiLish-demo.mp4).

## 9. Kiểm thử tự động

- **Hiện có:** unit test và widget test trong `src/app/test/`, pytest trong `src/server/tests/`, chạy bằng `scripts/ci.sh`. Workflow GitHub Actions (`.github/workflows/ci.yml`) đã viết nhưng chưa bật.
- **Bước tiếp theo:** khi các tính năng ổn định, viết luồng chính bằng `integration_test`: đăng nhập → Trang chủ → mở bài tiếp theo → hoàn thành → bài sau mở khóa. Ưu tiên các ca P1 ở mục 6.6. Trước khi có, dùng checklist thủ công ở mục 6.
