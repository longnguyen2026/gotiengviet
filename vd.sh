#!/bin/bash
set -e

echo "=== [0/8] KIỂM TRA QUYỀN HẠN & MÔI TRƯỜNG TRIỂN KHAI ==="
IS_MINT=false
if [ -f /etc/os-release ]; then
    . /etc/os-release
    if [[ "${ID,,}" == *"mint"* ]] || [[ "${NAME,,}" == *"linux mint"* ]]; then
        IS_MINT=true
    fi
fi
# Bản này mới bổ sung cập nhật cấu hình gõ tiếng việt trên WPS ver 12 (cập nhật ngày 12.12.2026)
# Truy vết tài khoản đăng nhập gốc của máy (chống lách qua lệnh 'su it' hoặc 'sudo')
LOGIN_USER=$(logname 2>/dev/null || true)
SESSION_USER=""
if command -v loginctl >/dev/null 2>&1; then
    SESSION_USER=$(loginctl list-sessions --no-legend 2>/dev/null | awk '{print $3}' | grep -v '^root$' | head -n 1 || true)
fi
WHO_USER=$(who 2>/dev/null | awk '{print $1}' | grep -v '^root$' | head -n 1 || true)
CURRENT_USER=$(whoami 2>/dev/null || id -un)

if [ "$IS_MINT" = true ]; then
    if [ "$LOGIN_USER" = "nhanvien" ] || \
       [ "$SESSION_USER" = "nhanvien" ] || \
       [ "$WHO_USER" = "nhanvien" ] || \
       [ "${SUDO_USER:-}" = "nhanvien" ] || \
       [ "${USER:-}" = "nhanvien" ] || \
       [ "$CURRENT_USER" = "nhanvien" ]; then
        echo "========================================================================="
        echo "⛔ TỪ CHỐI CÀI ĐẶT: Máy trạm Linux Mint đang thuộc phiên user 'nhanvien'."
        echo "   Hệ thống chặn cài đặt VDKey kể cả khi chuyển quyền qua 'su it' / 'sudo'."
        echo "========================================================================="
        exit 1
    fi
fi

echo "=== [1/8] XÁC ĐỊNH NGƯỜI DÙNG VÀ MÔI TRƯỜNG HỆ THỐNG ==="
ACTUAL_USER="${SUDO_USER:-$USER}"
if [ -z "$ACTUAL_USER" ] || [ "$ACTUAL_USER" = "root" ]; then
    ACTUAL_USER="${LOGIN_USER:-$WHO_USER}"
fi
USER_HOME=$(eval echo "~$ACTUAL_USER")
ACTUAL_UID=$(id -u "$ACTUAL_USER")

echo "-> Cài đặt cho User: $ACTUAL_USER (UID: $ACTUAL_UID)"
echo "-> Thư mục Home: $USER_HOME"

echo "=== [2/8] CÀI ĐẶT CÁC GÓI PHỤ THUỘC (DEPENDENCIES) ==="
sudo apt-get update
sudo apt-get install -y \
    fcitx5 \
    fcitx5-chinese-addons \
    fcitx5-frontend-qt5 \
    fcitx5-frontend-qt6 \
    fcitx5-module-xorg \
    fcitx5-frontend-gtk3 \
    fcitx5-frontend-gtk4 \
    libfcitx5qt6dbusaddons1 \
    libfcitx5utils2 \
    libfcitx5config6 \
    libfcitx5core7 \
    librsvg2-bin \
    imagemagick \
    wget \
    curl 2>/dev/null || true

echo "=== [3/8] TẢI VÀ CÀI ĐẶT GÓI .DEB VDKEY ==="
TEMP_DEB="/tmp/vdkey-latest.deb"
rm -f "$TEMP_DEB"

RELEASE_DEB_URL="https://github.com/longnguyen2026/gotiengviet/releases/download/vdkey/vdkey-2.0.0-Linux.deb"

echo "-> Đang tải gói .deb từ Release GitHub..."
curl -fL "$RELEASE_DEB_URL" -o "$TEMP_DEB" || true

