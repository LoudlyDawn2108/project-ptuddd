# Báo cáo cuối kỳ: sửa trên Markdown, sinh ra Word bằng script

**Chỉ sửa `report/baocao.md`.** File `docs/baocao_doan.docx` được sinh lại hoàn toàn mỗi lần chạy script; sửa thẳng trong Word sẽ bị ghi đè.

Chạy từ thư mục `nhom11-65ktpm/`:

```bash
uv run scripts/md2docx.py          # → docs/baocao_doan.docx
uv run scripts/md2docx.py --pdf    # thêm docs/baocao_doan.pdf, mục lục được cập nhật sẵn
```

Cần cài: [`uv`](https://docs.astral.sh/uv/) (tự cài thư viện Python), `pandoc` ≥ 3, Mermaid CLI (`npm i -g @mermaid-js/mermaid-cli`). Muốn xuất PDF thì cần thêm LibreOffice.

Mở `.docx` bằng Word, chọn **Yes** khi được hỏi cập nhật trường để hiện mục lục và số trang.

## Cấu trúc thư mục

| Đường dẫn | Nội dung |
|---|---|
| `baocao.md` | Toàn bộ nội dung báo cáo |
| `images/ui-*.jpg` | Ảnh giao diện, mỗi hình ghép 2 đến 3 màn |
| `images/man-hinh-*.jpg` | Ảnh ở các cỡ màn hình (mục 3.3) |
| `use-case.svg` | Nguồn sơ đồ ca sử dụng; sửa xong xuất lại `images/use-case.png` |
| `build/` | File trung gian: sơ đồ đã vẽ, kiểu chữ. Không commit, xoá được |

## Viết nội dung

- **Trang bìa** nằm ở phần YAML đầu file.
- **Chương, mục:** `#`, `##`, `###`. Mỗi `#` tự sang trang mới, mục lục tự sinh từ ba cấp này.
- **Bảng:** dòng chú thích `**Bảng 5. Tên bảng**` đặt ngay trên bảng Markdown.
- **Ảnh:** `![Hình 16. Tên hình](images/ui-tai-khoan.jpg)<!-- width=15.5cm -->`, bên dưới là dòng `*Hình 16. Tên hình*` để hiện chú thích trên GitHub (bản Word tự bỏ dòng này).
- **Sơ đồ:** khối ` ```mermaid `, dòng đầu là `%% Hình 6. Tên hình`, dòng sau (tuỳ chọn) là `%% width: 14cm`. Dưới khối cũng có dòng `*Hình 6. Tên hình*`.
- **Mục lục, danh mục hình, bảng:** nằm giữa các cặp `<!-- MUC_LUC -->`, `<!-- DANH_MUC_HINH -->`, `<!-- DANH_MUC_BANG -->`; script tự cập nhật, không sửa tay.
- **Số hình và bảng đánh bằng tay** theo thứ tự xuất hiện. Thêm hoặc bớt một hình thì đánh lại số các hình sau và các chỗ nhắc tới chúng.

Khổ giấy, lề, kiểu chữ nằm trong hàm `build_reference()` của `scripts/md2docx.py`.
