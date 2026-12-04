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

echo "[1/4] Dọn tiến trình WPS Office cũ và wpscloudsvr..."
pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
pkill -9 -f "wpscloudsvr" 2>/dev/null || true

echo "[2/4] Cập nhật biến môi trường Fcitx5 cho wrapper WPS Office..."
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

echo "[3/4] Cấu hình Fontconfig chống nhảy font tiếng Việt cho WPS..."
mkdir -p /etc/fonts/conf.d
cat <<'EOF' > /etc/fonts/conf.d/99-wps-vietnamese-fix.conf
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <match target="pattern">
    <test name="lang" compare="contains">
      <string>vi</string>
    </test>
    <edit name="family" mode="prepend">
      <string>Liberation Sans</string>
      <string>Noto Sans</string>
    </edit>
  </match>
  <match target="pattern">
    <test qual="any" name="family">
      <string>Times New Roman</string>
    </test>
    <edit name="family" mode="prepend" binding="same">
      <string>Liberation Serif</string>
    </edit>
  </match>
</fontconfig>
EOF
fc-cache -f

echo "[4/4] Tắt tăng tốc phần cứng và dọn cache WPS chống đơ lag..."
target_users=()
[[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]] && target_users+=("${SUDO_USER}")
for u in it nhanvien fhs; do
    if id "$u" >/dev/null 2>&1; then
        target_users+=("$u")
    fi
done

mapfile -t unique_users < <(printf '%s\n' "${target_users[@]}" | awk '!seen[$0]++')

for u in "${unique_users[@]}"; do
    user_home=$(getent passwd "$u" | cut -d: -f6)
    [[ -n "$user_home" && -d "$user_home" ]] || continue

    conf_dir="${user_home}/.config/Kingsoft"
    conf_file="${conf_dir}/Office.conf"
    mkdir -p "$conf_dir"

    python3 - "$conf_file" <<'PY'
import os, sys

conf = sys.argv[1]
lines = []
if os.path.exists(conf):
    with open(conf, "r", encoding="utf-8", errors="replace") as f:
        lines = f.readlines()

filtered = [
    l for l in lines
    if not l.strip().startswith(("common\\EnableHardwareAcceleration=", "wpscloudsvr\\"))
]
if not any(l.strip() == "[6.0]" for l in filtered):
    filtered.insert(0, "[6.0]\n")

out = []
inserted = False
for l in filtered:
    out.append(l)
    if l.strip() == "[6.0]" and not inserted:
        out.append("common\\EnableHardwareAcceleration=false\n")
        inserted = True

with open(conf, "w", encoding="utf-8") as f:
    f.writelines(out)
PY

    rm -rf "${user_home}/.cache/Kingsoft" "${user_home}/.local/share/Kingsoft/office6/data/backup/"*.tmp 2>/dev/null || true
    chown -R "$u:$u" "$conf_dir" 2>/dev/null || true
    echo "  - Đã tối ưu cấu hình & dọn cache cho user: $u"
done

echo "CẦN ĐỌC DÒNG NÀY => Hoàn tất. Mở lại WPS Office và kiểm tra (lưu ý: nếu tài liệu mới vẫn dùng font mặc định cũ, nhấn Ctrl+D chọn Times New Roman trên 3 dòng -> Default)."