if [ ! -s "$TEMP_DEB" ]; then
    echo "-> Quét file .deb cục bộ trên hệ thống..."
    LOCAL_DEB=$(find "$USER_HOME" "$PWD" -maxdepth 3 -name "vdkey*.deb" 2>/dev/null | head -n 1)
    if [ -n "$LOCAL_DEB" ] && [ -s "$LOCAL_DEB" ]; then
        cp -f "$LOCAL_DEB" "$TEMP_DEB"
    fi
fi

if [ -s "$TEMP_DEB" ]; then
    echo "-> Tiến hành cài đặt gói .deb..."
    sudo dpkg -i --force-overwrite "$TEMP_DEB" || sudo apt-get install -f -y
else
    echo "LỖI: Không tìm thấy gói .deb hợp lệ!"
    exit 1
fi

# Tự động vá lỗi Segmentation Fault (PyQt6 / SIP) trên Python 3.14
MAIN_PY="/usr/share/fcitx5-ngosen/settings-gui/main.py"
if [ -f "$MAIN_PY" ]; then
    sudo python3 -c '
p = "/usr/share/fcitx5-ngosen/settings-gui/main.py"
with open(p, "r", encoding="utf-8") as f: c = f.read()
if "import os" not in c: c = "import os\n" + c
c = c.replace("sys.exit(app.exec())", "code = app.exec()\nos._exit(code if code is not None else 0)")
c = c.replace("sys.exit(code)", "os._exit(code if code is not None else 0)")
c = c.replace("sys.exit(0)", "os._exit(0)")
with open(p, "w", encoding="utf-8") as f: f.write(c)
'
fi

echo "=== [4/8] CẤU HÌNH INPUTMETHOD CHUẨN XÁC ==="
sudo mkdir -p /usr/share/fcitx5/inputmethod /usr/share/fcitx5/addon

sudo tee /usr/share/fcitx5/inputmethod/vdkey.conf > /dev/null << 'EOF'
[InputMethod]
Name=vdkey
Icon=fcitx-vdkey
LangCode=vi
Addon=vdkey
Configurable=True
EOF

sudo tee /usr/share/fcitx5/addon/vdkey.conf > /dev/null << 'EOF'
[Addon]
Name=vdkey
Comment=VDKey Vietnamese Input Method
Category=InputMethod
ConfigGUI=fcitx5-ngosen-settings
Version=2.0.0
Enabled=True
Library=vdkey
# Bổ sung fix lỗi Google Chrome + VDKey trên Wayland

