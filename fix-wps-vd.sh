#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "Vui lòng chạy script với quyền root/sudo: sudo bash $0"
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive
GITHUB_DOTM_URL="https://raw.githubusercontent.com/longnguyen2026/office/main/Normal.dotm"
TMP_DOTM="/tmp/fahasa-normal-template.dotm"

cleanup_tmp() {
    rm -f "$TMP_DOTM" 2>/dev/null || true
}
trap cleanup_tmp EXIT

prepare_dpkg_clean() {
    if command -v dkms >/dev/null 2>&1 && dkms status 2>/dev/null | grep -qi "ovpn-dco"; then
        dkms remove -m ovpn-dco --all 2>/dev/null || true
    fi
    rm -rf /var/lib/dkms/ovpn-dco 2>/dev/null || true
    dpkg --remove --force-all ovpn-dco-dkms ovpn-dco 2>/dev/null || true
    apt-get purge -y "ovpn-dco*" >/dev/null 2>&1 || true

    if ! pgrep -x apt >/dev/null 2>&1 && ! pgrep -x apt-get >/dev/null 2>&1 && ! pgrep -x dpkg >/dev/null 2>&1; then
        rm -f /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/cache/apt/archives/lock 2>/dev/null || true
    fi

    dpkg --configure -a || true
    apt-get install -f -y
}

echo "[1/6] Kiểm tra hệ thống gói và cài đặt công cụ hỗ trợ (curl, unzip, cabextract, fontconfig)..."
prepare_dpkg_clean
apt-get update -y
apt-get install -y curl unzip cabextract fontconfig

echo "[2/6] Dọn tiến trình WPS Office cũ và wpscloudsvr..."
pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
pkill -9 -f "wpscloudsvr" 2>/dev/null || true

echo "[3/6] Cập nhật biến môi trường bộ gõ (Fcitx5 / IBus) cho wrapper WPS Office..."
IM_BLOCK_START="# >>> FAHASA IME FIX >>>"
IM_BLOCK_END="# <<< FAHASA IME FIX <<<"
IM_LINES='if pgrep -x fcitx5 >/dev/null 2>&1; then
  export GTK_IM_MODULE=fcitx
  export QT_IM_MODULE=fcitx
  export XMODIFIERS=@im=fcitx
elif pgrep -x ibus-daemon >/dev/null 2>&1; then
  export GTK_IM_MODULE=ibus
  export QT_IM_MODULE=ibus
  export XMODIFIERS=@im=ibus
else
  export GTK_IM_MODULE=fcitx
  export QT_IM_MODULE=fcitx
  export XMODIFIERS=@im=fcitx
fi'

updated=0
for wrapper in /usr/bin/wps /usr/bin/et /usr/bin/wpp; do
    if [[ -f "$wrapper" ]]; then
        [[ -f "${wrapper}.bak" ]] || cp -f "$wrapper" "${wrapper}.bak"
        python3 - "$wrapper" "$IM_BLOCK_START" "$IM_BLOCK_END" "$IM_LINES" <<'PY'
import sys

path, start_marker, end_marker, im_lines = sys.argv[1:5]
with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

for old_s, old_e in [("# >>> FAHASA FCITX5 IME FIX >>>", "# <<< FAHASA FCITX5 IME FIX <<<")]:
    if old_s in content and old_e in content:
        pre, rest = content.split(old_s, 1)
        _, post = rest.split(old_e, 1)
        if post.startswith("\n"):
            post = post[1:]
        content = pre + post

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

echo "[4/6] Cấu hình Fontconfig chống nhảy font tiếng Việt cho WPS..."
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

target_users=()
[[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]] && target_users+=("${SUDO_USER}")
for u in it nhanvien fhs long; do
    if id "$u" >/dev/null 2>&1; then
        target_users+=("$u")
    fi
done
mapfile -t unique_users < <(printf '%s\n' "${target_users[@]}" | awk '!seen[$0]++')

echo "[5/6] Tắt tăng tốc phần cứng và dọn cache WPS chống đơ lag..."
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

echo "[6/6] Đồng bộ template Normal.dotm khóa Times New Roman cho các tài khoản..."
src_dotm=""
for cand in \
    "/home/long/.local/share/Kingsoft/office6/templates/wps/en_US/Normal.dotm" \
    "/home/long/.local/share/Kingsoft/office6/templates/wps/vi_VN/Normal.dotm"; do
    if [[ -f "$cand" && -s "$cand" ]]; then
        src_dotm="$cand"
        break
    fi
done

if [[ -z "$src_dotm" ]]; then
    existing_dotm=$(find /home -path "*/.local/share/Kingsoft/office6/templates/wps/*/Normal.dotm" -type f -size +0c 2>/dev/null | head -n 1 || true)
    [[ -n "$existing_dotm" ]] && src_dotm="$existing_dotm"
fi

if [[ -z "$src_dotm" ]]; then
    if curl -fsSL "$GITHUB_DOTM_URL" -o "$TMP_DOTM" 2>/dev/null && [[ -s "$TMP_DOTM" ]]; then
        src_dotm="$TMP_DOTM"
    fi
fi

if [[ -n "$src_dotm" && -f "$src_dotm" ]]; then
    for u in "${unique_users[@]}"; do
        u_home=$(getent passwd "$u" | cut -d: -f6)
        [[ -n "$u_home" && -d "$u_home" ]] || continue

        tpl_base="$u_home/.local/share/Kingsoft/office6/templates/wps"
        tpl_dirs=$(find "$tpl_base" -mindepth 1 -maxdepth 1 -type d 2>/dev/null || true)
        [[ -z "$tpl_dirs" ]] && tpl_dirs="$tpl_base/en_US"

        while IFS= read -r d; do
            [[ -n "$d" ]] || continue
            mkdir -p "$d"
            if [[ -f "$d/Normal.dotm" && "$d/Normal.dotm" != "$src_dotm" && ! -f "$d/Normal.dotm.bak" ]]; then
                cp -f "$d/Normal.dotm" "$d/Normal.dotm.bak" 2>/dev/null || true
            fi
            if [[ "$d/Normal.dotm" != "$src_dotm" ]]; then
                cp -f "$src_dotm" "$d/Normal.dotm"
            fi
            chown -R "$u:$u" "$u_home/.local/share/Kingsoft" 2>/dev/null || true
            echo "  - Đã đồng bộ Normal.dotm cho [$u]: $d/Normal.dotm"
        done <<< "$tpl_dirs"
    done
else
    echo "  - Bỏ qua đồng bộ Normal.dotm (chưa có file nguồn cục bộ hoặc chưa tải được từ GitHub)."
fi

echo "Hoàn tất [6/6]. Mở lại WPS Office từ menu/shortcut để kiểm tra."
echo "Lưu ý: Nhớ vào WPS, nhấn Ctrl+D và chọn font mặc định cho 3 dòng Times New Roman."
