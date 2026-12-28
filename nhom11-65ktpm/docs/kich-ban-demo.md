# Kịch bản demo nghiệm thu ChaiLish

Issue: #34. Bốn phần demo trực tiếp trước hội đồng, tổng khoảng **12 phút**, chạy trên một máy Android thật chiếu màn hình lên máy chiếu. Mỗi phần có lời dẫn, các bước bấm, điều hội đồng cần thấy và phương án dự phòng.

| # | Phần demo | Người demo | Thời lượng |
|---|---|---|---|
| 1 | Luyện phát âm: chấm từng âm tiết ngay trên máy | Lê Tuấn Khanh | 3 phút |
| 2 | Luyện viết chữ Hán, kiểm tra thứ tự nét | Chu Hữu Đệ | 2,5 phút |
| 3 | Trò chuyện và phân tích ngữ pháp với AI | Nguyễn Hồng Phúc | 3,5 phút |
| 4 | Đồng bộ offline-first khi ngắt mạng | Chu Hữu Đệ + Phạm Vũ Ngọc Bảo | 3 phút |

Người dẫn chuyện chính và chuyển phần: Phạm Vũ Ngọc Bảo. Mở đầu demo bằng Trang chủ của tài khoản `demo@` (lời chào, streak, kế hoạch học hôm nay) để hội đồng thấy toàn cảnh, khoảng 30 giây.

---

## 0. Chuẩn bị

### Hôm trước

- [ ] Checkout commit cuối của `nhom/nhom11-65ktpm`, chạy `bash nhom11-65ktpm/scripts/ci.sh`: xanh.
- [ ] Server chạy bằng Docker Compose trên laptop demo (hoặc VPS có HTTPS), `.env` đã cấu hình Trợ lý AI (Nemotron, xem [api-tro-ly-ai.md](api-tro-ly-ai.md)). Gọi thử `GET /api/health`: `status` là `healthy`, `ai_assistant` là `configured`. `pronunciation_online: not_configured` là bình thường khi chưa có `AZURE_SPEECH_KEY`.
- [ ] Build và cài app trên máy demo từ cùng commit. Máy đã cài gói nhận dạng giọng nói tiếng Trung (Cài đặt → Ngôn ngữ → Nhận dạng giọng nói).
- [ ] Chạy trọn 4 phần demo **2 lần liên tiếp** không lỗi (tiêu chí ra ở [kế hoạch E2E](ke-hoach-kiem-thu-e2e.md)).
- [ ] Quay sẵn video dự phòng cho từng phần (mục 5), lưu trên laptop **và** điện thoại.

### 30 phút trước

- [ ] `python -m scripts.seed_dev --reset` để `demo@` có 30 ngày tiến độ, `new@` mới tinh.
- [ ] Trên máy demo: menu dev → **Xoá trên máy** → đăng nhập `demo@chailish.dev` / `Demo12345` → **Kéo từ server**.
- [ ] Mở Luyện Phát Âm, xem nhãn góc phải: *Offline* (chưa có khoá Azure) hoặc *Online (Azure)*. Lời dẫn phần 1 theo đúng nhãn đang hiện.
- [ ] Bấm **Nghe mẫu** một lần: phải nghe được tiếng Trung. Nếu không, cài *Speech Services by Google* từ CH Play.
- [ ] Sạc pin > 80%, bật *Không làm phiền*, tắt thông báo ứng dụng khác, độ sáng tối đa.
- [ ] Mở sẵn: app ở Trang chủ, tab trình duyệt Swagger `/docs` (dự phòng), thư mục video dự phòng.
- [ ] Kiểm tra mạng phòng thi. Mạng yếu thì dùng điểm phát Wi-Fi từ điện thoại khác.
- [ ] Thử micro trong phòng: luyện "你好" một lần.

---

## 1. Luyện phát âm (3 phút)

**Thông điệp:** chấm đến từng âm tiết (phụ âm đầu, vần, thanh điệu) ngay trên máy, luyện đúng từ của bài đang học.

