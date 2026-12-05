
#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"
LAUNCHER="$APP_DIR/launch.sh"
LAUNCH_BACKUP="$APP_DIR/launch.sh.backup-fcitx5"

PLUGIN="libfcitx5platforminputcontextplugin.so"

echo "=========================================="
echo " FAHASA - FCITX5 VIETNAMESE INPUT REMOVE"
echo "=========================================="

# Require root
if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash uninstall.sh"
    exit 1
fi

# Check FAHASA
if [[ ! -d "$APP_DIR/plugins" ]]; then
    echo "ERROR: Khong tim thay thu muc FAHASA."
    exit 1
fi

# Check backup
if [[ ! -d "$BACKUP_DIR" ]]; then
    echo "ERROR: Khong tim thay backup plugin goc."
    echo "Khong xoa plugin de tranh mat du lieu."
    exit 1
fi

# Check backup contents
if [[ ! -d "$PLUGIN_DIR" ]]; then
    echo "ERROR: Khong tim thay thu muc plugin."
    exit 1
fi

# Restore original plugins
echo "Dang khoi phuc plugin goc..."

rm -f -- "$PLUGIN_DIR/$PLUGIN"

if [[ -f "$BACKUP_DIR/fcitx5.json" ]]; then
    rm -f -- "$PLUGIN_DIR/fcitx5.json"
fi

cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"

# Restore the original launcher if this installer backed it up.
if [[ -f "$LAUNCH_BACKUP" ]]; then
    cp -a "$LAUNCH_BACKUP" "$LAUNCHER"
    echo "Da khoi phuc launch.sh goc."
else
    echo "Khong co backup launch.sh; bo qua khoi phuc launcher."
fi

# Verify restored directory contents
if [[ -f "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "ERROR: Plugin Fcitx5 van con ton tai."
    exit 1
fi

# Keep backup for safety
echo
echo "=========================================="
echo " GO CAI DAT THANH CONG!"
echo "=========================================="
echo "Plugin Fcitx5 da duoc go."
echo "Plugin goc da duoc khoi phuc."
echo
echo "Backup plugin van duoc giu tai:"
echo "$BACKUP_DIR"
if [[ -f "$LAUNCH_BACKUP" ]]; then echo "Backup launcher van duoc giu tai: $LAUNCH_BACKUP"; fi
echo
echo "Hay dong va mo lai FAHASA."
