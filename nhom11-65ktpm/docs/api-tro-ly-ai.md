# API trợ lý ôn bài AI

Server làm trung gian gọi AI. Nhóm dùng **NVIDIA Nemotron** qua API tương thích OpenAI; đổi sang Claude hoặc OpenAI chỉ cần sửa `.env`. Khóa API chỉ nằm trên server. Mọi endpoint cần `Authorization: Bearer <access_token>`.

## Chọn nhà cung cấp AI (`.env` của server)

| Biến | Mặc định | Ý nghĩa |
|:--|:--|:--|
| `AI_PROVIDER` | `anthropic` | `openai` (OpenAI và mọi dịch vụ tương thích, gồm Nemotron) hoặc `anthropic` (Claude) |
| `ANTHROPIC_API_KEY` / `ANTHROPIC_MODEL` | — / `claude-opus-5-5` | Đổi `claude-haiku-5-5` để giảm chi phí |
| `OPENAI_API_KEY` / `OPENAI_MODEL` | — / `gpt-5-mini` | Tên model theo dịch vụ ở `OPENAI_BASE_URL` |
| `OPENAI_BASE_URL` | trống | Địa chỉ dịch vụ tương thích OpenAI, vd. `http://127.0.0.1:8082/v1` |
| `OPENAI_REASONING_EFFORT_ENABLED` | `true` | Tắt nếu model không hỗ trợ `reasoning_effort` |
| `AI_CHAT_EFFORT` / `AI_GRAMMAR_EFFORT` | `low` / `medium` | Độ sâu suy luận. **Với Nemotron đặt `none`**: mô hình bỏ phần "suy nghĩ", một lượt từ khoảng 20–25 giây còn khoảng 3 giây |
| `AI_DAILY_MESSAGE_LIMIT` / `AI_DAILY_CONVERSATION_LIMIT` | 40 / 10 | Giới hạn mỗi người mỗi ngày (giờ Việt Nam) |
| `AI_MAX_TURNS` / `AI_MAX_MESSAGE_CHARS` | 8 / 120 | Số lượt mỗi phiên, độ dài tối đa một câu trả lời |

## Luồng sử dụng trên app