| Bước | Thao tác | Hội đồng cần thấy |
|---|---|---|
| 1 | Bài "Chào hỏi cơ bản" → **Luyện phát âm** → từ "你好" → **Nghe mẫu**, rồi **Chậm 0.7x** | Hán tự, pinyin, nghĩa; TTS đọc tiếng Trung ở hai tốc độ |
| 2 | Bấm micro, đọc đúng "nǐ hǎo" | Sóng âm chạy theo giọng; màn tự cuộn tới kết quả, điểm cao, âm tiết xanh |
| 3 | Đọc một từ khác (vd. "再见") khi màn vẫn đang ở "你好" | Âm tiết sai tô đỏ, chỉ rõ sai phụ âm đầu / vần / thanh, hiện mẹo phát âm |
| 4 | Chạm micro rồi im lặng | App báo *Chưa nghe rõ*, không trừ điểm và không ghi vào tiến độ |
| 5 | (Chỉ khi có khoá Azure) đọc sai thanh "nǐ hào" | Nguồn chấm *Azure Speech (Online)*, "hǎo" đỏ, sai thanh 3 → 4 |

**Lời dẫn gợi ý:**
> "Người Việt hay nhầm thanh 3 với thanh hỏi hoặc thanh nặng. App tách mỗi âm tiết thành phụ âm đầu, vần và thanh. Engine trên máy nhận dạng giọng nói thành chữ Hán, đổi sang pinyin bằng từ điển CC-CEDICT rồi căn chỉnh bằng Levenshtein có trọng số. Hệ thống đã viết sẵn chế độ online: có khoá Azure thì server gửi bản ghi âm đi chấm trực tiếp từ âm thanh. Hai chế độ trả về cùng một định dạng nên màn hình kết quả không đổi."

