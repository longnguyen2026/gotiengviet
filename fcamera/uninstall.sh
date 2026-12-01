#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"
PLUGIN="libfcitx5platforminputcontextplugin.so"

echo "========================================"
echo " FAHASA - REMOVE FCITX5 SUPPORT"
echo "========================================"

if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash uninstall.sh"
    exit 1
fi

if [[ ! -d "$PLUGIN_DIR" ]]; then
    echo "Khong tim thay thu muc plugin."
    exit 1
fi

if [[ ! -d "$BACKUP_DIR" ]]; then
    echo "Khong tim thay backup goc."
    echo "Dung lai, khong tu y xoa plugin."
    exit 1
fi

rm -f "$PLUGIN_DIR/$PLUGIN"

if [[ -f "$BACKUP_DIR/fcitx5.json" ]]; then
    rm -f "$PLUGIN_DIR/fcitx5.json"
fi

cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"

echo
echo "DA KHOI PHUC PLUGIN GOC."
echo "Ban sao van duoc giu tai:"
echo "$BACKUP_DIR"
echo
echo "Hay mo lai FAHASA de kiem tra."