apply_vdkey_chrome_fix() {
    echo "-> Đang cấu hình Google Chrome + VDKey/Fcitx5 trên Wayland native..."

    local u="$ACTUAL_USER"
    local u_home
    local chrome_bin="/usr/bin/google-chrome-stable"
    local wrapper
    local app_dir
    local desktop
    local source_desktop=""

    # 1. Kiểm tra người dùng
    if [[ -z "$u" || "$u" == "root" ]] || ! id "$u" >/dev/null 2>&1; then
        echo "-> Không xác định được tài khoản desktop hợp lệ."
        return 0
    fi

    u_home=$(getent passwd "$u" | cut -d: -f6)

    if [[ -z "$u_home" || ! -d "$u_home" ]]; then
        echo "-> Không tìm thấy HOME của $u."
        return 0
    fi

    # 2. Kiểm tra Google Chrome
    if [[ ! -x "$chrome_bin" ]]; then
        echo "-> Không phát hiện Google Chrome. Bỏ qua."
        return 0
    fi

    for f in \
        /usr/share/applications/google-chrome.desktop \
        /usr/share/applications/google-chrome-stable.desktop; do
        if [[ -f "$f" ]]; then
            source_desktop="$f"
            break
        fi
    done

    if [[ -z "$source_desktop" ]]; then
        echo "-> Không tìm thấy launcher Chrome gốc."
        return 0
    fi

    # 3. Tạo launcher riêng cho VDKey
    wrapper="$u_home/.local/bin/google-chrome-vdkey"
    app_dir="$u_home/.local/share/applications"
    desktop="$app_dir/google-chrome-vdkey.desktop"

    sudo install -d -o "$u" -g "$u" \
        "$u_home/.local/bin" "$app_dir"

    sudo tee "$wrapper" >/dev/null <<'EOF'
#!/usr/bin/env bash

export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx

exec /usr/bin/google-chrome-stable \
    --ozone-platform=wayland "$@"
EOF

    sudo chmod 755 "$wrapper"
    sudo chown "$u:$u" "$wrapper"

    # 4. Tạo launcher riêng, không sửa launcher hệ thống
    sudo cp "$source_desktop" "$desktop"

    sudo python3 - "$desktop" "$wrapper" <<'PY'
import re
import sys

path, wrapper = sys.argv[1:3]

with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()

result = []
count = 0

for line in lines:
    if line.startswith("Exec="):
        value = line[len("Exec="):].strip()

        # Bỏ tham số Ozone cũ nếu có
        value = re.sub(
            r'--ozone-platform=(?:x11|wayland)\s*',
            '',
            value
        )

        # Thay chương trình thực thi, giữ nguyên %U, %u...
        match = re.match(r'(?:"[^"]+"|\S+)', value)

        if match:
            value = '"' + wrapper + '"' + value[match.end():]
        else:
            value = '"' + wrapper + '"'

        line = "Exec=" + value + "\n"
        count += 1

    result.append(line)

if count == 0:
    raise SystemExit("Không tìm thấy dòng Exec= trong launcher Chrome.")

# Đổi tên launcher
for i, line in enumerate(result):
    if line.startswith("Name="):
        result[i] = "Name=Google Chrome (VDKey)\n"
        break

with open(path, "w", encoding="utf-8") as f:
    f.writelines(result)
PY

    sudo chmod 644 "$desktop"
    sudo chown "$u:$u" "$desktop"

    # 5. Cập nhật cơ sở dữ liệu launcher
    if command -v update-desktop-database >/dev/null 2>&1; then
        sudo -u "$u" update-desktop-database \
            "$app_dir" >/dev/null 2>&1 || true
    fi

    echo "-> Đã tạo launcher Google Chrome (VDKey)."
    echo "-> Backend: Wayland native."
    echo "-> GTK_IM_MODULE=fcitx"
    echo "-> QT_IM_MODULE=fcitx"
    echo "-> XMODIFIERS=@im=fcitx"
    echo "-> Không thay đổi cấu hình KWin."
    echo "-> Không đóng Chrome đang chạy."

    echo "-> Hãy đóng Chrome bình thường và mở lại từ launcher mới."
}

apply_vdkey_chrome_fix

Type=SharedLibrary
OnDemand=False
Configurable=True
[Addon/OptionalDependencies]
0=dbus
1=notifications
EOF

# Xóa addon migration cũ nếu còn
sudo rm -f /usr/share/fcitx5/addon/ngosenmigrate.conf

# Đảm bảo symlink thư viện cho multiarch x86_64
if [ -f "/usr/lib/fcitx5/vdkey.so" ] && [ ! -f "/usr/lib/x86_64-linux-gnu/fcitx5/vdkey.so" ]; then
    sudo mkdir -p /usr/lib/x86_64-linux-gnu/fcitx5
    sudo ln -sf /usr/lib/fcitx5/vdkey.so /usr/lib/x86_64-linux-gnu/fcitx5/vdkey.so
fi

echo "=== [5/8] ĐỒNG BỘ ICON VD MÀU XANH DƯƠNG VÀO TOÀN BỘ HỆ THỐNG ==="
sudo mkdir -p /usr/share/icons/hicolor/scalable/apps
sudo mkdir -p /usr/share/icons/hicolor/scalable/status
sudo mkdir -p /usr/share/icons/hicolor/16x16/status
sudo mkdir -p /usr/share/icons/hicolor/22x22/status
sudo mkdir -p /usr/share/icons/hicolor/24x24/status
sudo mkdir -p /usr/share/icons/hicolor/32x32/status
sudo mkdir -p /usr/share/icons/hicolor/48x48/status
sudo mkdir -p /usr/share/icons/breeze/status/{22,24}
sudo mkdir -p /usr/share/icons/breeze-dark/status/{22,24}
sudo mkdir -p /usr/share/icons/breeze/apps/22
sudo mkdir -p /usr/share/icons/breeze-dark/apps/22

