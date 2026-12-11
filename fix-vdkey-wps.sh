#!/bin/bash
set -e

echo "=== [1/4] XÁC ĐỊNH USER & MÔI TRƯỜNG PHIÊN HIỆN TẠI ==="
LOGIN_USER=$(logname 2>/dev/null || true)
SESSION_USER=""
if command -v loginctl >/dev/null 2>&1; then
    SESSION_USER=$(loginctl list-sessions --no-legend 2>/dev/null | awk '{print $3}' | grep -v '^root$' | head -n 1 || true)
fi
WHO_USER=$(who 2>/dev/null | awk '{print $1}' | grep -v '^root$' | head -n 1 || true)

ACTUAL_USER="${SUDO_USER:-$USER}"
if [ -z "$ACTUAL_USER" ] || [ "$ACTUAL_USER" = "root" ]; then
    ACTUAL_USER="${LOGIN_USER:-${SESSION_USER:-$WHO_USER}}"
fi
if [ -z "$ACTUAL_USER" ] || [ "$ACTUAL_USER" = "root" ]; then
    for candidate in it fhs long nhanvien; do
        if id "$candidate" >/dev/null 2>&1; then
            ACTUAL_USER="$candidate"
            break
        fi
    done
fi
ACTUAL_UID=$(id -u "$ACTUAL_USER")
echo "-> User mục tiêu: $ACTUAL_USER (UID: $ACTUAL_UID)"

echo "=== [2/4] DỌN TIẾN TRÌNH WPS 12 CŨ ĐANG DÍNH IBUS ==="
sudo pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
sudo pkill -9 -f "wpscloudsvr" 2>/dev/null || true

echo "=== [3/4] ĐỒNG BỘ D-BUS, SYSTEMD & WRAPPER WPS 12 SANG FCITX5 ==="
if command -v im-config >/dev/null 2>&1; then
    sudo im-config -n fcitx5 </dev/null >/dev/null 2>&1 || true
    for u in "$ACTUAL_USER" "${SUDO_USER:-}" it nhanvien fhs long; do
        if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
            sudo -u "$u" im-config -n fcitx5 </dev/null >/dev/null 2>&1 || true
        fi
    done
fi

sudo mkdir -p /etc/environment.d /etc/profile.d
sudo tee /etc/environment.d/90-vdkey-fcitx5.conf >/dev/null <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
QT_IM_MODULES=wayland;fcitx
XMODIFIERS=@im=fcitx
EOF

sudo tee /etc/profile.d/vdkey-fcitx5.sh >/dev/null <<'EOF'
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export QT_IM_MODULES="wayland;fcitx"
export XMODIFIERS=@im=fcitx
EOF
sudo chmod 0644 /etc/environment.d/90-vdkey-fcitx5.conf /etc/profile.d/vdkey-fcitx5.sh

for u in "$ACTUAL_USER" "${SUDO_USER:-}" it nhanvien fhs long; do
    if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
        u_uid=$(id -u "$u")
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
    fi
done

for wrapper in /usr/bin/wps /usr/bin/et /usr/bin/wpp /usr/bin/wpspdf; do
    if [[ -f "$wrapper" ]]; then
        [[ -f "${wrapper}.bak" ]] || sudo cp -f "$wrapper" "${wrapper}.bak"
        sudo python3 - "$wrapper" <<'PY'
import sys

path = sys.argv[1]
start_m = "# >>> FAHASA IME FIX >>>"
end_m = "# <<< FAHASA IME FIX <<<"
block = (
    f"{start_m}\n"
    "export GTK_IM_MODULE=fcitx\n"
    "export QT_IM_MODULE=fcitx\n"
    "export QT_IM_MODULES=\"wayland;fcitx\"\n"
    "export XMODIFIERS=@im=fcitx\n"
    f"{end_m}\n"
)

with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

if start_m in content and end_m in content:
    pre, rest = content.split(start_m, 1)
    _, post = rest.split(end_m, 1)
    if post.startswith("\n"):
        post = post[1:]
    new_content = pre + block + post
else:
    lines = content.splitlines(keepends=True)
    if lines and lines[0].startswith("#!"):
        new_content = lines[0] + block + "".join(lines[1:])
    else:
        new_content = block + content

with open(path, "w", encoding="utf-8") as f:
    f.write(new_content)
PY
        sudo chmod +x "$wrapper"
    fi
done

echo "=== [4/4] KHỞI ĐỘNG LẠI FCITX5 TÁCH KHỎI TERMINAL ==="
sudo pkill -9 -x fcitx5 2>/dev/null || true
sleep 1
rm -rf "/run/user/$ACTUAL_UID/fcitx5"* "/tmp/fcitx5"* 2>/dev/null || true

if [[ -n "$ACTUAL_USER" && "$ACTUAL_USER" != "root" ]]; then
    sudo -u "$ACTUAL_USER" env \
        XDG_RUNTIME_DIR="/run/user/$ACTUAL_UID" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$ACTUAL_UID/bus" \
        GTK_IM_MODULE=fcitx \
        QT_IM_MODULE=fcitx \
        QT_IM_MODULES="wayland;fcitx" \
        XMODIFIERS=@im=fcitx \
        setsid -f fcitx5 -d </dev/null >/dev/null 2>&1
else
    setsid -f fcitx5 -d </dev/null >/dev/null 2>&1
fi

echo "=== HOÀN TẤT FIX GÕ TIẾNG VIỆT VDKEY CHO WPS 12! ==="
