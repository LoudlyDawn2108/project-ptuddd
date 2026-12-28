# Checklist nộp bài và nghiệm thu đồ án

Issue: #34. Gồm hai phần:
1. Quy định nộp bài của học phần (README của kho gốc, mục 3, 4, 9).
2. Đối chiếu đề cương ([De_cuong_cuoi_ky_ChaiLish.md](../De_cuong_cuoi_ky_ChaiLish.md)) với những gì đã có trên nhánh nhóm.

Phần lớn mục 1 kiểm tra tự động được:

```bash
# Chỉ đọc, không sửa gì. Thêm ref main của kho gốc để kiểm tra "chỉ sửa trong thư mục nhóm":
git fetch https://github.com/oanhcuongdo/project-ptuddd.git main
bash nhom11-65ktpm/scripts/kiem_tra_nop_bai.sh FETCH_HEAD
```

Kết quả dưới đây được rà lại trên `nhom/nhom11-65ktpm` ngày 28/12/2026.

---

## 1. Quy định nộp bài của học phần

| # | Tiêu chí (README gốc) | Trạng thái | Ghi chú / việc cần làm |
|:-:|---|:-:|---|
| 1 | Làm việc trên nhánh riêng, không commit vào `main` | ✅ | Nhánh nhóm `nhom/nhom11-65ktpm` trên kho Fork `LoudlyDawn2108/project-ptuddd` |
| 2 | Tên thư mục `<tennhom-tenlop>` đúng định dạng | ✅ | `nhom11-65ktpm/` |
| 3 | Toàn bộ tệp của nhóm nằm trong thư mục nhóm | ✅ | Script mục 6: không có thay đổi nào ngoài `nhom11-65ktpm/` so với `main` của kho gốc |
| 4 | `danhsachnhom.md` đủ thông tin | ✅ | Đủ 8 cột theo mẫu. Lớp sinh hoạt của cả 5 thành viên là 65KTPM. |
| 5 | Không commit tệp rác / tệp cấm (`.env`, `.dart_tool/`, `build/`, `*.apk`…) | ✅ | Script mục 3 |
| 5b | Không lộ khoá API (Azure, dịch vụ AI, SMTP) | ✅ | Script mục 4. Trước khi nộp vẫn rà lại `git log -p` nếu từng có ai commit `.env` rồi xoá. |
| 6 | Luôn `git add nhom11-65ktpm/`, không `git add .` ở gốc | ✅ | Quy trình ở `danhsachnhom.md` mục 2 |
| 7 | Không sửa / xoá thư mục của nhóm khác | ✅ | Như mục 3 |
| 8 | Tiêu đề PR nộp bài: `[Nộp bài] nhom11-65ktpm - ChaiLish` | ✅ | PR `#40` đang mở, tự cập nhật khi đẩy lên nhánh nhóm. PR cũ lên kho gốc (`#1`) đã đóng. |
| 9 | Thư mục `docs/` có báo cáo đồ án (PDF / DOCX) | ✅ | [`docs/baocao_doan.pdf`](baocao_doan.pdf), [`docs/baocao_doan.docx`](baocao_doan.docx). Sửa ở `report/baocao.md` rồi chạy `scripts/md2docx.py`. |
| 10 | Slide thuyết trình, video demo | ✅ | [`docs/slide_doan.pptx`](slide_doan.pptx) (15 trang, có ghi chú người nói), [`docs/video/ChaiLish-demo.mp4`](video/ChaiLish-demo.mp4). Chưa có số liệu kiểm thử người dùng thật. |

## 2. Đối chiếu đề cương

✅ đã có trên nhánh nhóm · ⚠️ có nhưng chưa đủ so với đề cương · ❌ chưa có.

### 2.1. API chính (đề cương mục 4.5)

