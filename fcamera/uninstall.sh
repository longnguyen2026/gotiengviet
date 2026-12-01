#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"
LAUNCHER="$APP_DIR/launch.sh"
LAUNCHER_BACKUP="$APP_DIR/launch.sh.backup-fcitx5"
PLUGIN="libfcitx5platforminputcontextplugin.so"

 echo "=========================================="
echo " FAHASA - FCITX5 VIETNAMESE INPUT REMOVE"
echo "=========================================="

if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash uninstall.sh"
    exit 1
fi

if [[ ! -d "$APP_DIR/plugins" || ! -d "$PLUGIN_DIR" ]]; then
    echo "ERROR: Khong tim thay thu muc plugin FAHASA."
    exit 1
fi

if [[ ! -d "$BACKUP_DIR" ]]; then
    echo "ERROR: Khong tim thay backup plugin goc."
    echo "Khong xoa plugin de tranh mat du lieu."
    exit 1
fi

echo "Dang khoi phuc plugin goc..."
rm -f -- "$PLUGIN_DIR/$PLUGIN"
if [[ -f "$BACKUP_DIR/fcitx5.json" ]]; then
    rm -f -- "$PLUGIN_DIR/fcitx5.json"
fi
cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"

if [[ -f "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "ERROR: Plugin Fcitx5 van con ton tai."
    exit 1
fi

# Restore launch.sh only when this installer created its backup.
if [[ -f "$LAUNCHER_BACKUP" ]]; then
    echo "Dang khoi phuc launch.sh goc..."
    cp -a -- "$LAUNCHER_BACKUP" "$LAUNCHER"
    rm -f -- "$LAUNCHER_BACKUP"
fi

echo
echo "=========================================="
echo " GO CAI DAT THANH CONG!"
echo "=========================================="
echo "Plugin goc da duoc khoi phuc."
echo "Cau hinh Fcitx5 trong launch.sh da duoc hoan tac neu co backup."
echo "Backup plugin van duoc giu tai: $BACKUP_DIR"
echo "Hay dong va mo lai FAHASA."
