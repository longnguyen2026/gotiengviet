#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="libfcitx5platforminputcontextplugin.so"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"

echo "========================================"
echo " FAHASA - FCITX5 VIETNAMESE INPUT SETUP"
echo "========================================"

if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash install.sh"
    exit 1
fi

if [[ ! -x "$APP_DIR/bin/fahasa-camera-viewer" ]]; then
    echo "Khong tim thay FAHASA Camera Viewer."
    exit 1
fi

if [[ ! -f "$APP_DIR/lib/qt6/libQt6Core.so.6.4.2" ]]; then
    echo "Khong tim thay Qt 6.4.2 cua FAHASA."
    exit 1
fi

if [[ ! -f "$SOURCE_DIR/plugins/$PLUGIN" ]]; then
    echo "Khong tim thay plugin FCITX5."
    exit 1
fi

if [[ ! -f "$SOURCE_DIR/plugins/fcitx5.json" ]]; then
    echo "Khong tim thay fcitx5.json."
    exit 1
fi

mkdir -p "$PLUGIN_DIR"

if [[ -f "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "Plugin da duoc cai dat."
    echo "Khong ghi de file hien tai."
    exit 0
fi

if [[ -e "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "Duong dan plugin ton tai nhung khong phai file hop le."
    exit 1
fi

if [[ -e "$BACKUP_DIR" ]]; then
    echo "Thu muc backup da ton tai: $BACKUP_DIR"
    echo "Dung lai de tranh ghi de ban sao cu."
    exit 1
fi

mkdir -p "$BACKUP_DIR"

cp -a "$PLUGIN_DIR/." "$BACKUP_DIR/"

install -m 755 "$SOURCE_DIR/plugins/$PLUGIN" "$PLUGIN_DIR/$PLUGIN"
install -m 644 "$SOURCE_DIR/plugins/fcitx5.json" "$PLUGIN_DIR/fcitx5.json"

if ! ldd "$PLUGIN_DIR/$PLUGIN" | grep -q "libQt6Core.so.6.4.2"; then
    echo "CANH BAO: Khong tim thay dependency Qt 6.4.2 theo ten mong doi."
    echo "Dang khoi phuc plugin cu..."
    rm -f "$PLUGIN_DIR/$PLUGIN" "$PLUGIN_DIR/fcitx5.json"
    cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"
    rmdir "$BACKUP_DIR"
    exit 1
fi

echo
echo "CAI DAT THANH CONG!"
echo "Plugin: $PLUGIN_DIR/$PLUGIN"
echo "Backup: $BACKUP_DIR"
echo
echo "Hay mo lai FAHASA de kiem tra go tieng Viet."
