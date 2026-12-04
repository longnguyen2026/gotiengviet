#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "Vui lòng chạy script với quyền root/sudo: sudo bash $0"
    exit 1
fi

IM_BLOCK_START="# >>> FAHASA FCITX5 IME FIX >>>"
IM_BLOCK_END="# <<< FAHASA FCITX5 IME FIX <<<"
IM_LINES='export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx'

echo "[1/3] Dọn tiến trình WPS Office cũ đang chạy ngầm..."
pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
pkill -9 -f "wpscloudsvr" 2>/dev/null || true

echo "[2/3] Cập nhật biến môi trường Fcitx5 cho wrapper WPS Office..."
updated=0
for wrapper in /usr/bin/wps /usr/bin/et /usr/bin/wpp; do
    if [[ -f "$wrapper" ]]; then
        [[ -f "${wrapper}.bak" ]] || cp -f "$wrapper" "${wrapper}.bak"
        python3 - "$wrapper" "$IM_BLOCK_START" "$IM_BLOCK_END" "$IM_LINES" <<'PY'
import sys

path, start_marker, end_marker, im_lines = sys.argv[1:5]
with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

block = f"{start_marker}\n{im_lines}\n{end_marker}\n"

if start_marker in content and end_marker in content:
    pre, rest = content.split(start_marker, 1)
    _, post = rest.split(end_marker, 1)
    if post.startswith("\n"):
        post = post[1:]
    new_content = pre + block + post
else:
    lines = content.splitlines(keepends=True)
    if lines and lines[0].startswith("#!"):
        new_content = lines[0] + block + "".join(lines[1:])
    else:
        new_content = block + content

if new_content != content:
    with open(path, "w", encoding="utf-8") as f:
        f.write(new_content)
PY
        chmod +x "$wrapper"
        bash -n "$wrapper"
        echo "  - Đã cập nhật & kiểm tra cú pháp: $wrapper"
        updated=$((updated + 1))
    fi
done

if [[ "$updated" -eq 0 ]]; then
    echo "Không tìm thấy /usr/bin/wps, /usr/bin/et hoặc /usr/bin/wpp."
    exit 1
fi

echo "[3/3] Hoàn tất."
echo "Hãy mở lại WPS Office từ menu/shortcut và kiểm tra gõ tiếng Việt có dấu."
