
#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
QT_DIR="$APP_DIR/lib/qt6"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

PLUGIN="libfcitx5platforminputcontextplugin.so"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"

echo "=========================================="
echo " FAHASA - FCITX5 VIETNAMESE INPUT SUPPORT"
echo "=========================================="

# Require root
if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash install.sh"
    exit 1
fi

# Check FAHASA
if [[ ! -x "$APP_DIR/bin/fahasa-camera-viewer" ]]; then
    echo "ERROR: Khong tim thay FAHASA Camera Viewer."
    exit 1
fi

# Check bundled Qt 6.4.2
if [[ ! -f "$QT_DIR/libQt6Core.so.6.4.2" ]]; then
    echo "ERROR: FAHASA khong su dung Qt 6.4.2."
    exit 1
fi

# Check source files
if [[ ! -f "$SOURCE_DIR/plugins/$PLUGIN" ||
      ! -f "$SOURCE_DIR/plugins/fcitx5.json" ]]; then
    echo "ERROR: Khong tim thay plugin hoac metadata."
    exit 1
fi

mkdir -p "$PLUGIN_DIR"

# Avoid overwriting an existing installation
if [[ -f "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "Plugin Fcitx5 da duoc cai dat."
    echo "Khong ghi de ban hien tai."
    exit 0
fi

if [[ -e "$PLUGIN_DIR/$PLUGIN" ]]; then
    echo "ERROR: Duong dan plugin khong hop le."
    exit 1
fi

# Preserve original plugins
if [[ -e "$BACKUP_DIR" ]]; then
    echo "ERROR: Backup da ton tai:"
    echo "$BACKUP_DIR"
    echo "Dung lai de tranh ghi de ban sao."
    exit 1
fi

mkdir -p "$BACKUP_DIR"
cp -a "$PLUGIN_DIR/." "$BACKUP_DIR/"

# Rollback on installation failure
rollback() {
    echo
    echo "CAI DAT THAT BAI - DANG KHOI PHUC..."

    rm -f "$PLUGIN_DIR/$PLUGIN" "$PLUGIN_DIR/fcitx5.json"
    cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"
    rmdir "$BACKUP_DIR" 2>/dev/null || true

    echo "Da khoi phuc plugin goc."
}

trap rollback ERR

# Install plugin
install -m 755 "$SOURCE_DIR/plugins/$PLUGIN" "$PLUGIN_DIR/$PLUGIN"
install -m 644 "$SOURCE_DIR/plugins/fcitx5.json" "$PLUGIN_DIR/fcitx5.json"

# Verify dependencies using FAHASA Qt runtime
LDD_OUTPUT="$(LD_LIBRARY_PATH="$QT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    ldd "$PLUGIN_DIR/$PLUGIN")"

if grep -q "not found" <<< "$LDD_OUTPUT"; then
    echo "ERROR: Plugin co dependency chua duoc dap ung."
    false
fi

if ! grep -Fq "libQt6Core.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT"; then
    echo "ERROR: Plugin khong lien ket voi Qt cua FAHASA."
    false
fi

if ! grep -Fq "libQt6Widgets.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT"; then
    echo "ERROR: Qt6Widgets khong duoc nap tu FAHASA."
    false
fi

# Installation complete
trap - ERR

echo
echo "=========================================="
echo " CAI DAT THANH CONG!"
echo "=========================================="
echo "Plugin: $PLUGIN_DIR/$PLUGIN"
echo "Backup: $BACKUP_DIR"
echo
echo "Hay dong va mo lai FAHASA."
echo "Chuc ban go tieng Viet thanh cong!"