| API trong đề cương | Trạng thái | Ghi chú |
|---|:-:|---|
| `POST /api/auth/register`, `/login`, `/refresh`, `/forgot-password` | ✅ | Có thêm `/logout`, `/reset-password` |
| `GET / PUT /api/me` | ✅ | Cập nhật hồ sơ dùng `PATCH /api/me` thay vì `PUT` |
| `GET /api/lessons?since_version=` | ⚠️ | Có `GET /api/lessons` và `content_version` trong dữ liệu, nhưng **chưa lọc theo `since_version`** (app vẫn tải lại toàn bộ). |
| `POST /api/sync/push`, `GET /api/sync/pull` | ✅ | |
| `GET /api/leaderboard?period=week` | ✅ | |
| `GET /api/path`, `POST /api/path/nodes/{id}/complete` | ✅ | |
| `POST /api/placement-test` | ✅ | |
| `GET /api/daily-plan` | ✅ | PR #89 |
| `POST /api/ai/conversations`, `.../messages`, `GET .../{id}` | ✅ | Có thêm `/finish`, `/usage` |
| `POST /api/pronunciation/assess` | ✅ | Lưu kết quả vào `attempts` / `pronunciation_requests` ở PR #73 |
| `GET /api/pronunciation/status` | ❌ | **Chưa có**, cùng với giới hạn số lượt chấm online mỗi ngày (đề cương 7.4, 8.2). Chủ sở hữu: Khanh (#14). |

### 2.2. Chức năng và yêu cầu khác

| Yêu cầu | Trạng thái | Ghi chú |
|---|:-:|---|
| Đăng ký, đăng nhập, quên mật khẩu OTP, hồ sơ (7.1) | ⚠️ | Đủ luồng. Chưa cấu hình SMTP nên OTP mới ghi ở nhật ký server, chưa gửi email. |
| Lộ trình, mở khóa ≥ 70 điểm, kiểm tra đầu vào (7.2) | ✅ | Có thêm kế hoạch học hằng ngày (PR #89) |
| Bài học HSK có Hán Việt, ví dụ (7.3) | ✅ | 298 từ, 2 cấp HSK1/HSK2 |
| Chấm phát âm online / offline, tự fallback (7.4) | ⚠️ | Chấm trên máy đã chạy. Chấm online đã viết, cần `AZURE_SPEECH_KEY` (chưa có khoá). Biểu đồ thanh điệu mẫu: chưa có. |
| Luyện viết: Xem, Tô, Viết tự do, kiểm tra từng nét (7.5) | ✅ | |
| Flashcard SM-2, 3 dạng thẻ (7.6) | ✅ | |
| Trợ lý AI, phân tích ngữ pháp, tổng kết (7.7) | ✅ | Làm thêm: chấm phát âm trong chat, Ngữ pháp hay sai, lịch sử trò chuyện |
| Bài kiểm tra cuối chặng (7.8) | ✅ | |
| Thống kê, streak, nhắc học (7.10) | ✅ | |
| Bảng xếp hạng tuần, huy hiệu (7.11) | ✅ | 16 huy hiệu |
| Docker + Nginx HTTPS (6.5) | ⚠️ | Có Docker Compose và Nginx (`docs/trien-khai-docker.md`). **Chưa triển khai lên Internet** (VPS / cloud). |
| GitHub Actions chạy test (6.6) | ⚠️ | Workflow nằm ở `nhom11-65ktpm/.github/workflows/ci.yml` nên **GitHub chưa chạy** (Actions chỉ đọc `.github/` ở gốc kho). Kích hoạt trên kho Fork theo hướng dẫn ở đầu tệp, không đưa thay đổi ở gốc vào PR nộp bài. Trong lúc chờ, chạy `bash nhom11-65ktpm/scripts/ci.sh`. |
| Kiểm thử tự động engine chấm điểm, nét viết, API (10) | ✅ | App 425 ca, server 206 ca đều đạt (28/12/2026). Chưa có `integration_test` (xem [kế hoạch E2E](ke-hoach-kiem-thu-e2e.md) mục 9). |
| Kiểm thử ≥ 15 người dùng thật, so sánh offline với Azure (9.6, 10) | ❌ | Chưa làm. Kế hoạch và bảng ghi kết quả: [kế hoạch E2E mục 7](ke-hoach-kiem-thu-e2e.md#7-kiểm-thử-với-người-dùng-thật). |

## 3. Trước buổi nghiệm thu

- [ ] Merge các PR còn mở vào `nhom/nhom11-65ktpm`, chạy `bash nhom11-65ktpm/scripts/ci.sh`: xanh.
- [ ] Hoàn thành các ca P1 trong [kế hoạch E2E](ke-hoach-kiem-thu-e2e.md); không còn bug mức Nghiêm trọng / Cao.
- [ ] Rà lại `danhsachnhom.md`: cập nhật nhiệm vụ và % đóng góp thực tế.
- [x] Nộp báo cáo `docs/baocao_doan.pdf`.
- [x] Slide 15 trang với ảnh chụp từ ứng dụng thật.
- [x] Video demo có phụ đề.
- [ ] Tập demo theo [kịch bản demo](kich-ban-demo.md) 2 lần liên tiếp; quay sẵn video dự phòng.
- [x] `bash nhom11-65ktpm/scripts/kiem_tra_nop_bai.sh FETCH_HEAD`: ĐẠT.
- [x] Trưởng nhóm mở PR `[Nộp bài] nhom11-65ktpm - ChaiLish` từ nhánh nhóm lên `main` của kho gốc.
- [ ] Đóng các issue đã xong (hiện nhiều issue đã có PR merge nhưng vẫn mở), cập nhật trạng thái các issue còn lại.