SRC_SVG="/usr/share/icons/hicolor/scalable/apps/fcitx-vdkey.svg"

# Tạo trực tiếp file SVG icon VD màu xanh dương chuẩn (không bị KDE ép đơn sắc)
sudo tee "$SRC_SVG" > /dev/null << 'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="vdBlue" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#1E88E5"/>
      <stop offset="100%" stop-color="#0D47A1"/>
    </linearGradient>
  </defs>
  <rect x="4" y="4" width="56" height="56" rx="14" fill="url(#vdBlue)"/>
  <text x="32" y="42" font-family="sans-serif" font-weight="bold" font-size="26" fill="#FFFFFF" text-anchor="middle" letter-spacing="1">VD</text>
</svg>
EOF

NAMES=(
    "vdkey"
    "org.fcitx.Fcitx5.vdkey"
    "fcitx-vdkey"
    "fcitx-vdkey-off"
    "fcitx-vdkey-default"
    "fcitx-vdkey-default-black"
    "fcitx-vdkey-default-white"
    "fcitx-vdkey-off-default"
    "fcitx-vdkey-off-default-black"
    "fcitx-vdkey-off-default-white"
    "fcitx-vdkey-vi"
    "fcitx-vdkey-active"
    "fcitx-vdkey-telex"
    "fcitx-vdkey-vni"
    "org.fcitx.Fcitx5.fcitx-vdkey"
    "org.fcitx.Fcitx5.fcitx-vdkey-off"
    "input-method-vdkey"
    "io.github.vdkey.NgoSen.Settings"
    "io.github.ngosen.NgoSen.Settings"
)

for NAME in "${NAMES[@]}"; do
    [ "$NAME" != "fcitx-vdkey" ] && sudo cp -f "$SRC_SVG" "/usr/share/icons/hicolor/scalable/apps/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze/apps/22/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze-dark/apps/22/${NAME}.svg" 2>/dev/null || true

    sudo cp -f "$SRC_SVG" "/usr/share/icons/hicolor/scalable/status/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze/status/22/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze/status/24/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze-dark/status/22/${NAME}.svg" 2>/dev/null || true
    sudo cp -f "$SRC_SVG" "/usr/share/icons/breeze-dark/status/24/${NAME}.svg" 2>/dev/null || true

    if command -v rsvg-convert >/dev/null 2>&1; then
        for SZ in 16 22 24 32 48; do
            sudo rsvg-convert -w "$SZ" -h "$SZ" "$SRC_SVG" -o "/usr/share/icons/hicolor/${SZ}x${SZ}/status/${NAME}.png" 2>/dev/null || true
        done
    fi
done

# Ghi đè toàn bộ các file icon SVG/PNG còn sót trong /usr/share (bao gồm /usr/share/fcitx5-ngosen)
sudo find /usr/share -type f \( -iname "*vdkey*.svg" -o -iname "*ngosen*.svg" \) ! -samefile "$SRC_SVG" -exec cp -f "$SRC_SVG" {} \; 2>/dev/null || true
if command -v rsvg-convert >/dev/null 2>&1; then
    sudo find /usr/share -type f \( -iname "*vdkey*.png" -o -iname "*ngosen*.png" \) -exec sh -c '
        SIZE=$(identify -format "%w" "$1" 2>/dev/null || echo 24)
        rsvg-convert -w "$SIZE" -h "$SIZE" "'"$SRC_SVG"'" -o "$1"
    ' _ {} \; 2>/dev/null || true
fi

sudo gtk-update-icon-cache -f -q /usr/share/icons/hicolor 2>/dev/null || true
sudo gtk-update-icon-cache -f -q /usr/share/icons/breeze 2>/dev/null || true
sudo gtk-update-icon-cache -f -q /usr/share/icons/breeze-dark 2>/dev/null || true

rm -rf "$USER_HOME/.cache/icon-cache.kcache" "$USER_HOME/.cache/plasma*" 2>/dev/null || true

