#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
QT_DIR="$APP_DIR/lib/qt6"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
LAUNCHER="$APP_DIR/launch.sh"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

PLUGIN="libfcitx5platforminputcontextplugin.so"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"
LAUNCHER_BACKUP="$APP_DIR/launch.sh.backup-fcitx5"
QT_CORE="$QT_DIR/libQt6Core.so.6"

PLUGIN_INSTALLED_BY_THIS_RUN=0
LAUNCHER_BACKED_UP_BY_THIS_RUN=0

 echo "=========================================="
echo " FAHASA - FCITX5 VIETNAMESE INPUT SUPPORT"
echo "=========================================="

if [[ $EUID -ne 0 ]]; then
    echo "Vui long chay: sudo bash install.sh"
    exit 1
fi

if [[ ! -x "$APP_DIR/bin/fahasa-camera-viewer" || ! -f "$LAUNCHER" ]]; then
    echo "ERROR: Khong tim thay FAHASA hoac launch.sh."
    exit 1
fi

# Check the bundled Qt ABI and version. Some FAHASA builds expose only
# libQt6Core.so.6 rather than the fully versioned libQt6Core.so.6.4.2.
if [[ ! -f "$QT_CORE" ]]; then
    echo "ERROR: Khong tim thay Qt Core: $QT_CORE"
    exit 1
fi

if ! strings "$QT_CORE" | grep -F "Qt 6.4.2" >/dev/null; then
    echo "ERROR: FAHASA khong su dung Qt 6.4.2."
    exit 1
fi

if [[ ! -f "$SOURCE_DIR/plugins/$PLUGIN" ||
      ! -f "$SOURCE_DIR/plugins/fcitx5.json" ]]; then
    echo "ERROR: Khong tim thay plugin hoac metadata."
    exit 1
fi

mkdir -p "$PLUGIN_DIR"

rollback() {
    local status=$?
    trap - ERR
    echo
    echo "CAI DAT THAT BAI - DANG KHOI PHUC..."

    if [[ $PLUGIN_INSTALLED_BY_THIS_RUN -eq 1 ]]; then
        rm -f -- "$PLUGIN_DIR/$PLUGIN" "$PLUGIN_DIR/fcitx5.json"
    fi

    if [[ $LAUNCHER_BACKED_UP_BY_THIS_RUN -eq 1 && -f "$LAUNCHER_BACKUP" ]]; then
        cp -a -- "$LAUNCHER_BACKUP" "$LAUNCHER"
        rm -f -- "$LAUNCHER_BACKUP"
    fi

    if [[ -d "$BACKUP_DIR" && $PLUGIN_INSTALLED_BY_THIS_RUN -eq 1 ]]; then
        cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/"
        rmdir "$BACKUP_DIR" 2>/dev/null || true
    fi

    echo "Da thuc hien khoi phuc cac thay doi cua lan cai dat nay."
    exit "$status"
}
trap rollback ERR

# Install the Qt platform input-context plugin only if it is not already present.
if [[ ! -f "$PLUGIN_DIR/$PLUGIN" ]]; then
    if [[ -e "$PLUGIN_DIR/$PLUGIN" ]]; then
        echo "ERROR: Duong dan plugin khong hop le."
        false
    fi

    if [[ -e "$BACKUP_DIR" ]]; then
        echo "ERROR: Backup plugin da ton tai nhung plugin chua duoc cai."
        echo "Kiem tra thu cong: $BACKUP_DIR"
        false
    fi

    mkdir -p "$BACKUP_DIR"
    cp -a "$PLUGIN_DIR/." "$BACKUP_DIR/"

    install -m 755 "$SOURCE_DIR/plugins/$PLUGIN" "$PLUGIN_DIR/$PLUGIN"
    install -m 644 "$SOURCE_DIR/plugins/fcitx5.json" "$PLUGIN_DIR/fcitx5.json"
    PLUGIN_INSTALLED_BY_THIS_RUN=1
else
    echo "Plugin Fcitx5 da co san; se giu nguyen plugin hien tai."
fi

# Verify dependencies against FAHASA's own Qt runtime.
LDD_OUTPUT="$(LD_LIBRARY_PATH="$QT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    ldd "$PLUGIN_DIR/$PLUGIN")"

if grep -q "not found" <<< "$LDD_OUTPUT"; then
    echo "ERROR: Plugin co dependency chua duoc dap ung."
    false
fi

if ! grep -F "libQt6Core.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT" >/dev/null; then
    echo "ERROR: Plugin khong lien ket voi Qt cua FAHASA."
    false
fi

if ! grep -F "libQt6Widgets.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT" >/dev/null; then
    echo "ERROR: Qt6Widgets khong duoc nap tu FAHASA."
    false
fi

# Ensure FAHASA exports the input-method variables before starting Qt.
# Keep the original launcher and its camera/group-launch logic intact.
if ! grep -Fq 'export QT_IM_MODULE=fcitx' "$LAUNCHER" ||
   ! grep -Fq 'export GTK_IM_MODULE=fcitx' "$LAUNCHER" ||
   ! grep -Fq 'export XMODIFIERS=@im=fcitx' "$LAUNCHER"; then

    if [[ ! -f "$LAUNCHER_BACKUP" ]]; then
        cp -a -- "$LAUNCHER" "$LAUNCHER_BACKUP"
        LAUNCHER_BACKED_UP_BY_THIS_RUN=1
    fi

    TMP_LAUNCHER="$(mktemp "${LAUNCHER}.XXXXXX")"
    if ! awk '
        /^export QT_PLUGIN_PATH="\$qt_plugin_dir"$/ {
            print
            print "export QT_IM_MODULE=fcitx"
            print "export GTK_IM_MODULE=fcitx"
            print "export XMODIFIERS=@im=fcitx"
            inserted=1
            next
        }
        { print }
        END { if (!inserted) exit 42 }
    ' "$LAUNCHER" > "$TMP_LAUNCHER"; then
        rm -f -- "$TMP_LAUNCHER"
        echo "ERROR: Khong tim thay vi tri chen bien moi trong launch.sh."
        false
    fi

    chmod --reference="$LAUNCHER" "$TMP_LAUNCHER"
    chown --reference="$LAUNCHER" "$TMP_LAUNCHER"
    mv -f -- "$TMP_LAUNCHER" "$LAUNCHER"
else
    echo "launch.sh da co cau hinh Fcitx5; khong chen lap lai."
fi

bash -n "$LAUNCHER"
trap - ERR

echo
echo "=========================================="
echo " CAI DAT THANH CONG!"
echo "=========================================="
echo "Plugin: $PLUGIN_DIR/$PLUGIN"
echo "Backup plugin goc: $BACKUP_DIR"
if [[ -f "$LAUNCHER_BACKUP" ]]; then
    echo "Backup launch.sh: $LAUNCHER_BACKUP"
fi
echo
echo "Hay dong va mo lai FAHASA."
echo "Chuc ban go tieng Viet thanh cong!"
