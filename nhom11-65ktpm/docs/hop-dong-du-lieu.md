# Hợp đồng dữ liệu giữa các tính năng

Tài liệu này chốt **định dạng dữ liệu** và **interface** mà các tính năng dùng để nói chuyện với nhau. Nhờ vậy mỗi người code và test trên app ngay bằng bản giả, không phải chờ người khác làm xong. Quy trình làm việc xem [lam-viec-song-song.md](lam-viec-song-song.md).

> **Quy tắc vàng:** muốn đổi một định dạng hay chữ ký hàm trong tài liệu này thì báo cả nhóm trước, rồi sửa trong cùng một PR: tài liệu, model Dart, bản giả và test.

## Mục lục

1. [Bản đồ hợp đồng](#1-bản-đồ-hợp-đồng)
2. [Bài học và từ vựng](#2-bài-học-và-từ-vựng-json)
3. [Sự kiện học tập](#3-sự-kiện-học-tập)
4. [Kết quả chấm phát âm](#4-kết-quả-chấm-phát-âm)
5. [Mẹo phát âm](#5-mẹo-phát-âm)
6. [Nét chữ Hán](#6-nét-chữ-hán)
7. [Outbox (đồng bộ offline)](#7-outbox-đồng-bộ-offline)
8. [Người dùng và đăng nhập](#8-người-dùng-và-đăng-nhập)
9. [Định dạng câu hỏi Kiểm tra đầu vào & Cuối chặng](#9-định-dạng-câu-hỏi-kiểm-tra-đầu-vào--cuối-chặng)

---

## 1. Bản đồ hợp đồng

Toàn bộ nằm trong `src/app/lib/core/contracts/`. Chỉ cần `import 'package:chailish/core/contracts/contracts.dart';`.

| Hợp đồng | Provider | Bản giả hiện tại | Chủ bản thật | Ai dùng |
|---|---|---|---|---|
| `LessonRepository` | `lessonRepositoryProvider` | `AssetLessonRepository` đọc `assets/dev/lessons/` | Hoa #18 #19 | Bài học, Flashcard, Lộ trình, Kiểm tra, AI |
| `SrsService` | `srsServiceProvider` | `LocalSrsService` (SM-2, RAM) | Hoa #20 | Trang chủ, Bài học, Flashcard |
| `TtsService` | `ttsServiceProvider` | *(đã thật)* `FlutterTtsService` | Khanh #12 | Phát âm, Từ vựng, Flashcard, Kiểm tra, AI |
| `PinyinService` | `pinyinServiceProvider` | `FakePinyinService` (tra từ bài mẫu) | Khanh #12 | Phát âm, Viết chữ |
| `SpeechRecognizer` | `speechRecognizerProvider` | *(đã thật)* `SpeechToTextRecognizer` | Khanh #11 | Phát âm, AI |
| `VoiceRecorder` | `voiceRecorderProvider` | `FakeVoiceRecorder` (sóng âm hình sin) | Khanh #11 | Phát âm |
| `PronunciationScorer` | `pronunciationScorerProvider` | `FakePronunciationScorer` | Khanh #13 #14 | Phát âm |
| `scoringModeProvider` | (Notifier) | *(thật)* mặc định ưu tiên online | Đệ #24 (màn Cài đặt + lưu) | Khanh #14 |
| `pronunciationTipsProvider` | (FutureProvider) | đọc mẹo tĩnh từ JSON | Hoa #22 (dữ liệu) | Phát âm #15 |
| `HanziRepository` | `hanziRepositoryProvider` | `FakeHanziRepository` (一二三十人大口) | Đệ #26 | Viết chữ, Trang chủ |
| `Outbox` | `outboxProvider` | `MemoryOutbox` (RAM, chưa retry) | Đệ #23 #25 | ProgressService và mọi dữ liệu cần đồng bộ |
| `ProgressService` | `progressServiceProvider`, `learningEventsProvider` | *(thật)* `LocalProgressService` | Phúc | Mọi tính năng ghi; Bảo, Hoa (#21), Đệ (#28) đọc |
| `AuthRepository` | `authRepositoryProvider`, `currentUserProvider` | *(thật, gọi API #6)* | Phúc / Đệ #24 (UI) | Đăng nhập, Hồ sơ, Trang chủ |

**Trạng thái 28/12/2026:** mọi hợp đồng trong bảng đã có bản thật và app dùng bản thật theo mặc định. Cột *Bản giả hiện tại* chỉ còn dùng cho kiểm thử và khi chạy với `--dart-define=FAKE_DATA=true`.

Menu dev trong app (nút cờ lê trên trang chủ, chỉ có ở bản debug) liệt kê bảng này kèm nhãn **GIẢ / THẬT**.

**Cách thay bản giả bằng bản thật:** chỉ sửa provider của mình, không sửa nơi dùng:

```dart
final pronunciationScorerProvider = Provider<PronunciationScorer>((ref) {
  if (AppConfig.fakeData) return FakePronunciationScorer();      // --dart-define=FAKE_DATA=true
  return HybridPronunciationScorer(ref.watch(apiClientProvider)); // bản thật của Khanh
});
```

Giữ lại bản giả: test của người khác và chế độ `FAKE_DATA=true` còn dùng.

---

## 2. Bài học và từ vựng (JSON)

**Phạm vi phân loại:** Bộ gồm 298 từ vựng sơ cấp được tổ chức theo chủ đề trong 30 bài. `HSK1` và `HSK2` là tên hai nhóm khóa học nội bộ của ứng dụng, không phải tuyên bố rằng dữ liệu đã được đối chiếu với danh sách từ vựng HSK 2.0 hoặc HSK 3.0 chính thức. Vì vậy, không dùng các nhóm này để khẳng định cấp HSK chính thức của từng từ.

**Nguồn duy nhất:** `nhom11-65ktpm/data/lessons/<cấp>/lesson-XX.json` (các nhóm khóa học nội bộ `HSK1` và `HSK2`).
- Server nạp bằng `scripts/seed_dev.py` (dev). Script nạp chính thức là việc của Hoa ở #18.
- App đọc bản sao trong `src/app/assets/dev/lessons/`. Sau khi sửa `data/` chạy `bash scripts/sync_dev_data.sh`; test `contracts_test.dart` sẽ báo lỗi nếu hai nơi lệch nhau.
- File tổng `data/hsk1_2_vocabulary.json` là bản xuất sinh từ các bài nguồn bằng `python scripts/export_hsk_vocabulary.py`; tên file phản ánh các nhóm khóa học nội bộ, không phải danh sách HSK chính thức. Không sửa tay file tổng.

```json
{
  "schemaVersion": 1,
  "contentVersion": 1,
  "id": "hsk1-greetings-01",          // mã ổn định, không đổi khi đã phát hành
  "level": "HSK1",                    // PINYIN | HSK1 | HSK2
  "order": 1,
  "title": "Chào hỏi cơ bản",
  "topic": "chào hỏi",
  "description": "…",
  "vocabulary": [
    {
      "id": "ni-hao",                 // mã từ, duy nhất trong bài
      "hanzi": "你好",
      "pinyin": "nǐ hǎo",             // có dấu, cách nhau theo âm tiết
      "hanViet": "nhĩ hảo",
      "meaningVi": "xin chào",
      "example": { "hanzi": "你好！", "pinyin": "Nǐ hǎo!", "meaningVi": "Xin chào!" }
    }
  ],
  "grammarPoints": [
    { "id": "gp-shi", "pattern": "A 是 B", "explanationVi": "…", "examples": ["我是学生。"] }
  ],
  "aiScenario": {                     // cho trợ lý AI (#8)
    "aiRole": "…", "learnerRole": "…", "situation": "…", "openingLine": "你好！你是学生吗？"
  }
}
```

Trong app: `Lesson` / `Word` / `GrammarPoint` (`models/lesson.dart`).
- `Lesson.id` là id số trên server. Với dữ liệu mẫu, id = thứ tự (1, 2, 3...), giống id mà `seed_dev.py` tạo trên CSDL mới.
- `Word.key` = `"<mã bài>/<mã từ>"` (vd. `hsk1-greetings-01/ni-hao`) là khoá duy nhất của một từ, dùng cho thẻ SRS và `refId` của sự kiện.

---

## 3. Sự kiện học tập

Mỗi hoạt động học xong sinh **một sự kiện**. Server tự cộng XP, tính `daily_stats`, `streaks` từ sự kiện, nên các màn tổng hợp không phải gọi vào module của người khác.

**Ghi từ app:**

```dart
await ref.read(progressServiceProvider).record(LearningEvent(
  type: LearningEventType.characterWritten,
  xp: 2, durationSec: 55, score: 88, refId: '好',
  data: {'mode': 'free', 'wrong_strokes': 1},
));
```

`record()` lưu trên máy ngay, rồi đưa vào Outbox để gửi `POST /api/events` (chưa đăng nhập / mất mạng thì chờ gửi sau).

**Ghi trên server** (vd. bài kiểm tra chấm ở server):

```python
from app.models import EventType
from app.services.progress import NewEvent, record_events

record_events(db, user, [NewEvent(type=EventType.QUIZ_COMPLETED, xp=50, score=85, ref_id="node-4")])
db.commit()
```

**Đọc:**
- App: `ref.watch(learningEventsProvider)` → `ProgressSummary.from(events)` (XP, streak, phút học theo ngày, số lượng theo loại).
- Server: bảng `daily_stats`, `streaks`, `users.xp_total`, hoặc `GET /api/events?since=…&type=…`.

### API

`POST /api/events` (Bearer token):

```json
{ "events": [ {
    "id": "6f1c…-uuid-v4",            // app sinh; gửi lại cùng id sẽ bị bỏ qua
    "type": "pronunciation_scored",
    "occurred_at": "2026-11-21T12:30:00Z",
    "xp": 5, "duration_sec": 40, "score": 92,
    "ref_id": "你好",
    "data": { "tones": { "1": 90, "2": 70, "3": 85, "4": 95 } }
} ] }
```

→ `{ "accepted": 1, "duplicates": 0, "xp_total": 664, "current_streak": 16, "longest_streak": 16 }`

Giới hạn: tối đa 200 sự kiện/lô, `xp` 0–500, `duration_sec` ≤ 4 giờ, `score` 0–100, `occurred_at` không ở tương lai.

`GET /api/events?since=<ISO>&type=<loại>&type=<loại>&limit=200` → danh sách, mới nhất trước và sắp xếp ổn định theo `occurred_at, id`. `since` lọc theo thời điểm hoạt động trên thiết bị (`occurred_at`); đồng bộ tăng dần dùng `since_synced_at=<ISO>` để lọc theo thời điểm server nhận sự kiện (`synced_at`), tránh bỏ sót sự kiện offline được gửi muộn. Phản hồi có `synced_at` để app lưu watermark theo từng tài khoản. Phân trang keyset truyền đồng thời `before_occurred_at=<ISO>&before_id=<UUID>` từ dòng cuối trang trước; `offset` vẫn hỗ trợ cho client cũ nhưng không kết hợp với cursor.

### Các loại sự kiện và XP gợi ý

| `type` | Ai ghi | `ref_id` | `score` | `data` | XP gợi ý |
|---|---|---|---|---|---|
| `lesson_completed` | Hoa #19 / Bảo #29 | mã bài | điểm bài | – | lần đạt đầu tiên: 20; server bỏ qua XP của lượt không đạt và lượt đạt lại |
| `srs_review` | Hoa #20 | `Word.key` | – | `{"quality": 0..5, "card_type": "…"}` | 1 |
| `pronunciation_scored` | Khanh #15 | câu / từ mẫu (chữ Hán) | `overall` | `{"tones": {"1":…,"4":…}, "source": "online"}` | 2, ≥ 90 điểm: 5 |
| `character_written` | Đệ #27 | chữ Hán | điểm chữ | `{"mode": "watch/trace/free", "wrong_strokes": n, "hints": n}` | 2 |
| `ai_session_finished` | **server tự ghi** khi kết thúc phiên AI | id phiên | điểm tổng kết | `{"lesson_id": n}` | 10 |
| `quiz_completed` | Bảo #32 | mã bài (`Lesson.code`); bài kiểm tra cấp chặng nhận id chính xác `N` hoặc `node-N` | % điểm | `{"passed": true}` | đạt: 50, không đạt: 10 |
| `placement_completed` | Bảo #30 | – | điểm | `{"level": "HSK1"}` | 0 |
| `study_session` | bất kỳ | – | – | – | 0 (chỉ cộng phút học) |

`duration_sec` cộng vào số phút học trong ngày (mục tiêu học mỗi ngày, biểu đồ cột #33). Cần loại sự kiện mới thì thêm vào `EventType` (server) + `LearningEventType` (app) + bảng này trong cùng một PR.

Với `lesson_completed`, app gửi XP dự kiến 20 khi điểm đạt từ 70 trở lên và máy chưa biết lần đạt trước; server là nguồn quyết định cuối cùng và chỉ cộng 20 XP cho lần đạt đầu tiên theo mã bài của mỗi tài khoản. Vì vậy app có thể ghi sự kiện đạt ngay cả khi offline hoặc chưa tải xong lịch sử.

---

## 4. Kết quả chấm phát âm

Dùng **chung** cho engine offline (#13) và API online (#14). Màn phản hồi (#15) chỉ đọc định dạng này. API `POST /api/pronunciation/assess` trả đúng JSON sau:

```json
{
  "overall": 84, "accuracy": 86, "tone": 78, "fluency": 90, "completeness": 100,
  "source": "online",                       // online | offline
  "recognized_text": "你好",
  "syllables": [
    {
      "hanzi": "你",
      "expected": { "initial": "n", "final": "i", "tone": 3 },
      "actual":   { "initial": "n", "final": "i", "tone": 2 },   // null = bỏ sót âm tiết
      "score": 72,
      "status": "warn",                    // ok (xanh) | warn (vàng) | error (đỏ)
      "errors": ["tone"]                   // initial | final | tone | missing | extra
    }
  ]
}
```

- `PinyinService.toPinyin(hanzi)` trả thanh điệu gốc (hiển thị); `toPinyin(hanzi, applySandhi: true)` trả cách đọc sau biến điệu, nên dùng làm `expected` khi chấm.
- Thanh điệu: 1–4, **5 = thanh nhẹ**. Tách âm tiết bằng `splitPinyin()` (trong `pronunciation_scorer.dart`). Khanh có thể thay bằng bản đầy đủ hơn ở #13.
- Ghi âm (`VoiceRecorder.stop()`) trả `Recording(path, duration)`: file WAV 16 kHz mono. Bản giả trả `path = null`.

---

## 5. Mẹo phát âm

File `src/app/assets/data/pronunciation_tips.json` (Hoa #22). Màn phản hồi tra mẹo theo **âm bị sai** (`expected.initial`, `expected.final`, hoặc `tone<N>`):

```json
{ "schemaVersion": 1, "tips": [ {
    "sound": "zh",                 // khoá tra: thanh mẫu, vận mẫu ("ü", "ian"…) hoặc "tone1".."tone5"
    "title": "Âm zh (uốn lưỡi)",
    "mouthVi": "…", "tongueVi": "…", "compareVi": "so sánh với âm tiếng Việt…",
    "examples": ["中 zhōng", "这 zhè"]
} ] }
```

- `sound` phải khớp chính xác `initial`, `finalPart` hoặc `tone<N>` do `splitPinyin()` trả về. Vì vậy dùng `"uan"` cho `j/q/x/y` có pinyin viết `uan`, `"un"` cho `jūn`/`qún`/`yún`, `"ue"` cho `xué`/`yuè`, `"üe"` cho `lüè`, và `"ü"` cho `nǚ`.
- Nếu chưa có mẹo cho khóa âm bị sai, màn phản hồi vẫn hiện hướng dẫn chung theo loại lỗi; âm tiết bị bỏ sót có lời nhắc riêng.

Bộ **test case chấm điểm** (#22 → #16): `nhom11-65ktpm/data/pronunciation/test_cases.json`, mỗi phần tử gồm `{ "id", "reference": {"hanzi","pinyin"}, "spoken_pinyin": "zi4 ji3", "expected": {"min_overall","max_overall","error_syllables":[0]}, "note": "nhầm zh → z" }`.
  - `spoken_pinyin`: pinyin người học đọc, thanh điệu bằng số (1–4, 5 = thanh nhẹ), cách nhau bằng dấu cách.
  - `error_syllables`: chỉ số (từ 0) các âm tiết engine phải ghi nhận có lỗi (`errors` không rỗng), kể cả lỗi nhẹ vẫn tô xanh như nhầm zh → z. `[]` = không âm tiết nào có lỗi.
  - Test `src/app/test/features/pronunciation/pronunciation_test_cases_test.dart` tự đọc mọi ca trong file: thêm ca mới chỉ cần sửa JSON.
  - Ca có `known_gap: true` mô tả giới hạn đã biết của engine; runner bỏ qua kỳ vọng chấm điểm của ca này cho tới khi engine được cải thiện.

---

## 6. Nét chữ Hán

Cùng định dạng `graphics.txt` của [Make Me a Hanzi](https://github.com/skishore/makemeahanzi) (giấy phép Arphic Public License, ghi nguồn trong màn Giới thiệu):

```json
{ "character": "口",
  "strokes": ["M 230 640 L … Z", "…"],          // SVG path từng nét, theo thứ tự viết
  "medians": [[[230,640],[260,40]], …] }        // đường trung tâm từng nét
```

Hệ toạ độ 1024 × 1024, **trục y hướng lên**; đổi sang màn hình bằng `Offset(x, 900 - y)` rồi scale theo ô vẽ. Model: `HanziStrokes`.

---

## 7. Outbox (đồng bộ offline)

Dữ liệu học tập **không gọi thẳng API ghi**, mà đưa vào hàng đợi:

```dart
await ref.read(outboxProvider).enqueue(OutboxItem(kind: 'srs_card', payload: card.toJson()));
```

| `kind` | Gửi tới | Chủ |
|---|---|---|
| `event` | `POST /api/events` (theo lô) | có sẵn |
| `srs_card` | `POST /api/sync/push` | Hoa #20 + Đệ #25 |
| `writing_attempt` | `POST /api/sync/push` | Đệ #27 #25 |
| `pronunciation_attempt` | `POST /api/sync/push` | Khanh #14 + Đệ #25 |

`id` của item (UUID) cũng là id bản ghi trên server, nhờ đó gửi lại không bị ghi trùng. `MemoryOutbox` là bản giả trên RAM (chỉ gửi `event`); bản thật `SQLiteOutbox` (#23, #25) lưu bền vững vào `sync_outbox`, gom lô theo `kind` (`event` ≤ 200 → `/events`, các `kind` khác → `/sync/push`) và retry theo exponential backoff (`2s, 4s, 8s...`, tối đa 5 phút). `SyncService` (#25) tự flush khi app resume (`AppLifecycleListener`), cung cấp `onNetworkRestored()` và `pullAll()` để kéo snapshot về SQLite (`local_user`, `local_srs_cards`, `local_writing_attempts`, `local_events`).

Thẻ SRS gửi payload theo tên cột của `srs_cards`: `id`, `word_key`, `lesson_code`, `word_code`, `card_type`, `ease_factor`, `interval_days`, `repetitions`, `lapses`, `due_date`, `last_reviewed_at`, `updated_at`. `word_key` có dạng `<lesson_code>/<word_code>` để phía đồng bộ ánh xạ tới `words.id`; `card_type` là `hanzi_meaning`, `audio_hanzi` hoặc `pinyin_write`. Mỗi từ đã học tạo một thẻ cho mỗi loại. Bốn nút đánh giá dùng quality SM-2 lần lượt là 1, 3, 4 và 5 (mức Lại 0–1 và Khó 2–3 dùng giá trị đại diện ở ngưỡng đạt).

### API Đồng bộ (#25)

`POST /api/sync/push` (Bearer token):

```json
{
  "items": [
    {
      "id": "6f1c...-uuid-v4",
      "kind": "srs_card",
      "payload": { "word_key": "hsk1-greetings-01/ni-hao", "card_type": "hanzi_meaning", "due_date": "2026-12-01" }
    }
  ]
}
```

- Hỗ trợ `kind`: `srs_card`, `writing_attempt`, `pronunciation_attempt`. `kind` lạ hoặc thiếu trường bắt buộc trả `422`.
- Xử lý idempotent: `srs_card` upsert theo `id` hoặc `(user_id, word_id, card_type)`; `writing_attempt` upsert `WritingAttempt` theo `id` (`hanzi`, `mode`, `wrong_strokes`, `hints_used`, `score`, `duration_ms`, `stroke_errors`); `pronunciation_attempt` upsert `Attempt` theo `id`.
- Phản hồi: `{ "accepted": 1, "updated": 0, "synced_at": "2026-11-30T08:00:00Z" }`.

`GET /api/sync/pull?since=<ISO>` (Bearer token):

- Trả về dữ liệu hiện có của người dùng: `user`, `xp_total`, `streak` (`current_streak`, `longest_streak`, `last_active_date`), `srs_cards`, `writing_attempts`, `events`, `synced_at`. Nếu truyền `since`, chỉ lọc các bản ghi đồng bộ/cập nhật từ thời điểm đó trở đi.

---

## 8. Người dùng và đăng nhập

- API có sẵn (#6): `POST /api/auth/register | login | refresh | logout | forgot-password | reset-password`, `GET /api/me`.
- App: `authRepositoryProvider` có `login`, `register`, `logout`, `currentUser`; `currentUserProvider` trả `UserProfile?`. Sau khi đăng nhập/đăng xuất gọi `ref.invalidate(currentUserProvider)`.
- Dữ liệu học trên máy thuộc về một tài khoản, quản lý bởi `localAccountDataProvider` (`features/auth/application/local_account_data.dart`):
  - Đăng nhập / đăng ký: gọi `switchTo(user.id)` rồi `restore()`. Học khi là khách thì tiến độ được nhập vào tài khoản; máy đang giữ dữ liệu của người khác thì xoá trước, không trộn.
  - Đăng xuất: `flushPending()` gửi nốt kết quả đang chờ, sau đó `clear()` xoá dữ liệu trên máy (dữ liệu trên server giữ nguyên). Còn kết quả chưa gửi được thì hỏi lại người dùng.
- Tài khoản dev (`python -m scripts.seed_dev`): `demo@chailish.dev` (có 30 ngày học, tiến độ lộ trình, thẻ SRS) và `new@chailish.dev` (mới tinh), mật khẩu `Demo12345`. Đăng nhập nhanh bằng menu dev.

---

## 9. Định dạng câu hỏi Kiểm tra đầu vào & Cuối chặng

Dùng **chung** cho Kiểm tra đầu vào (#30) và Kiểm tra cuối chặng (#32).

- **Nguồn dữ liệu đầu vào:** `nhom11-65ktpm/data/quizzes/placement.json` (bản sao đóng gói trong app: `src/app/assets/data/quizzes/placement.json`).
- **Model Dart dùng chung:** `QuizQuestion`, `QuizQuestionType`, `QuizLevel` trong `src/app/lib/core/contracts/models/quiz.dart` (export qua `contracts.dart`).

```json
{
  "schemaVersion": 1,
  "questions": [
    {
      "id": "pl-pinyin-01",
      "type": "listen_choice",
      "level": "PINYIN",
      "promptVi": "Nghe và chọn âm tiết đúng thanh điệu:",
      "hanzi": null,
      "pinyin": null,
      "ttsText": "妈",
      "options": ["mā", "má", "mǎ", "mà"],
      "correctIndex": 0,
      "explanationVi": "Thanh 1 (ā) đọc cao và đều: mā (mẹ)."
    }
  ]
}
```

### Bốn loại câu hỏi (`type`)

| `type` | Mô tả | Trường hiển thị chính |
|---|---|---|
| `listen_choice` | Nghe TTS (`ttsText`) và chọn đáp án đúng (Pinyin, chữ Hán hoặc nghĩa). | `ttsText` (bắt buộc khác rỗng), `options` (4 lựa chọn) |
| `read_tf` | Đọc câu / phát biểu chữ Hán và chọn Đúng hoặc Sai. | `hanzi`, `pinyin` (tùy chọn), `options` (`["Đúng", "Sai"]`) |
| `hanzi_pinyin` | Nhìn chữ Hán chọn Pinyin đúng (hoặc ngược lại). | `hanzi`, `options` (4 lựa chọn) |
| `fill_blank` | Chọn từ thích hợp điền vào chỗ trống `____` trong câu. | `hanzi` (chứa `____`), `pinyin` (tùy chọn), `options` (4 lựa chọn) |

### Quy ước các trường

| Trường | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `id` | `string` | Có | Mã câu hỏi duy nhất (vd. `pl-pinyin-01`, `stage-hsk1-01`). |
| `type` | `string` | Có | Một trong: `listen_choice`, `read_tf`, `hanzi_pinyin`, `fill_blank`. |
| `level` | `string` | Có | Một trong: `PINYIN`, `HSK1`, `HSK2`. |
| `promptVi` | `string` | Có | Yêu cầu câu hỏi bằng tiếng Việt. |
| `hanzi` | `string \| null` | Không | Chữ Hán hoặc câu chứa chỗ trống `____`. |
| `pinyin` | `string \| null` | Không | Phiên âm Pinyin đi kèm (để `null` nếu đang hỏi nhận diện Pinyin). |
| `ttsText` | `string \| null` | Không | Văn bản tiếng Trung để đọc qua `TtsService` (`ttsServiceProvider`). Bắt buộc khác rỗng với `listen_choice`. |
| `options` | `string[]` | Có | Danh sách phương án trả lời (ít nhất 2 phương án). |
| `correctIndex` | `int` | Có | Chỉ số (0-based) phương án đúng trong `options` (`0 <= correctIndex < options.length`). |
| `explanationVi` | `string` | Có | Giải thích ngắn gọn bằng tiếng Việt hiển thị sau khi người học chọn đáp án. |

### API Kiểm tra đầu vào (#30)

`POST /api/placement-test` (Bearer token):

```json
{
  "answers": [
    { "question_id": "pl-pinyin-01", "selected_index": 0 }
  ],
  "breakdown": {
    "pinyin_correct": 4, "pinyin_total": 5,
    "hsk1_correct": 4, "hsk1_total": 5,
    "hsk2_correct": 2, "hsk2_total": 5
  },
  "score": 66.7,
  "duration_sec": 180,
  "event_id": "6f1c…-uuid-v4"
}
```

Gửi tối thiểu một trong `answers`, `breakdown` hoặc `score`. Server chấm / kiểm tra kết quả, gán `user.level` (`beginner` | `HSK1` | `HSK2`), đặt `user.placement_done = true`, mở khóa các `PathNode` tương ứng trong `user_path_progress`, ghi sự kiện `placement_completed` qua `record_events()`, và trả về:

```json
{
  "assigned_level": "HSK1",
  "score": 66.7,
  "correct_count": 10,
  "total_questions": 15,
  "breakdown": {
    "pinyin_correct": 4, "pinyin_total": 5,
    "hsk1_correct": 4, "hsk1_total": 5,
    "hsk2_correct": 2, "hsk2_total": 5
  },
  "unlocked_count": 4,
  "placement_done": true,
  "starting_node": {
    "id": 4,
    "title": "Thời gian trong ngày",
    "order_index": 4,
    "node_type": "lesson",
    "lesson_id": 4,
    "stage_id": 1,
    "stage_code": "hsk1-stage-1",
    "stage_title": "HSK 1 - Khởi động",
    "stage_level": "HSK1"
  }
}
```
