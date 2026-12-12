#!/usr/bin/env bash
set -e

echo "=== Đang sửa lỗi gõ tiếng Việt (Fcitx5 / VDKey) cho WPS Office 12 ==="

# 1. Cài đặt gói cầu nối Qt5 và GTK3 cho Fcitx5
echo "[1/4] Kiểm tra và cài đặt fcitx5-frontend-qt5..."
sudo apt update -qq
sudo apt install -y fcitx5-frontend-qt5 fcitx5-frontend-gtk3

# 2. Tìm và symlink plugin Qt5 của hệ thống vào thư mục Qt của WPS (nếu WPS dùng Qt riêng)
echo "[2/4] Liên kết plugin Qt5 của Fcitx5 vào WPS Office..."
SYS_QT5_PLUGIN=$(find /usr/lib -name "libfcitx5platforminputcontextplugin.so" 2>/dev/null | head -n 1)
WPS_QT_DIR="/opt/kingsoft/wps-office/office6/qt/plugins/platforminputcontexts"

if [ -n "$SYS_QT5_PLUGIN" ] && [ -d "/opt/kingsoft/wps-office/office6" ]; then
    sudo mkdir -p "$WPS_QT_DIR"
    sudo ln -sf "$SYS_QT5_PLUGIN" "$WPS_QT_DIR/libfcitx5platforminputcontextplugin.so"
    echo " -> Đã liên kết plugin: $SYS_QT5_PLUGIN"
else
    echo " -> Bỏ qua bước symlink (hệ thống tự nhận hoặc chưa cài WPS tại /opt)."
fi

# 3. Chèn biến môi trường Fcitx5 vào các launcher của WPS (/usr/bin và /usr/local/bin)
echo "[3/4] Cập nhật biến môi trường cho trình khởi chạy WPS..."
for dir in /usr/bin /usr/local/bin; do
    for app in wps et wpp; do
        TARGET="$dir/$app"
        if [ -f "$TARGET" ] && ! grep -q "QT_IM_MODULE=fcitx" "$TARGET"; then
            # Giữ nguyên dòng shebang đầu tiên, chèn biến IM ngay dòng 2
            sudo sed -i '2i export GTK_IM_MODULE=fcitx\nexport QT_IM_MODULE=fcitx\nexport XMODIFIERS=@im=fcitx' "$TARGET"
            echo " -> Đã cập nhật: $TARGET"
        fi
    done
done

# 4. Đảm bảo im-config đang trỏ về fcitx5 và khởi động lại tiến trình WPS
echo "[4/4] Cấu hình im-config và làm mới tiến trình..."
if command -v im-config >/dev/null 2>&1; then
    im-config -n fcitx5 || true
fi

killall wps et wpp 2>/dev/null || true
fcitx5 -r -d >/dev/null 2>&1 || true

echo "=== Hoàn tất! Hãy mở lại WPS Office và gõ thử tiếng Việt với VDKey. ==="