if command -v kbuildsycoca6 >/dev/null 2>&1; then
    sudo -u "$ACTUAL_USER" kbuildsycoca6 --noincremental 2>/dev/null || true
elif command -v kbuildsycoca5 >/dev/null 2>&1; then
    sudo -u "$ACTUAL_USER" kbuildsycoca5 --noincremental 2>/dev/null || true
fi

echo "=== [6/8] THIẾT LẬP PROFILE FCITX5 & KHÓA TRẠNG THÁI TOÀN HỆ THỐNG ==="
USER_FCITX_DIR="$USER_HOME/.config/fcitx5"
mkdir -p "$USER_FCITX_DIR/addon" "$USER_FCITX_DIR/conf"

# 1. Khóa trạng thái Active mặc định & dùng chung toàn cục
cat << 'EOF' > "$USER_FCITX_DIR/config"
[Hotkey]
EnumerateWithTriggerKeys=True
AltTriggerKeys=
EnumerateForwardKeys=
EnumerateBackwardKeys=
EnumerateSkipFirst=False

[Behavior]
ActiveByDefault=True
resetStateWhenFocusIn=No
ShareInputState=All
PreeditEnabledByDefault=True
ShowInputMethodInformation=False
showInputMethodInformationWhenFocusIn=False
CompactInputMethodInformation=True
ShowFirstInputMethodInformation=False
DefaultPageSize=5
OverrideXkbOption=False
CustomXkbOption=
EnabledAddons=
DisabledAddons=
PreloadInputMethod=True
AllowInputMethodForPassword=False
ShowPreeditForPassword=False
AutoSavePeriod=30
EOF

# 2. Giữ song song cả VDKey và bàn phím US, ưu tiên VDKey mặc định
cat << 'EOF' > "$USER_FCITX_DIR/profile"
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=vdkey

[Groups/0/Items/0]
Name=vdkey
Layout=us

[Groups/0/Items/1]
Name=keyboard-us
Layout=us

[GroupOrder]
0=Default
EOF

cat << 'EOF' > "$USER_FCITX_DIR/addon/notificationitem.conf"
[Addon]
Name=notificationitem
Enabled=True
EOF

# 3. Ép hiển thị icon màu mặc định
cat << 'EOF' > "$USER_FCITX_DIR/conf/vdkey.conf"
UseLotusIcons=False
AutoNonVnRestore=False
IconTheme=Default
EOF

cat << 'EOF' > "$USER_FCITX_DIR/conf/classicui.conf"
Vertical Candidate List=False
WheelForPaging=True
Font="Sans 10"
MenuFont="Sans 10"
TrayFont="Sans Bold 10"
TrayOutlineColor=#000000
TrayTextColor=#ffffff
PreferTextIcon=False
ShowLayoutNameInIcon=True
UseInputMethodLanguageToDisplayText=True
Theme=default
DarkTheme=default
UseDarkTheme=False
UseAccentColor=True
PerScreenDPI=True
ForceWaylandDPI=0
EnableFractionalScale=True
EOF

chown -R "$ACTUAL_USER:$ACTUAL_USER" "$USER_FCITX_DIR"

# 4. Đồng bộ chính sách chuyển layout toàn cục & Wayland InputMethod cho KWin (KDE Plasma 6 / 5)
if [ -n "$ACTUAL_USER" ] && [ "$ACTUAL_USER" != "root" ]; then
    sudo -u "$ACTUAL_USER" kwriteconfig6 --file kwinrc --group Layout --key SwitchingPolicy Global 2>/dev/null || \
    sudo -u "$ACTUAL_USER" kwriteconfig5 --file kwinrc --group Layout --key SwitchingPolicy Global 2>/dev/null || true
    sudo -u "$ACTUAL_USER" kwriteconfig6 --file kwinrc --group Wayland --key InputMethod --type path "/usr/share/applications/org.fcitx.Fcitx5.desktop" 2>/dev/null || true
fi

# 5. Xóa biến môi trường toàn cục user cũ (tránh cảnh báo Wayland khi khởi động KDE Plasma)
rm -f "$USER_HOME/.config/environment.d/fcitx5.conf"

