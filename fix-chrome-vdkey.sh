#!/usr/bin/env bash
set -euo pipefail
# Fix lỗi Chrome không gõ được tiếng việt VDkey (giữ cấu hình cố định sau khi khởi động lại)

echo "=== [1/3] XÁC ĐỊNH TÀI KHOẢN NGƯỜI DÙNG ==="
LOGIN_USER=$(logname 2>/dev/null || true)
SESSION_USER=""
if command -v loginctl >/dev/null 2>&1; then
    SESSION_USER=$(loginctl list-sessions --no-legend 2>/dev/null | awk '{print $3}' | grep -v '^root$' | head -n 1 || true)
fi
WHO_USER=$(who 2>/dev/null | awk '{print $1}' | grep -v '^root$' | head -n 1 || true)

ACTUAL_USER="${SUDO_USER:-${USER:-}}"
if [[ -z "$ACTUAL_USER" || "$ACTUAL_USER" == "root" ]]; then
    ACTUAL_USER="${LOGIN_USER:-${SESSION_USER:-$WHO_USER}}"
fi

target_users=()
[[ -n "$ACTUAL_USER" && "$ACTUAL_USER" != "root" ]] && target_users+=("$ACTUAL_USER")
for candidate in it fhs long nhanvien; do
    if id "$candidate" >/dev/null 2>&1; then
        target_users+=("$candidate")
    fi
done
mapfile -t unique_users < <(printf '%s\n' "${target_users[@]}" | awk '!seen[$0]++')

if [[ ${#unique_users[@]} -eq 0 ]]; then
    echo "Không tìm thấy tài khoản người dùng hợp lệ."
    exit 1
fi
echo "-> Tài khoản áp dụng: ${unique_users[*]}"

echo "=== [2/3] TẠO WRAPPER X11 & CẤU HÌNH ĐỒNG BỘ FCITX5 CỐ ĐỊNH ==="
if [[ -x /usr/bin/google-chrome-stable ]]; then
    sudo tee /usr/local/bin/google-chrome-stable >/dev/null <<'EOF'
#!/usr/bin/env bash
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export QT_IM_MODULES="wayland;fcitx"
export XMODIFIERS=@im=fcitx
exec /usr/bin/google-chrome-stable --ozone-platform=x11 "$@"
EOF
    sudo chmod +x /usr/local/bin/google-chrome-stable
fi

for u in "${unique_users[@]}"; do
    u_uid=$(id -u "$u")
    u_home=$(getent passwd "$u" | cut -d: -f6)
    [[ -n "$u_home" && -d "$u_home" ]] || continue

    sudo -u "$u" mkdir -p \
        "$u_home/.config" \
        "$u_home/.config/environment.d" \
        "$u_home/.config/autostart" \
        "$u_home/.local/share/applications" </dev/null

    # 1. Ghi cờ --ozone-platform=x11 vào chrome-flags.conf
    sudo tee "$u_home/.config/chrome-flags.conf" >/dev/null <<'EOF'
--ozone-platform=x11
EOF
    sudo chown "$u:$u" "$u_home/.config/chrome-flags.conf"

    # 2. Lưu biến môi trường Fcitx5 cố định cho user sau khi reboot
    sudo tee "$u_home/.config/environment.d/90-fcitx5-chrome.conf" >/dev/null <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
QT_IM_MODULES=wayland;fcitx
XMODIFIERS=@im=fcitx
EOF
    sudo chown "$u:$u" "$u_home/.config/environment.d/90-fcitx5-chrome.conf"

    # 3. Tạo autostart nạp biến sớm vào D-Bus / systemd khi đăng nhập phiên desktop
    sudo tee "$u_home/.config/autostart/fcitx5-env-sync.desktop" >/dev/null <<'EOF'
[Desktop Entry]
Type=Application
Name=Fcitx5 Environment Sync
Exec=/bin/bash -c "dbus-update-activation-environment --systemd GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS; systemctl --user import-environment GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS"
X-KDE-AutostartPhase=0
NoDisplay=true
EOF
    sudo chown "$u:$u" "$u_home/.config/autostart/fcitx5-env-sync.desktop"

    # 4. Cập nhật launcher cục bộ của Chrome để mở từ menu cũng nhận đủ biến fcitx5
    if [[ -f /usr/share/applications/google-chrome.desktop ]]; then
        sudo cp -f /usr/share/applications/google-chrome.desktop "$u_home/.local/share/applications/google-chrome.desktop"
        sudo python3 - "$u_home/.local/share/applications/google-chrome.desktop" <<'PY'
import re, sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

pattern = re.compile(r"^Exec=(?:env\s+(?:[A-Za-z0-9_]+=[^\s]+\s+)*)?(/usr/bin/google-chrome-stable)\b(.*)$", re.M)
def repl(m):
    bin_path = m.group(1)
    rest = m.group(2)
    if "--ozone-platform=x11" not in rest:
        rest = f" --ozone-platform=x11{rest}"
    return f"Exec=env GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx QT_IM_MODULES=\"wayland;fcitx\" XMODIFIERS=@im=fcitx {bin_path}{rest}"

new_content = pattern.sub(repl, content)
with open(path, "w", encoding="utf-8") as f:
    f.write(new_content)
PY
        sudo chown "$u:$u" "$u_home/.local/share/applications/google-chrome.desktop"
        sudo -u "$u" update-desktop-database "$u_home/.local/share/applications" </dev/null >/dev/null 2>&1 || true
    fi

    # 5. Đồng bộ KWin Virtual Keyboard & biến môi trường Fcitx 5 trên Kubuntu / KDE Plasma
    if command -v kwriteconfig6 >/dev/null 2>&1; then
        sudo -u "$u" kwriteconfig6 --file kwinrc --group Wayland --key InputMethod --type path "/usr/share/applications/org.fcitx.Fcitx5.desktop" </dev/null >/dev/null 2>&1 || true
        sudo -u "$u" kwriteconfig6 --file kwinrc --group Layout --key SwitchingPolicy Global </dev/null >/dev/null 2>&1 || true
    fi

    if [[ -S "/run/user/${u_uid}/bus" ]]; then
        sudo -u "$u" env \
            XDG_RUNTIME_DIR="/run/user/${u_uid}" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${u_uid}/bus" \
            GTK_IM_MODULE=fcitx \
            QT_IM_MODULE=fcitx \
            QT_IM_MODULES="wayland;fcitx" \
            XMODIFIERS=@im=fcitx \
            bash -c 'dbus-update-activation-environment --systemd GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS 2>/dev/null || true; systemctl --user import-environment GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS 2>/dev/null || true' \
            </dev/null >/dev/null 2>&1 || true
    fi

    echo "  - Đã cấu hình Chrome + Fcitx5 cố định cho user: $u"
done

echo "=== [3/3] DỌN TIẾN TRÌNH CHROME CŨ ĐỂ ÁP DỤNG ==="
sudo pkill -9 -x chrome >/dev/null 2>&1 || true
sudo pkill -9 -f "/opt/google/chrome/[c]hrome" >/dev/null 2>&1 || true
sudo pkill -9 -f "[c]hrome_crashpad" >/dev/null 2>&1 || true

echo "=== HOÀN TẤT! MỞ LẠI GOOGLE CHROME ĐỂ GÕ TIẾNG VIỆT ==="