1. `POST /api/ai/conversations` `{"lesson_id": 1}` → `201` phiên mới, `messages[0]` là câu mở đầu của AI (`content` Hán tự, `pinyin`, `translation_vi`, `suggested_replies`). Thêm `"focus_grammar_point": "gp-shi"` để mở phiên chỉ ôn riêng một điểm ngữ pháp hay sai (xem [Gợi ý ôn](#gợi-ý-ôn-ngữ-pháp-hay-sai)); phiên trả về có `focus: {id, pattern}`.
2. `POST /api/ai/conversations/{id}/messages` `{"content": "我是学生。", "input_method": "text" | "voice"}` → luồng **Server-Sent Events**:

   | event | data | App làm gì |
   |:--|:--|:--|
   | `user_message` | `{id}` | Gắn id cho bong bóng của người học |
   | `delta` | `{text}` | Nối vào bong bóng AI (hiệu ứng gõ chữ) |
   | `message` | tin nhắn AI hoàn chỉnh | Thay bong bóng tạm bằng bản đầy đủ (pinyin, nghĩa, gợi ý) |
   | `done` | `{turn_count, max_turns, should_finish, messages_used_today, messages_limit}` | AI đã nói xong, mở khoá ô nhập để người học trả lời tiếp. `should_finish = true` → mời xem tổng kết |
   | `grammar` | phân tích ngữ pháp (xem dưới) | Hiện điểm/lỗi dưới câu của người học |
   | `grammar_error` | `{message}` | Phân tích lỗi, hội thoại vẫn tiếp tục |
   | `error` | `{message, retryable}` | Bỏ bong bóng AI tạm; câu của người học không bị tính lượt, có thể gửi lại |

   `grammar` / `grammar_error` chạy song song nên có thể tới **trước hoặc sau** `done`; luồng chỉ đóng sau khi có kết quả. App rời màn giữa chừng thì server vẫn phân tích nốt và lưu lại.

3. `POST /api/ai/conversations/{id}/finish` → tổng kết: `summary.overall_score`, `turns`, `correct_sentences`, `error_counts`, `top_errors`, `grammar_points_to_review` (mẫu câu của bài, vd. `A 是 B`), `comment_vi`, và phần phát âm: `pronunciation_score` (`null` nếu không có câu nói nào được chấm), `spoken_turns`, `weak_syllables`.
4. `GET /api/ai/conversations?lesson_id=` (lịch sử), `GET /api/ai/conversations/{id}` (xem lại kèm phân tích từng câu), `GET /api/ai/usage` (lượt còn lại hôm nay).

Mã lỗi: `404` bài học/phiên không tồn tại hoặc không phải của bạn · `409` phiên đã kết thúc hoặc đủ lượt · `422` câu trống/quá dài · `429` hết lượt hôm nay · `502` AI lỗi khi mở đầu phiên · `503` server chưa cấu hình AI.

## Chấm phát âm câu nói

Người học trả lời bằng giọng nói thì app chấm như màn Luyện phát âm (`pronunciationScorerProvider`: online nếu server có khóa Azure, không thì chấm trên máy), rồi lưu vào tin nhắn:

`PUT /api/ai/conversations/{id}/messages/{message_id}/pronunciation` — body là `PronunciationResult` (mục 4 của [hợp đồng dữ liệu](hop-dong-du-lieu.md)). Tin nhắn trả về ở các API khác có thêm trường `pronunciation` (`null` nếu chưa chấm). Mỗi câu được chấm ghi một sự kiện `pronunciation_scored`.

| Người học làm gì | App gửi câu nào | Chấm phát âm |
|:--|:--|:--|
| Chọn câu mẫu, bấm micro, đọc đúng hoặc trệch vài âm (学生 → 学上) | Câu mẫu | So với câu mẫu, chỉ ra âm và thanh sai |
| Nói tự do rồi sửa chữ máy nghe nhầm | Câu đã sửa | So câu đã sửa với chữ máy nghe được |
| Nói tự do, máy nghe đúng cả câu | Câu đã nói | Online: chấm từ âm thanh. Trên máy: chỉ báo "Máy nghe rõ cả câu", **không cho điểm**, vì so chữ với chính nó thì luôn được 100 |

App chỉ ghi âm khi server chấm được online; chấm trên máy chỉ cần chữ nhận dạng được. File ghi âm bị xóa ngay sau khi chấm.

## Gợi ý ôn ngữ pháp hay sai

`GET /api/ai/grammar-review` gom lỗi của 60 câu trả lời gần nhất, mọi phiên, tối đa 5 mục, hay sai nhất trước:

```json
{
  "answers_analyzed": 12,
  "items": [{"key": "gp-shi", "kind": "grammar_point", "title": "A 是 B", "error_count": 2,
             "explanation_vi": "Câu khẳng định với 是 (là).", "examples": ["我是学生。"],
             "lesson_id": 1, "lesson_title": "Chào hỏi cơ bản",
             "mistakes": [{"sentence": "我学生。", "corrected_sentence": "我是学生。",
                           "span": "我学生", "correction": "我是学生", "explanation_vi": "..."}]}]
}
```

- `kind = grammar_point`: gắn được với điểm ngữ pháp của bài, dùng `key` làm `focus_grammar_point`. Tự rời danh sách khi dùng đúng lại 2 câu liên tiếp.
- `kind = error_type`: lỗi không gắn với điểm nào (`key = "type:word_order"`...), ôn lại cả bài. Rời danh sách sau 5 câu liên tiếp không mắc lại.

App hiện ở thẻ "Ngữ pháp hay sai cần ôn" (Trang chủ, tổng kết, lịch sử trò chuyện) và màn `/ai-chat/grammar-review`.

## Khuôn phân tích ngữ pháp (`grammar`)

```json
{
  "original_sentence": "我学生。",
  "corrected_sentence": "我是学生。",
  "corrected_pinyin": "wǒ shì xuésheng.",
  "components": [{"text": "我", "pinyin": "wǒ", "role": "subject", "label_vi": "Chủ ngữ"}],
  "errors": [{"span": "我学生", "correction": "我是学生", "error_type": "verb_usage",
              "explanation_vi": "Thiếu động từ 是 ...", "grammar_point_id": "gp-shi",
              "grammar_point_label": "A 是 B"}],
  "error_types": ["verb_usage"],
  "grammar_point_ids": ["gp-shi"],
  "score": 70,
  "overall_comment_vi": "Cố gắng tốt!"
}
```

`role`: `subject` · `predicate` · `object` · `adverbial` · `attributive` · `complement` · `measure_word` · `particle` · `other`.
`error_type`: `word_order` · `measure_word` · `missing_le` · `bu_mei_confusion` · `missing_particle` · `wrong_word` · `verb_usage` · `adverb_usage` · `missing_component` · `redundant_word` · `other`.

## Ngữ cảnh bài học

AI dùng `lessons.title/topic/description`, `lessons.ai_scenario` (`aiRole`, `learnerRole`, `situation`, `openingLine`), `lessons.grammar_points` (`id`, `pattern`, `explanationVi`, `examples`) và từ vựng của bài hiện tại cùng mọi bài đã học trước đó, gồm cả khóa trước (học HSK 2 thì AI dùng được từ và ngữ pháp của HSK 1). Khi nạp dữ liệu bài học (#18) nên điền đủ hai trường `ai_scenario` và `grammar_points` để AI đóng vai đúng chủ đề.

## Đánh giá chất lượng phân tích

`tests/data/grammar_eval_cases.json` chứa câu đúng và các lỗi điển hình của người Việt (thiếu 是, sai trật tự trạng ngữ thời gian/địa điểm, thiếu lượng từ, nhầm 不/没, thiếu 了/吗/的, sai vị trí 也). Chạy thủ công (gọi API thật, tốn phí): `python -m scripts.eval_grammar`.