echo "=== [7/8] KHỞI ĐỘNG LẠI TIẾN TRÌNH FCITX5 VÀ CẤU HÌNH CHO WPS OFFICE ==="
pkill -9 -f fcitx5 2>/dev/null || true
sleep 1
rm -rf "/run/user/$ACTUAL_UID/fcitx5"* "/tmp/fcitx5"* 2>/dev/null || true

if [ -n "$ACTUAL_USER" ] && [ "$ACTUAL_USER" != "root" ]; then
    sudo -u "$ACTUAL_USER" env XDG_RUNTIME_DIR="/run/user/$ACTUAL_UID" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$ACTUAL_UID/bus" fcitx5 -d >/dev/null 2>&1 &
    
    if pgrep -x "plasmashell" >/dev/null 2>&1; then
        sudo -u "$ACTUAL_USER" env XDG_RUNTIME_DIR="/run/user/$ACTUAL_UID" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$ACTUAL_UID/bus" kquitapp6 plasmashell 2>/dev/null || true
        sleep 1
        sudo -u "$ACTUAL_USER" env XDG_RUNTIME_DIR="/run/user/$ACTUAL_UID" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$ACTUAL_UID/bus" kstart plasmashell >/dev/null 2>&1 &
    fi
else
    fcitx5 -d >/dev/null 2>&1 &
fi

