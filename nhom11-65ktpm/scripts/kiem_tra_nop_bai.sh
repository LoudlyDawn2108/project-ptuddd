#!/usr/bin/env bash
# Kiểm tra nhanh các quy định nộp bài của học phần (README gốc, mục 3, 4, 9) trước khi mở PR nộp bài.
#   bash nhom11-65ktpm/scripts/kiem_tra_nop_bai.sh                 # kiểm tra commit hiện tại
#   bash nhom11-65ktpm/scripts/kiem_tra_nop_bai.sh <ref-main-goc>  # thêm: chỉ được đổi file trong thư mục nhóm
#                                                                  # so với nhánh main của kho gốc
# Ví dụ ref main gốc: git fetch https://github.com/oanhcuongdo/project-ptuddd.git main && dùng FETCH_HEAD
# Chỉ đọc, không sửa gì. Thoát mã 1 nếu có mục BẮT BUỘC chưa đạt.
set -uo pipefail

GROUP="nhom11-65ktpm"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
BASE_REF="${1:-}"
fail=0
warn=0

ok()   { printf '  [OK]   %s\n' "$1"; }
bad()  { printf '  [LỖI]  %s\n' "$1"; fail=1; }
note() { printf '  [CẢNH BÁO] %s\n' "$1"; warn=1; }

echo "==> 1. Tên thư mục nhóm"
if [[ "$GROUP" =~ ^[a-z0-9]+(-[a-z0-9]+)+$ ]] && [ -d "$GROUP" ]; then
    ok "$GROUP/ đúng định dạng <tennhom-tenlop> (chữ thường, không dấu, nối bằng -)"
else
    bad "Thư mục $GROUP/ không tồn tại hoặc sai định dạng"
fi

echo "==> 2. Tệp danhsachnhom.md"
DS="$GROUP/danhsachnhom.md"
if [ -f "$DS" ]; then
    ok "$DS có mặt"
    # Cột phải nằm trong dòng tiêu đề của bảng thành viên (dòng bảng đầu tiên có "Họ và Tên")
    header=$(grep -m1 -iE '^\|.*Họ và Tên' "$DS" || true)
    if [ -z "$header" ]; then
        bad "Không tìm thấy bảng thành viên (dòng tiêu đề có cột Họ và Tên)"
    fi
    for col in "STT" "Họ và Tên" "Mã Sinh Viên" "Lớp Sinh Hoạt" "Vai Trò" "Nhiệm Vụ" "Đóng Góp" "Email"; do
        if printf '%s' "$header" | grep -qi "$col"; then ok "Bảng có cột: $col"; else bad "Bảng thiếu cột bắt buộc: $col"; fi
    done
    for info in "Tên đề tài" "Lớp học phần" "Giảng viên"; do
        if grep -qi "$info" "$DS"; then ok "Có thông tin: $info"; else bad "Thiếu thông tin: $info"; fi
    done
    if grep -qiE "flutter run|Khởi chạy|Cài đặt" "$DS"; then ok "Có hướng dẫn cài đặt / khởi chạy"; else bad "Thiếu hướng dẫn cài đặt / khởi chạy"; fi
else
    bad "Thiếu $DS"
fi

echo "==> 3. Tệp rác / tệp cấm commit (README gốc mục 4)"
forbidden=$(git ls-files -- "$GROUP" | grep -E \
    '(^|/)(node_modules|build|dist|bin|obj|out|\.gradle|Pods|\.dart_tool|\.pub-cache|\.pub|\.vscode|\.idea)/|(^|/)\.packages$|\.(apk|aab|ipa|keystore|jks|swp|swo)$|\.dSYM/|(^|/)(\.DS_Store|Thumbs\.db)$|(^|/)\.env(\.[^/]*)?$' \
    | grep -vE '(^|/)\.env\.example$' || true)
if [ -z "$forbidden" ]; then
    ok "Không có tệp cấm trong thư mục nhóm"
else
    bad "Có tệp cấm đang được commit:"
    printf '         %s\n' $forbidden
fi

echo "==> 4. Khoá bí mật lọt vào mã nguồn"
secrets=$(git grep -nIE 'sk-ant-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|(AZURE_SPEECH_KEY|ANTHROPIC_API_KEY|OPENAI_API_KEY|SECRET_KEY|SMTP_PASSWORD)[[:space:]]*[:=][[:space:]]*"?[A-Za-z0-9+/_-]{24,}' -- "$GROUP" \
    ':!*.env.example' ':!*test*' ':!*.md' || true)
if [ -z "$secrets" ]; then
    ok "Không thấy khoá API / khoá bí mật trong tệp đã commit"
else
    bad "Nghi lộ khoá bí mật (kiểm tra và thu hồi khoá nếu đúng):"
    printf '%s\n' "$secrets" | sed 's/^/         /'
fi

echo "==> 5. Tệp lớn (> 10 MB)"
large=$(git ls-files -z -- "$GROUP" | xargs -0 -I{} sh -c 'f="{}"; [ -f "$f" ] && s=$(wc -c < "$f") && [ "$s" -gt 10485760 ] && echo "$f ($((s/1048576)) MB)"' || true)
if [ -z "$large" ]; then ok "Không có tệp > 10 MB"; else note "Tệp lớn, cân nhắc bỏ khỏi repo:"; printf '         %s\n' "$large"; fi

echo "==> 6. Chỉ thay đổi trong thư mục nhóm"
if [ -n "$BASE_REF" ]; then
    outside=$(git diff --name-only "$BASE_REF"...HEAD | grep -v "^$GROUP/" || true)
    if [ -z "$outside" ]; then
        ok "Mọi thay đổi so với $BASE_REF đều nằm trong $GROUP/"
    else
        bad "Có tệp thay đổi ngoài $GROUP/ (không được sửa tệp gốc / tệp nhóm khác):"
        printf '         %s\n' $outside
    fi
else
    note "Bỏ qua: truyền ref nhánh main của kho gốc để kiểm tra (xem đầu tệp)"
fi

echo
if [ "$fail" -ne 0 ]; then
    echo "==> CHƯA ĐẠT: sửa các mục [LỖI] trước khi mở PR nộp bài."
    exit 1
fi
[ "$warn" -ne 0 ] && echo "==> ĐẠT các mục bắt buộc (còn cảnh báo, xem ở trên)." || echo "==> ĐẠT tất cả các mục."
