<p align="center">
  <img src="assets/media/image1.png" alt="ChaiLish Logo" width="160" />
</p>

# ChaiLish - Ứng Dụng Học Tiếng Trung Tích Hợp AI

> **Học phần:** Phát Triển Ứng Dụng Di Động (PTUDDD)  
> **Lớp học phần:** 65KTPM - Trường Đại học Thủy Lợi  
> **Giảng viên hướng dẫn:** Thầy Đỗ Oanh Cường  
> **Nhóm thực hiện:** Nhóm 11  
> **Kho lưu trữ nội bộ:** [LoudlyDawn2108/project-ptuddd](https://github.com/LoudlyDawn2108/project-ptuddd)  
> **Nhánh phát triển chính:** `nhom/nhom11-65ktpm`  
> **Báo cáo cuối kỳ:** [PDF](docs/baocao_doan.pdf) · [Word](docs/baocao_doan.docx)  
> **Slide (15 trang):** [PowerPoint](docs/slide_doan.pptx) · [PDF](docs/slide_doan.pdf)  
> **Video demo (8 phút 48 giây, có phụ đề):** [docs/video/ChaiLish-demo.mp4](docs/video/ChaiLish-demo.mp4)

---

## 🔎 Tra Cứu Theo Yêu Cầu Nộp Bài

Mỗi dòng là một yêu cầu của học phần, kèm mục tương ứng trong [báo cáo](docs/baocao_doan.pdf) và mã nguồn để đối chiếu.

| Yêu cầu | Mục trong báo cáo | Mã nguồn, tài liệu |
| :--- | :--- | :--- |
| Lý do, mục tiêu, kết quả dự kiến | 1.1, 1.2, 1.3 | [Đề cương](De_cuong_cuoi_ky_ChaiLish.md) |
| Công nghệ sử dụng: định nghĩa, ưu, nhược, ứng dụng | 2.1 | [`pubspec.yaml`](src/app/pubspec.yaml), [`requirements.txt`](src/server/requirements.txt) |
| Quản lý trạng thái, vì sao chọn Riverpod | 2.2 | [`main.dart`](src/app/lib/main.dart), [`contracts.dart`](src/app/lib/core/contracts/contracts.dart) |
| Usecase tổng quát và chức năng của người dùng | 2.3 (Hình 5, Bảng 7) | [`src/app/lib/features/`](src/app/lib/features) |
| Điều hướng và cây widget | 2.4 | [`core/routing/`](src/app/lib/core/routing), [`core/widgets/`](src/app/lib/core/widgets) |
| Cơ sở dữ liệu | 2.5 | [`core/storage/`](src/app/lib/core/storage) (SQLite), [`app/models/`](src/server/app/models) (PostgreSQL) |
| Chức năng cốt lõi, đoạn mã tiêu biểu | 3.1 | [`ai_chat_controller.dart`](src/app/lib/features/ai_chat/application/ai_chat_controller.dart), [`offline_pronunciation_engine.dart`](src/app/lib/features/pronunciation/engine/offline_pronunciation_engine.dart), [`stroke_matcher.dart`](src/app/lib/features/writing/domain/stroke_matcher.dart) |
| Ảnh giao diện theo từng Usecase | 3.2 | [`report/images/`](report/images), [video demo](docs/video/ChaiLish-demo.mp4) |
| Tính đáp ứng trên các cỡ màn hình | 3.3 | [`writing_screen.dart`](src/app/lib/features/writing/presentation/screens/writing_screen.dart) |
| Kết quả, hạn chế, hướng phát triển | Kết luận | mục 8 bên dưới |
| Tiến độ so với đề cương, vị trí mã nguồn từng chức năng | Phụ lục (Bảng 14 đến 17) | [danhsachnhom.md](danhsachnhom.md) |

---

## 📌 1. Giới Thiệu Đề Tài

**ChaiLish** là ứng dụng di động hỗ trợ người Việt tự học tiếng Trung từ con số 0 đến trình độ sơ cấp (HSK 1, HSK 2). Ứng dụng giải quyết ba trở ngại lớn nhất của người Việt khi tiếp cận tiếng Trung: **ngữ âm - thanh điệu phức tạp**, **chữ Hán nhiều nét khó nhớ**, và **thiếu môi trường giao tiếp thực tế**.

Hệ thống theo kiến trúc **Client - Server (Offline-First)**:
- **Phía ứng dụng (Mobile Client):** Viết bằng Flutter. Bài học, luyện viết, flashcard và bộ chấm phát âm chạy ngay trên máy; kết quả tự đồng bộ khi có mạng.
- **Phía máy chủ (Backend Server):** Viết bằng Python FastAPI, quản lý tài khoản, đồng bộ dữ liệu học tập, phân phối nội dung bài học và làm trung gian gọi mô hình AI.

---

## ✨ 2. Tính Năng Nổi Bật

### 🎯 2.1. Lộ trình học bài bản HSK 1 - HSK 2
- Lộ trình phân cấp trực quan theo từng chặng (Stages) và bài học (Nodes).
- Cơ chế mở khóa: đạt tối thiểu **70 điểm** ở bài học trước để mở khóa bài tiếp theo.
- Tích hợp bài kiểm tra đầu vào (**Placement Test**) cho phép người đã có kiến thức bỏ qua các bài căn bản.
- Bài kiểm tra cuối chặng 12 câu theo dạng đề HSK, đạt từ 70% thì mở chặng tiếp theo.
- Kế hoạch học hằng ngày (**Daily Plan**) gồm bài tiếp theo, thẻ từ vựng đến hạn, chữ Hán cần viết lại và điểm ngữ pháp hay sai.

### 🎙️ 2.2. Chấm phát âm đến từng âm tiết
- **Engine Offline (chạy cục bộ trên máy):**
  - Tách âm tiết thành 3 thành phần: *Thanh mẫu (Initial)*, *Vận mẫu (Final)*, *Thanh điệu (Tone)*.
  - Căn chỉnh chuỗi âm thanh bằng thuật toán **Weighted Levenshtein**.
  - Thiết kế ma trận phạt điểm riêng biệt, tối ưu cho các cặp âm người Việt hay phát âm sai: `zh/z`, `ch/c`, `sh/s`, `j/q/x`, `ü/u`, thanh 2 và thanh 3.
  - Phân tích 4 chỉ số: Độ chính xác, Thanh điệu, Độ đầy đủ, Độ trôi chảy.
- **Engine Online (Azure AI Speech Assessment, tuỳ chọn):**
  - Gửi bản ghi âm WAV lên máy chủ để phân tích ngữ âm nâng cao từ Azure AI Speech zh-CN. Chỉ bật khi máy chủ có `AZURE_SPEECH_KEY`; chưa có khoá thì app tự chấm bằng engine offline và ghi rõ *Offline*.
- **Cơ chế chuyển đổi tự động (Auto-Fallback):** Ưu tiên chấm online khi có mạng và máy chủ đã bật, tự động chuyển về offline khi không dùng được, đảm bảo việc học không bị gián đoạn.

### ✍️ 2.3. Luyện viết Hán tự tương tác thời gian thực
- Dựng khung lưới ô chữ mễ tự (米) và điền tự (田) bằng `CustomPainter`.
- Tích hợp dữ liệu vector nét chữ từ bộ dữ liệu mở **Make Me a Hanzi**.
- **3 chế độ luyện viết:**
  1. *Xem nét mẫu:* Hoạt ảnh mô phỏng thứ tự từng nét (Stroke Order Animation).
  2. *Tô theo nét mờ:* Viết đè lên chữ mẫu mờ, kiểm tra từng nét.
  3. *Viết tự do:* Người học tự viết từ trí nhớ trên khung ô vuông.
- Thuật toán kiểm tra nét theo thời gian thực: So sánh tọa độ bắt đầu, kết thúc, hướng vẽ và khoảng cách trung bình Fréchet / Euclidean; cảnh báo ngay khi viết sai thứ tự hoặc ngược nét.

### 🤖 2.4. Trợ lý AI ôn bài & Chấm ngữ pháp câu trả lời
- Dùng mô hình **NVIDIA Nemotron** qua API tương thích OpenAI, đóng vai trợ lý đối thoại theo tình huống của bài vừa học. Lớp nhà cung cấp tách riêng nên đổi sang Claude hoặc OpenAI chỉ cần sửa `.env`.
- Cơ chế phản hồi luồng (**Streaming Response**) tạo hiệu ứng trò chuyện thời gian thực. Phân tích ngữ pháp chạy song song, người học trả lời tiếp được ngay không phải chờ.
- Trả lời bằng chữ hoặc giọng nói; câu nói được chấm phát âm ngay trong khung chat.
- Màn **Ngữ pháp hay sai** gom các lỗi lặp lại và mở phiên AI chỉ luyện điểm đó.
- Lưu **lịch sử trò chuyện**: xem lại điểm, lỗi từng câu và mở tiếp phiên đang dở.
- **Phân tích ngữ pháp chuyên sâu (Structured Output JSON):**
  - Phân tách cấu trúc câu: Chủ ngữ, Vị ngữ, Tân ngữ, Trạng ngữ, Lượng từ.
  - Chỉ rõ lỗi ngữ pháp điển hình: sai trật tự từ, thiếu trợ từ ngữ khí `le` (了), nhầm lẫn giữa `bù` (不) và `méi` (没).
  - So sánh trực quan câu của người học với câu trả lời mẫu của AI.

### 🗂️ 2.5. Flashcard ôn tập Spaced Repetition (Thuật toán SM-2)
- Tự động bổ sung từ vựng đã học vào bộ thẻ ôn tập cá nhân.
- Ứng dụng thuật toán lặp lại ngắt quãng **SuperMemo-2 (SM-2)** tính toán ngày ôn tập tối ưu dựa trên mức độ ghi nhớ.
- Hiệu ứng lật thẻ 3D trực quan, hỗ trợ học đa giác quan: nhìn chữ đoán nghĩa, nghe âm chọn chữ, nhìn Pinyin viết Hán tự.

### 🔄 2.6. Đồng bộ dữ liệu Offline-First
- Kiến trúc **Sync Outbox**: Mọi kết quả học tập được lưu tức thời vào SQLite cục bộ.
- Khi có mạng, hàng đợi tự gửi sự kiện học tập qua `POST /api/events`, thẻ ôn và lượt viết qua `POST /api/sync/push`. Mỗi sự kiện có UUID riêng nên gửi lại không bị cộng trùng.
- Hỗ trợ tải toàn bộ tiến độ khi chuyển sang thiết bị mới qua API `GET /api/sync/pull`.

### 🏆 2.7. Gamification & Động lực học tập
- Hệ thống chuỗi ngày học (**Streak**), điểm kinh nghiệm (**XP**).
- Thông báo cục bộ nhắc học hằng ngày và cảnh báo nguy cơ đứt Streak lúc 20:00.
- Bảng xếp hạng tuần (**Weekly Leaderboard**) thi đua cùng các học viên khác.
- Bộ sưu tập 16 huy hiệu thành tích.

---

## 🏛️ 3. Kiến Trúc Hệ Thống & Công Nghệ Sử Dụng

```mermaid
flowchart TD
    subgraph Client["Mobile App (Flutter)"]
        UI["UI / Presentation (Riverpod, GoRouter)"]
        BL["Business Logic & Domain"]
        LocalDB[("SQLite Database")]
        OfflineEngine["Offline Pronunciation & Stroke Engine"]
        SyncOutbox["Sync Outbox Manager"]
    end

    subgraph Server["Backend Server (FastAPI)"]
        API["REST API & Auth (JWT / Bcrypt)"]
        SyncService["Sync (events, SRS, lượt viết)"]
        AIProxy["AI Proxy (OpenAI-compatible / Anthropic SDK)"]
        AzureProxy["Azure Speech Proxy (tuỳ chọn)"]
        RemoteDB[("PostgreSQL 16")]
    end

    subgraph External["External Cloud Services"]
        LLM["NVIDIA Nemotron"]
        Azure["Azure AI Speech zh-CN"]
    end

    UI --> BL
    BL --> LocalDB
    BL --> OfflineEngine
    BL --> SyncOutbox
    SyncOutbox -.->|HTTP / REST API| SyncService
    BL -->|REST API| API
    API --> RemoteDB
    SyncService --> RemoteDB
    API --> AIProxy
    API --> AzureProxy
    AIProxy --> LLM
    AzureProxy -.-> Azure
```

### Bảng công nghệ chi tiết

| Thành phần | Công nghệ / Thư viện chính | Vai trò trong hệ thống |
| :--- | :--- | :--- |
| **Mobile App** | Flutter 3.47, Dart 3.13 | Ứng dụng Android (đã chạy trên máy thật Android 10); chưa build cho iOS |
| **State Management** | `flutter_riverpod` | Quản lý trạng thái ứng dụng phản ứng (reactive state) |
| **Routing** | `go_router` | Điều hướng màn hình khai báo tập trung |
| **Local Database** | `sqflite` | Lưu trữ dữ liệu cục bộ phục vụ Offline-First |
| **Secure Storage** | `flutter_secure_storage` | Lưu trữ an toàn JWT Token và thông tin phiên |
| **Audio & Speech** | `record`, `speech_to_text`, `flutter_tts` | Thu âm WAV, nhận dạng giọng nói zh-CN và Text-to-Speech |
| **UI / Design System** | Material 3 Expressive + Liquid Glass (fragment shader, Impeller) | Bộ widget kính, theme sáng/tối, chuyển động lò xo dùng chung |
| **Canvas Graphics** | `CustomPainter` | Vẽ lưới ô chữ, nét mẫu và nét người dùng |
| **Charts** | `fl_chart` | Biểu đồ phút học và thống kê ngữ âm trực quan |
| **Backend Server** | Python 3.12, FastAPI, Pydantic v2 | Máy chủ REST API, tự sinh tài liệu Swagger |
| **ORM & Migration** | SQLAlchemy 2.0, Alembic | Quản trị mô hình dữ liệu và lược đồ migration CSDL |
| **Database Server** | PostgreSQL 16 | Cơ sở dữ liệu quan hệ lưu trữ dữ liệu trung tâm |
| **AI / NLP** | NVIDIA Nemotron (API tương thích OpenAI) | Trợ lý đối thoại và phân tích ngữ pháp tiếng Trung |
| **Speech Assessment** | Azure AI Speech Service (zh-CN) | Dịch vụ chấm phát âm online chuyên sâu (tuỳ chọn, cần khoá) |
| **DevOps & Container** | Docker, Docker Compose, Nginx | Đóng gói máy chủ và cấu hình reverse proxy |

---

## 👥 4. Danh Sách Thành Viên & Phân Công Nhiệm Vụ

Chi tiết mã công việc và phân chia 31 Issues được quản lý tại tệp [danhsachnhom.md](danhsachnhom.md):

| STT | Họ và Tên | Mã Sinh Viên | GitHub Username | Vai Trò | Phạm Vi Phụ Trách Chính |
| :---: | :--- | :---: | :---: | :---: | :--- |
| 1 | **Nguyễn Hồng Phúc** | 2351170611 | `@LoudlyDawn2108` | **Trưởng nhóm** | Thiết kế kiến trúc Flutter, FastAPI Core, Auth JWT, Docker, Module Trợ lý AI & UI Chat |
| 2 | **Lê Tuấn Khanh** | 2351170601 | `@khanhx419` | Thành viên | Thu âm WAV, STT zh-CN, TTS, Engine chấm phát âm Offline, API Azure Speech Online & UI chấm âm |
| 3 | **Đinh Thị Hoa** | 2351170593 | `@dinhhoa65ktpm` | Thành viên | Bộ dữ liệu 298 từ vựng sơ cấp theo chủ đề, Script nạp CSDL, UI Bài học, Module Flashcard SM-2 & Mẹo phát âm |
| 4 | **Chu Hữu Đệ** | 2251172273 | `@chuhuude` | Thành viên | CSDL SQLite, luồng Auth/Profile, Sync Offline-First, Canvas Luyện viết Hán tự & Kiểm tra nét vẽ |
| 5 | **Phạm Vũ Ngọc Bảo** | 2251172249 | `@ngxcbao` | Thành viên | Bản đồ Lộ trình học, Placement Test, Dashboard Trang chủ, Bài kiểm tra HSK, Thống kê fl_chart, Huy hiệu & E2E Test |

---

## 📂 5. Cấu Trúc Thư Mục Dự Án

Cấu trúc mã nguồn và tài liệu theo quy định nộp bài của học phần:

```text
nhom11-65ktpm/
├── danhsachnhom.md              # Bảng phân công chi tiết và quy trình Git PR
├── README.md                    # Tài liệu tổng quan dự án và hướng dẫn chạy (tệp này)
├── De_cuong_cuoi_ky_ChaiLish.md # Đề cương chi tiết bài tập lớn (Markdown)
├── De_cuong_cuoi_ky_ChaiLish.docx # Đề cương chi tiết bài tập lớn (Word)
├── assets/                      # Hình ảnh, tài nguyên đồ họa của dự án
│   └── media/
│       └── image1.png
├── docs/                        # Tài liệu hướng dẫn, báo cáo, slide thuyết trình
│   ├── baocao_doan.pdf / .docx  # Báo cáo cuối kỳ (sinh từ report/baocao.md)
│   ├── slide_doan.pptx / .pdf   # Slide thuyết trình
│   ├── video/                   # Video demo và phụ đề
│   ├── huong-dan-setup.md       # Cài đặt môi trường, chạy app/server, quy trình Git
│   ├── huong-dan-thiet-ke-ui.md # Hướng dẫn thiết kế giao diện (design system)
│   ├── lam-viec-song-song.md    # Chia việc theo lát dọc, menu dev, thay bản giả bằng bản thật
│   ├── hop-dong-du-lieu.md      # Định dạng dữ liệu + interface dùng chung giữa các tính năng
│   ├── api-tro-ly-ai.md         # Hợp đồng API Trợ lý AI
│   └── trien-khai-docker.md     # Triển khai Docker Compose, HTTPS, CI
├── report/                      # Bản Markdown và hình của báo cáo
├── data/                        # 30 bài học, câu hỏi kiểm tra, bộ ca kiểm thử phát âm (JSON)
├── scripts/                     # Sinh báo cáo, chạy kiểm thử, kiểm tra quy định nộp bài
└── src/                         # Toàn bộ mã nguồn dự án
    ├── app/                     # Mã nguồn ứng dụng di động Flutter
    │   ├── lib/
    │   │   ├── core/            # Theme, widget, routing, network, SQLite, hợp đồng dùng chung
    │   │   └── features/        # Mỗi thư mục là một chức năng
    │   │       ├── auth/  home/  roadmap/  lessons/
    │   │       ├── placement/  stage_quiz/  flashcard/
    │   │       ├── pronunciation/  writing/  ai_chat/
    │   │       └── statistics/  badges/  leaderboard/  notifications/  dev/
    │   ├── assets/data/         # Bài kiểm tra, từ điển pinyin, dữ liệu nét, mẹo phát âm
    │   ├── shaders/             # Fragment shader khúc xạ của vật liệu kính
    │   └── test/                # Unit test và Widget test Flutter
    └── server/                  # Mã nguồn máy chủ API FastAPI
        ├── app/
        │   ├── api/             # Routers và controllers
        │   ├── core/            # Config, security, database session
        │   ├── models/          # SQLAlchemy ORM models
        │   ├── schemas/         # Pydantic schemas validation
        │   └── services/        # Dịch vụ AI, Azure Speech, Sync
        ├── alembic/             # Cấu hình migration database
        ├── docker-compose.yml   # Khởi chạy FastAPI, PostgreSQL, Nginx
        ├── Dockerfile           # Đóng gói backend container
        └── tests/               # Pytest tự động
```

---

## 🚀 6. Hướng Dẫn Cài Đặt & Khởi Chạy

> 📘 Hướng dẫn chi tiết từng bước (chạy trên điện thoại thật, tài khoản demo, lỗi hay gặp): **[docs/huong-dan-setup.md](docs/huong-dan-setup.md)**
>
> 🎨 Hướng dẫn thiết kế giao diện (màu, chữ, vật liệu kính, chuyển động, checklist UI): **[docs/huong-dan-thiet-ke-ui.md](docs/huong-dan-thiet-ke-ui.md)**
>
> 🧩 Làm song song không chờ nhau (hợp đồng, bản giả, menu dev, sự kiện học tập): **[docs/lam-viec-song-song.md](docs/lam-viec-song-song.md)** · **[docs/hop-dong-du-lieu.md](docs/hop-dong-du-lieu.md)**

### 6.1. Yêu cầu môi trường tiền đề
- **Flutter SDK:** Phiên bản `3.47.x` (Dart 3.13, kèm Android SDK Platform 37 / Android Studio)
- **Python:** Phiên bản `3.12`
- **PostgreSQL:** Phiên bản `>= 16` (hoặc cài qua Docker)
- **Docker & Docker Compose:** Đã cài đặt và đang chạy dịch vụ

---

### 6.2. Khởi chạy Máy chủ API (FastAPI Backend)

#### Cách 1: Chạy trực tiếp bằng Python venv
1. Di chuyển vào thư mục backend:
   ```bash
   cd nhom11-65ktpm/src/server
   ```
2. Khởi tạo và kích hoạt môi trường ảo:
   ```bash
   python -m venv .venv
   source .venv/bin/activate       # Trên Linux / macOS
   # .venv\Scripts\activate        # Trên Windows PowerShell
   ```
3. Cài đặt các thư viện phụ thuộc:
   ```bash
   pip install -r requirements.txt
   ```
4. Thiết lập tệp cấu hình môi trường `.env`:
   ```bash
   cp .env.example .env
   # Điền DATABASE_URL và phần "Trợ lý ôn bài AI" (AI_PROVIDER, OPENAI_BASE_URL, OPENAI_API_KEY, OPENAI_MODEL).
   # AZURE_SPEECH_KEY là tuỳ chọn: để trống thì chấm phát âm chạy offline trên máy.
   ```
5. Chạy migration cơ sở dữ liệu và nạp dữ liệu mẫu:
   ```bash
   docker compose up -d db          # PostgreSQL 16 bằng Docker
   alembic upgrade head
   python -m scripts.seed_dev       # dữ liệu mẫu + tài khoản demo@chailish.dev / Demo12345
   ```
6. Khởi động server với chế độ hot-reload:
   ```bash
   uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
   ```
   > Tài liệu Swagger API tương tác: **http://localhost:8000/docs**

#### Cách 2: Khởi chạy nhanh bằng Docker Compose
```bash
cd nhom11-65ktpm/src/server
docker compose up -d --build
```
Nếu mô hình AI chạy trên chính máy này (vd. `127.0.0.1:8082`), xem thêm mục *Trợ lý AI khi chạy bằng Docker* trong [docs/trien-khai-docker.md](docs/trien-khai-docker.md).

---

### 6.3. Khởi chạy Ứng dụng Di động (Flutter App)

1. Di chuyển vào thư mục ứng dụng:
   ```bash
   cd nhom11-65ktpm/src/app
   ```
2. Cài đặt các packages phụ thuộc:
   ```bash
   flutter pub get
   ```
3. Kiểm tra thiết bị kết nối (máy thật bật USB Debugging hoặc Android Emulator):
   ```bash
   flutter devices
   ```
4. Khởi chạy ứng dụng:
   ```bash
   flutter run                       # Android Emulator (API mặc định http://10.0.2.2:8000/api)
   # Điện thoại thật qua USB:
   adb reverse tcp:8000 tcp:8000
   flutter run --dart-define=API_BASE_URL=http://localhost:8000/api
   ```

---

## 🧪 7. Kiểm Thử Tự Động (Testing)

Kết quả lần chạy ngày 28/12/2026: ứng dụng **425 ca đạt**, 1 ca bỏ qua; server **206 ca đạt**; `flutter analyze` không báo lỗi. Chạy lại bằng các lệnh sau:

```bash
# 1. Chạy Unit Test & Widget Test ứng dụng Flutter
cd nhom11-65ktpm/src/app
flutter test

# 2. Chạy Kiểm thử API Backend với Pytest
cd nhom11-65ktpm/src/server
pytest -v
```

---

## ⚠️ 8. Phần Chưa Hoàn Thành So Với Đề Cương

- Server mới chạy nội bộ bằng Docker Compose, chưa triển khai lên Internet.
- Chấm phát âm online đã viết phần gọi Azure nhưng chưa có khóa dịch vụ, nên hiện chấm bằng engine trên máy; chưa có số liệu so sánh hai cách chấm.
- Mã OTP quên mật khẩu chưa gửi qua email.
- Workflow GitHub Actions đã viết ([.github/workflows/ci.yml](.github/workflows/ci.yml)) nhưng chưa bật, vì GitHub chỉ đọc `.github/` ở gốc kho; nhóm chạy cùng các bước bằng `scripts/ci.sh`.
- Chưa kiểm thử với nhóm 15 người dùng.
- Máy tính bảng đã tăng số cột và cỡ khung viết, chưa có bố cục hai khung.

Phân tích đầy đủ ở phần Kết luận và Bảng 16 của [báo cáo](docs/baocao_doan.pdf).

---

## 🌿 9. Quy Định Phối Hợp Làm Việc Trên Git (Git Workflow)

1. **Kho Fork quản lý công việc:** [https://github.com/LoudlyDawn2108/project-ptuddd](https://github.com/LoudlyDawn2108/project-ptuddd)
2. **Nhánh gốc nội bộ:** Toàn bộ công việc bắt đầu từ nhánh `nhom/nhom11-65ktpm` và mở Pull Request về nhánh này.
3. **Quy tắc đặt tên nhánh tính năng:**
   ```bash
   git checkout nhom/nhom11-65ktpm
   git pull origin nhom/nhom11-65ktpm
   git checkout -b <loại-thay-đổi>/<tên-thành-viên>/<tên-tính-năng>
   # Ví dụ:
   # git checkout -b feat/khanh/voice-recording-stt
   # git checkout -b feat/de/ui-hanzi-canvas
   ```
4. **Quy tắc Commit:** Chỉ stage và commit tệp nằm trong thư mục của nhóm:
   ```bash
   git add nhom11-65ktpm/
   git commit -m "<loại>(nhom11-65ktpm): <nội dung tóm tắt> (#<mã-issue>)"
   git push origin <tên-nhánh-tính-năng>
   ```
5. **Mở Pull Request & Phản hồi chéo:**
   - Mở PR bằng mẫu `docs/mau-pull-request.md` (`gh pr create --body-file nhom11-65ktpm/docs/mau-pull-request.md`), gán reviewer theo bảng ma trận phân công.
   - **Bắt buộc kèm ảnh / video QA** app thật đang chạy tính năng, chụp từ commit cuối của PR. Quy định chi tiết: [docs/lam-viec-song-song.md](docs/lam-viec-song-song.md) mục 8.
   - Thảo luận, comment mã nguồn trực tiếp trên PR.
   - Khi có ảnh QA hợp lệ **và** ít nhất 1 phê duyệt (Approve), trưởng nhóm thực hiện Merge vào nhánh `nhom/nhom11-65ktpm`. Thiếu ảnh QA thì không merge.

---

<p align="center">
  <b>© 2026 Nhóm 11 - 65KTPM - Đại Học Thủy Lợi. All rights reserved.</b>
</p>