apply_vdkey_wps_fix() {
    echo "-> Đang áp dụng cấu hình gõ tiếng Việt (VDKey/Fcitx5) cho hệ thống & WPS Office..."

    # 1. Khóa mặc định bộ gõ hệ thống sang fcitx5
    if command -v im-config >/dev/null 2>&1; then
        sudo im-config -n fcitx5 2>/dev/null || true
        for u in "$ACTUAL_USER" "${SUDO_USER:-}" it nhanvien fhs long; do
            if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
                sudo -u "$u" im-config -n fcitx5 2>/dev/null || true
            fi
        done
    fi

    # 2. Ghi biến môi trường Fcitx5 chuẩn cho toàn phiên desktop & ứng dụng cài sau
    sudo mkdir -p /etc/environment.d /etc/profile.d
    sudo tee /etc/environment.d/90-vdkey-fcitx5.conf > /dev/null <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
EOF

    sudo tee /etc/profile.d/vdkey-fcitx5.sh > /dev/null <<'EOF'
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
EOF
    sudo chmod 0644 /etc/environment.d/90-vdkey-fcitx5.conf /etc/profile.d/vdkey-fcitx5.sh

    # 3. Đẩy ngay biến môi trường vào D-Bus / systemd user session đang chạy (tránh WPS dính ibus)
    for u in "$ACTUAL_USER" "${SUDO_USER:-}" it nhanvien fhs long; do
        if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
            u_uid=$(id -u "$u")
            if [[ -S "/run/user/${u_uid}/bus" ]]; then
                sudo -u "$u" env XDG_RUNTIME_DIR="/run/user/${u_uid}" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${u_uid}/bus" \
                    dbus-update-activation-environment --systemd GTK_IM_MODULE QT_IM_MODULE XMODIFIERS 2>/dev/null || true
                sudo -u "$u" env XDG_RUNTIME_DIR="/run/user/${u_uid}" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${u_uid}/bus" \
                    systemctl --user import-environment GTK_IM_MODULE QT_IM_MODULE XMODIFIERS 2>/dev/null || true
            fi
        fi
    done

    # 4. Tạo script dùng chung để symlink plugin Qt5 & chèn biến IME vào wrapper của WPS
    sudo tee /usr/local/sbin/vdkey-patch-wps > /dev/null <<'EOF'
#!/usr/bin/env bash
SYS_QT5_PLUGIN=$(find /usr/lib -name "libfcitx5platforminputcontextplugin.so" 2>/dev/null | head -n 1)
WPS_QT_DIR="/opt/kingsoft/wps-office/office6/qt/plugins/platforminputcontexts"
if [ -n "$SYS_QT5_PLUGIN" ] && [ -d "/opt/kingsoft/wps-office/office6" ]; then
    mkdir -p "$WPS_QT_DIR"
    ln -sf "$SYS_QT5_PLUGIN" "$WPS_QT_DIR/libfcitx5platforminputcontextplugin.so"
fi

for dir in /usr/bin /usr/local/bin; do
    for app in wps et wpp; do
        wrapper="$dir/$app"
        if [[ -f "$wrapper" ]]; then
            [[ -f "${wrapper}.bak" ]] || cp -f "$wrapper" "${wrapper}.bak"
            python3 - "$wrapper" <<'PY'
import sys

path = sys.argv[1]
start_m = "# >>> FAHASA IME FIX >>>"
end_m = "# <<< FAHASA IME FIX <<<"
block = (
    f"{start_m}\n"
    "export GTK_IM_MODULE=fcitx\n"
    "export QT_IM_MODULE=fcitx\n"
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
            chmod +x "$wrapper"
        fi
    done
done
EOF
    sudo chmod +x /usr/local/sbin/vdkey-patch-wps

    # 5. Cài APT Hook để sau này hễ cài hoặc cập nhật WPS Office là tự động chạy lại /usr/local/sbin/vdkey-patch-wps
    sudo tee /etc/apt/apt.conf.d/99-wps-vdkey-fix > /dev/null <<'EOF'
DPkg::Post-Invoke { "if [ -x /usr/local/sbin/vdkey-patch-wps ] && [ -d /opt/kingsoft/wps-office/office6 ]; then /usr/local/sbin/vdkey-patch-wps >/dev/null 2>&1 || true; fi"; };
EOF

    # 6. Nếu máy đã cài sẵn WPS Office thì dọn tiến trình cũ & vá ngay lập tức
    if [ -d "/opt/kingsoft/wps-office/office6" ]; then
        pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
        pkill -9 -f "wpscloudsvr" 2>/dev/null || true
        sudo /usr/local/sbin/vdkey-patch-wps
        echo "-> Đã vá trực tiếp WPS Office hiện có trên máy."
    else
        echo "-> Máy chưa cài WPS: Đã thiết lập sẵn môi trường & APT Hook tự động vá khi cài WPS sau này."
    fi
}

apply_vdkey_wps_fix


# ==========================================================
# Bổ sung fix lỗi Google Chrome + VDKey trên Wayland
# ==========================================================
apply_vdkey_chrome_fix() {
    echo "-> Đang cấu hình Google Chrome + VDKey/Fcitx5 trên Wayland native..."

    local u="$ACTUAL_USER"
    local u_home
    local chrome_bin="/usr/bin/google-chrome-stable"
    local wrapper
    local app_dir
    local desktop
    local source_desktop=""

    # 1. Kiểm tra người dùng
    if [[ -z "$u" || "$u" == "root" ]] || ! id "$u" >/dev/null 2>&1; then
        echo "-> Không xác định được tài khoản desktop hợp lệ."
        return 0
    fi

    u_home=$(getent passwd "$u" | cut -d: -f6)

    if [[ -z "$u_home" || ! -d "$u_home" ]]; then
        echo "-> Không tìm thấy HOME của $u."
        return 0
    fi

    # 2. Kiểm tra Google Chrome
    if [[ ! -x "$chrome_bin" ]]; then
        echo "-> Không phát hiện Google Chrome. Bỏ qua."
        return 0
    fi

    for f in \
        /usr/share/applications/google-chrome.desktop \
        /usr/share/applications/google-chrome-stable.desktop; do
        if [[ -f "$f" ]]; then
            source_desktop="$f"
            break
        fi
    done

    if [[ -z "$source_desktop" ]]; then
        echo "-> Không tìm thấy launcher Chrome gốc."
        return 0
    fi

    # 3. Tạo launcher riêng cho VDKey
    wrapper="$u_home/.local/bin/google-chrome-vdkey"
    app_dir="$u_home/.local/share/applications"
    desktop="$app_dir/google-chrome-vdkey.desktop"

    sudo install -d -o "$u" -g "$u" \
        "$u_home/.local/bin" "$app_dir"

    sudo tee "$wrapper" >/dev/null <<'EOF'
#!/usr/bin/env bash

export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx

exec /usr/bin/google-chrome-stable \
    --ozone-platform=wayland "$@"
EOF

    sudo chmod 755 "$wrapper"
    sudo chown "$u:$u" "$wrapper"

    # 4. Tạo launcher riêng, không sửa launcher hệ thống
    sudo cp "$source_desktop" "$desktop"

    sudo python3 - "$desktop" "$wrapper" <<'PY'
import re
import sys

path, wrapper = sys.argv[1:3]

with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()

result = []
count = 0

for line in lines:
    if line.startswith("Exec="):
        value = line[len("Exec="):].strip()

        # Bỏ tham số Ozone cũ nếu có
        value = re.sub(
            r'--ozone-platform=(?:x11|wayland)\s*',
            '',
            value
        )

        # Thay chương trình thực thi, giữ nguyên %U, %u...
        match = re.match(r'(?:"[^"]+"|\S+)', value)

        if match:
            value = '"' + wrapper + '"' + value[match.end():]
        else:
            value = '"' + wrapper + '"'

        line = "Exec=" + value + "\n"
        count += 1

    result.append(line)

if count == 0:
    raise SystemExit("Không tìm thấy dòng Exec= trong launcher Chrome.")

# Đổi tên launcher
for i, line in enumerate(result):
    if line.startswith("Name="):
        result[i] = "Name=Google Chrome (VDKey)\n"
        break

with open(path, "w", encoding="utf-8") as f:
    f.writelines(result)
PY

    sudo chmod 644 "$desktop"
    sudo chown "$u:$u" "$desktop"

    # 5. Cập nhật cơ sở dữ liệu launcher
    if command -v update-desktop-database >/dev/null 2>&1; then
        sudo -u "$u" update-desktop-database \
            "$app_dir" >/dev/null 2>&1 || true
    fi

    echo "-> Đã tạo launcher Google Chrome (VDKey)."
    echo "-> Backend: Wayland native."
    echo "-> GTK_IM_MODULE=fcitx"
    echo "-> QT_IM_MODULE=fcitx"
    echo "-> XMODIFIERS=@im=fcitx"
    echo "-> Không thay đổi cấu hình KWin."
    echo "-> Không đóng Chrome đang chạy."

    echo "-> Hãy đóng Chrome bình thường và mở lại từ launcher mới."
}

apply_vdkey_chrome_fix


# ==========================================================
# [8/8] KIỂM TRA VÀ CÀI HỖ TRỢ TIẾNG VIỆT CHO FAHASA CAMERA
# ==========================================================

FAHASA_APP="/opt/fahasa-camera-viewer/bin/fahasa-camera-viewer"

if [[ -x "$FAHASA_APP" ]] || [[ -x "/usr/bin/fahasa-camera-viewer" ]]; then
    echo ""
    echo "=========================================================="
    echo " PHÁT HIỆN FAHASA CAMERA VIEWER"
    echo "=========================================================="
    echo "-> Tiến hành cài hỗ trợ Fcitx5 và VDKey cho FAHASA..."

    FCAMERA_TMP=$(mktemp)

    if curl -fLsS \
        "https://raw.githubusercontent.com/longnguyen2026/gotiengviet/main/fcamera.sh" \
        -o "$FCAMERA_TMP" && [[ -s "$FCAMERA_TMP" ]]; then

        if bash "$FCAMERA_TMP"; then
            echo "-> Đã hoàn tất hỗ trợ tiếng Việt cho FAHASA."
        else
            echo "-> CẢNH BÁO: Không cài được hỗ trợ Fcitx5 cho FAHASA."
        fi
    else
        echo "-> LỖI: Không tải được fcamera.sh từ GitHub."
    fi

    rm -f "$FCAMERA_TMP"
    
else
    echo ""
    echo "-> Không phát hiện FAHASA Camera Viewer."
    echo "-> Bỏ qua cài đặt hỗ trợ Fcitx5 cho FAHASA."
fi

echo "=== HOÀN TẤT CÀI ĐẶT! BIỂU TƯỢNG VD XANH ĐÃ SẴN SÀNG TRÊN KHAY HỆ THỐNG, WPS & FAHASA CAMERA ==="