**Nếu hội đồng hỏi:**
- *Sao chưa chấm online?* Phần gọi Azure đã có trong code, cần khoá dịch vụ trả phí để bật. Chưa có khoá thì app tự dùng engine offline và ghi rõ nguồn chấm.
- *Sai số giữa offline và Azure?* Khi có khoá thì đưa bảng so sánh với người dùng thật ([kế hoạch E2E mục 7](ke-hoach-kiem-thu-e2e.md#7-kiểm-thử-với-người-dùng-thật)).
- *Hạn chế offline?* Engine offline chỉ thấy chữ Hán mà bộ nhận dạng trả về, nên không nghe được âm thanh gốc. Cặp âm dễ nhầm (zh/z...) chỉ bị trừ nhẹ, và âm đọc thừa chưa bị trừ điểm.

## 2. Luyện viết chữ Hán và kiểm tra thứ tự nét (2,5 phút)

**Thông điệp:** kiểm tra từng nét theo thời gian thực: vị trí, hướng, thứ tự.

| Bước | Thao tác | Hội đồng cần thấy |
|---|---|---|
| 1 | Trang chủ → **Luyện Viết Hán Tự** → chọn chữ 口 → **Xem lại** | Hoạt ảnh vẽ 3 nét đúng thứ tự |
| 2 | Chuyển **Tập tô**, tô đúng nét 1 | Nét được chấp nhận |
| 3 | Cố ý viết nét 3 (nét ngang dưới) trước nét 2 | Báo *Sai thứ tự nét!*, nét đúng nhấp nháy gợi ý |
| 4 | Viết một nét ngược hướng | Báo *Sai hướng nét!* |
| 5 | Viết đúng hết → **Viết tự do** chữ 好 từ trí nhớ, dùng **Gợi ý** 1 lần | *Hoàn thành!*, điểm bị trừ vì dùng gợi ý |

**Lời dẫn gợi ý:**
> "Dữ liệu nét lấy từ bộ Make Me a Hanzi. Mỗi nét người học vẽ được lấy mẫu lại thành các điểm cách đều, rồi so với đường trung tâm của nét chuẩn: điểm đầu, điểm cuối, hướng và khoảng cách trung bình. Lệch quá ngưỡng, sai thứ tự hoặc sai hướng thì báo lỗi ngay. Chữ viết dưới 70 điểm sẽ hiện lại trong kế hoạch học hôm nay."

## 3. Trò chuyện và phân tích ngữ pháp với AI (3,5 phút)

**Thông điệp:** AI đóng vai theo đúng bài vừa học, trả lời dần theo thời gian thực, chỉ ra lỗi ngữ pháp cụ thể bằng tiếng Việt.

| Bước | Thao tác | Hội đồng cần thấy |
|---|---|---|
| 1 | Danh sách bài học → bài HSK1 "Chào hỏi cơ bản" → **Trò chuyện cùng AI** | Thẻ *Tình huống* cho biết bạn và AI đóng vai ai; AI mở đầu theo chủ đề bài; câu có Hán tự, pinyin, nút nghe, nút hiện nghĩa |
| 2 | Bấm xem **Câu trả lời mẫu** | Gợi ý câu trả lời dùng từ đã học |
| 3 | Gõ câu sai: `我没是学生` → **Gửi** | Câu tiếp theo của AI hiện dần (streaming), trả lời tiếp được ngay; ít giây sau phân tích hiện dưới câu của mình: lỗi, câu sửa, giải thích tiếng Việt |
| 4 | Trả lời bằng giọng nói một câu đúng | Nhận dạng thành chữ Hán; phân tích báo câu đúng |
| 5 | **Kết thúc & tổng kết** | Điểm phiên, các lỗi cần lưu ý, lịch sử câu trả lời |
| 6 | Bấm biểu tượng đồng hồ | *Lịch sử trò chuyện*: xem lại phiên cũ, mở tiếp phiên đang dở |

**Lời dẫn gợi ý:**
> "Server dựng ngữ cảnh từ chủ đề, từ vựng và điểm ngữ pháp người học đã học tới bài này, rồi gọi mô hình Nemotron của NVIDIA qua API tương thích OpenAI. Câu trả lời được stream về để không phải chờ. Phần phân tích ngữ pháp chạy song song, là JSON có khuôn cố định nên app hiển thị được từng lỗi. Đổi sang mô hình khác chỉ cần sửa cấu hình server. Server giới hạn 10 phiên và 40 câu mỗi người mỗi ngày, mỗi câu tối đa 120 ký tự. Khoá API chỉ nằm trên server."

**Lưu ý:** đây là phần duy nhất bắt buộc có mạng và phụ thuộc dịch vụ bên ngoài. Bình thường mỗi lượt mất khoảng 3–8 giây. AI trả lời chậm quá 15 giây thì chuyển sang video dự phòng, không chờ.

## 4. Đồng bộ offline-first khi ngắt mạng (3 phút)

**Thông điệp:** không có mạng vẫn học bình thường; có mạng lại thì tự đồng bộ; đổi máy không mất dữ liệu.

| Bước | Thao tác | Hội đồng cần thấy |
|---|---|---|
| 1 | Menu dev (cờ lê) → xem **Outbox đang chờ gửi: 0** | Mọi thứ đã đồng bộ |
| 2 | Bật chế độ máy bay → ôn 3 thẻ Flashcard + viết 1 chữ | App vẫn chạy bình thường |
| 3 | Mở lại menu dev | Outbox tăng (số sự kiện vừa học) |
| 4 | Tắt chế độ máy bay, chờ vài giây, mở lại menu dev | Outbox về **0** |
| 5 | Mở Swagger `/docs` → `GET /api/events` bằng token `demo@` (hoặc mở Thống kê) | Các sự kiện vừa học đã có trên server |
| 6 | (Nếu còn thời gian) Máy thứ hai đăng nhập `demo@` | Streak, XP, lộ trình giống hệt máy thứ nhất |

**Lời dẫn gợi ý:**
> "Mọi kết quả học được ghi vào SQLite trên máy trước, đồng thời đưa vào hàng đợi `sync_outbox`. Có mạng thì app gửi sự kiện học tập lên `POST /api/events`, thẻ ôn và lượt viết lên `POST /api/sync/push`, lỗi thì thử lại. Mỗi sự kiện có mã riêng nên gửi lại cũng không bị cộng trùng. Đăng nhập máy mới thì `GET /api/sync/pull` tải lại toàn bộ lịch sử. Server lấy mã người dùng từ JWT, không tin mã người dùng do app gửi lên."

---

## 5. Phương án dự phòng

| Sự cố | Cách xử lý |
|---|---|
| Mạng phòng thi chập chờn | Chuyển sang điểm phát Wi-Fi đã chuẩn bị. Demo 1 vẫn chạy được ở chế độ offline. |
| Azure lỗi / hết hạn mức (nếu có dùng) | App tự chuyển sang chấm offline và ghi rõ nguồn chấm, demo tiếp bình thường. |
| AI phản hồi chậm (> 15 giây) hoặc lỗi | Chiếu video Demo 3 đã quay, giải thích luồng trên slide kiến trúc. |
| Micro không nhận giọng do phòng ồn | Đeo tai nghe có micro, đưa điện thoại sát miệng. Vẫn lỗi thì chiếu video. |
| App crash | Mở lại app (dữ liệu nằm trong SQLite nên không mất), tiếp tục từ bước đang làm. Crash lần hai thì chuyển video. |
| Máy demo hết pin / hỏng | Máy dự phòng đã cài app và đăng nhập `demo@`. |

**Video dự phòng:** mỗi phần một video 1–3 phút, quay từ commit cuối, đặt tên `demo1_phat_am.mp4` … `demo4_dong_bo.mp4`. Các video này không commit vào repo, lưu trên Drive nhóm. Video giới thiệu toàn bộ ứng dụng nằm ở [video/ChaiLish-demo.mp4](video/ChaiLish-demo.mp4).

## 6. Câu hỏi hội đồng hay hỏi

| Câu hỏi | Ý trả lời | Người trả lời |
|---|---|---|
| Kiến trúc tổng thể? | Client - server: Flutter (Riverpod, SQLite) ↔ FastAPI (JWT, PostgreSQL) ↔ Nemotron (trợ lý AI), Azure Speech (tuỳ chọn). Chiếu slide kiến trúc. | Phúc |
| Vì sao cần server khi app học offline được? | Tài khoản, đồng bộ nhiều máy, giữ khoá dịch vụ AI an toàn, bảng xếp hạng. | Phúc |
| Bảo mật khoá API? | Khoá chỉ ở biến môi trường server, app gọi qua server, có giới hạn lượt theo tài khoản. | Phúc |
| Thuật toán chấm offline? | Tách âm tiết → Levenshtein có trọng số → giảm phạt cặp người Việt hay nhầm → điểm chính xác, thanh điệu, đầy đủ, trôi chảy. | Khanh |
| SM-2 hoạt động thế nào? | Hệ số dễ, khoảng cách ôn, ngày ôn tiếp theo tính theo mức nhớ 0–5 người học tự đánh giá. | Hoa |
| Đồng bộ khi xung đột? | Sự kiện học tập chỉ thêm, không sửa; mỗi sự kiện có mã riêng nên gửi lại không bị trùng. | Đệ |
| Mở khóa bài thế nào? | Đạt ≥ 70 điểm mới mở bài sau; bài kiểm tra cuối chặng đạt ≥ 70% mới mở chặng mới; kiểm tra đầu vào để bắt đầu ở chặng phù hợp. | Bảo |
| Kiểm thử thế nào? | 425 ca unit / widget test cho app và 206 ca pytest cho server, chạy bằng `scripts/ci.sh`; chạy thử trên điện thoại thật. Kiểm thử với người dùng thật chưa làm, đã có kế hoạch. | Bảo |
