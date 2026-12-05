#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="/opt/fahasa-camera-viewer"
QT_DIR="$APP_DIR/lib/qt6"
PLUGIN_DIR="$APP_DIR/plugins/platforminputcontexts"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LAUNCHER="$APP_DIR/launch.sh"
PLUGIN="libfcitx5platforminputcontextplugin.so"
BACKUP_DIR="$APP_DIR/plugins/platforminputcontexts.backup-fcitx5"
LAUNCH_BACKUP="$APP_DIR/launch.sh.backup-fcitx5"

ok()   { printf '  [OK] %s\n' "$*"; }
warn() { printf '  [!!] %s\n' "$*"; }
die()  { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

confirm() {
    local answer
    read -r -p "$1 [y/N]: " answer
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]]
}

install_packages() {
    local -a packages=("$@")
    ((${#packages[@]})) || return 0
    printf '\nCac goi can cai bo sung: %s\n' "${packages[*]}"
    if ! confirm "Ban co dong y cai cac goi nay bang APT?"; then
        die "Nguoi dung khong dong y cai dependency. Khong thay doi he thong."
    fi
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends "${packages[@]}"
}

printf '%s\n' '============================================' \
  ' FAHASA - FCITX5 AUTO INSTALLER v1.0.3' \
  '============================================'
[[ $EUID -eq 0 ]] || die "Vui long chay: sudo bash install.sh"

printf '\n[1/6] KIEM TRA HE THONG\n'
[[ "$(uname -m)" == "x86_64" ]] || die "Bo plugin nay chi ho tro Linux x86_64."
command -v apt-get >/dev/null || die "Khong tim thay APT. Bo cai nay danh cho Ubuntu/Kubuntu/Linux Mint va Debian-based."
command -v dpkg-query >/dev/null || die "Thieu dpkg-query."
ok "Linux x86_64 / APT"

missing_tools=()
for tool in ldd strings; do command -v "$tool" >/dev/null || missing_tools+=("$tool"); done
if ((${#missing_tools[@]})); then
    tool_pkgs=()
    for tool in "${missing_tools[@]}"; do
        case "$tool" in ldd|strings) tool_pkgs+=("libc-bin");; esac
    done
    mapfile -t tool_pkgs < <(printf '%s\n' "${tool_pkgs[@]}" | sort -u)
    install_packages "${tool_pkgs[@]}"
fi
ok "Cong cu kiem tra dependency"

printf '\n[2/6] KIEM TRA FAHASA VA QT\n'
[[ -x "$APP_DIR/bin/fahasa-camera-viewer" ]] || die "Khong tim thay FAHASA tai $APP_DIR."
[[ -f "$LAUNCHER" ]] || die "Khong tim thay launch.sh tai $LAUNCHER."
QT_CORE=""
for candidate in "$QT_DIR/libQt6Core.so.6" "$QT_DIR/libQt6Core.so.6.4.2"; do
    if [[ -f "$candidate" ]]; then QT_CORE="$candidate"; break; fi
done
[[ -n "$QT_CORE" ]] || die "Khong tim thay Qt Core trong $QT_DIR."
if ! strings "$QT_CORE" | grep -F 'Qt 6.4.2' >/dev/null; then
    die "Qt runtime cua FAHASA khong xac nhan phien ban 6.4.2. Khong thay the Qt cua ung dung."
fi
ok "FAHASA va Qt 6.4.2"

printf '\n[3/6] KIEM TRA FCITX5 / VDKEY\n'
fcitx_missing=()
command -v fcitx5 >/dev/null || fcitx_missing+=("fcitx5")
command -v fcitx5-remote >/dev/null || fcitx_missing+=("fcitx5")
if ((${#fcitx_missing[@]})); then
    install_packages fcitx5
fi
if ! command -v fcitx5 >/dev/null || ! command -v fcitx5-remote >/dev/null; then
    die "Fcitx5 chua san sang sau khi kiem tra/cai dat."
fi
ok "Fcitx5 da duoc cai"
if fcitx5-remote >/dev/null 2>&1 && [[ "$(fcitx5-remote -n 2>/dev/null || true)" == "vdkey" ]]; then
    ok "VDKey dang duoc chon"
else
    warn "Chua xac nhan duoc VDKey dang duoc chon. Plugin van co the cai; hay them/chon VDKey trong cau hinh Fcitx5."
fi

printf '\n[4/6] KIEM TRA DEPENDENCY CUA PLUGIN\n'
[[ -f "$SOURCE_DIR/plugins/$PLUGIN" ]] || die "Thieu plugin $PLUGIN."
[[ -f "$SOURCE_DIR/plugins/fcitx5.json" ]] || die "Thieu metadata fcitx5.json."
LD_LIBRARY_PATH="$QT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$SOURCE_DIR/plugins/$PLUGIN" > /tmp/fahasa-fcitx5-ldd.$$
cat "/tmp/fahasa-fcitx5-ldd.$$"
mapfile -t missing_libs < <(awk '/not found/ {print $1}' "/tmp/fahasa-fcitx5-ldd.$$")
rm -f "/tmp/fahasa-fcitx5-ldd.$$"
if ((${#missing_libs[@]})); then
    printf '\nThu vien dang thieu:\n'
    printf '  - %s\n' "${missing_libs[@]}"
    if ! command -v apt-file >/dev/null; then
        warn "Khong co apt-file de tra cuu chinh xac goi Debian cung cap cac SONAME tren."
        if confirm "Cai apt-file de tra cuu goi chua thu vien?"; then
            install_packages apt-file
            apt-file update
        else
            die "Khong the xac dinh an toan goi can cai. Khong tu doan ten goi."
        fi
    fi
    apt-file update
    packages=()
    for lib in "${missing_libs[@]}"; do
        pkg="$(apt-file search -x "/${lib}$" 2>/dev/null | awk -F: '{print $1}' | sort -u | head -n1 || true)"
        [[ -n "$pkg" ]] || die "Khong tim duoc goi APT cung cap $lib."
        packages+=("$pkg")
    done
    mapfile -t packages < <(printf '%s\n' "${packages[@]}" | sort -u)
    install_packages "${packages[@]}"
    LD_LIBRARY_PATH="$QT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$SOURCE_DIR/plugins/$PLUGIN" | tee /tmp/fahasa-fcitx5-verify.$$
    if grep -F 'not found' /tmp/fahasa-fcitx5-verify.$$ >/dev/null; then
        rm -f /tmp/fahasa-fcitx5-verify.$$
        die "Van con dependency bi thieu sau khi cai goi."
    fi
    rm -f /tmp/fahasa-fcitx5-verify.$$
else
    ok "Khong phat hien thu vien bi thieu"
fi

printf '\n[5/6] KIEM TRA LIEN KET QT CUA FAHASA\n'
LDD_OUTPUT="$(LD_LIBRARY_PATH="$QT_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$SOURCE_DIR/plugins/$PLUGIN")"
grep -F "libQt6Core.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT" >/dev/null || die "Plugin khong lien ket voi Qt Core cua FAHASA."
grep -F "libQt6Widgets.so.6 => $QT_DIR/" <<< "$LDD_OUTPUT" >/dev/null || die "Qt6Widgets khong duoc nap tu FAHASA."
ok "Plugin lien ket voi Qt runtime cua FAHASA"

printf '\n[6/6] CAI DAT PLUGIN VA CAU HINH VDKEY\n'
mkdir -p "$PLUGIN_DIR"
if [[ -e "$BACKUP_DIR" || -e "$LAUNCH_BACKUP" ]]; then
    die "Da ton tai backup cu. Hay go cai dat hoac kiem tra backup truoc; khong ghi de."
fi
if [[ -e "$PLUGIN_DIR/$PLUGIN" ]]; then
    die "Plugin Fcitx5 da ton tai. Khong ghi de ban hien tai."
fi

# Backup the original platform input plugins and launcher before modifying either.
mkdir -p "$BACKUP_DIR"
cp -a "$PLUGIN_DIR/." "$BACKUP_DIR/"
cp -a "$LAUNCHER" "$LAUNCH_BACKUP"
rollback() {
    local status=$?
    trap - ERR
    echo "\nCAI DAT THAT BAI - DANG KHOI PHUC..."
    rm -f "$PLUGIN_DIR/$PLUGIN" "$PLUGIN_DIR/fcitx5.json"
    cp -a "$BACKUP_DIR/." "$PLUGIN_DIR/" 2>/dev/null || true
    cp -a "$LAUNCH_BACKUP" "$LAUNCHER" 2>/dev/null || true
    echo "Da khoi phuc plugin va launch.sh goc."
    exit "$status"
}
trap rollback ERR
install -m 755 "$SOURCE_DIR/plugins/$PLUGIN" "$PLUGIN_DIR/$PLUGIN"
install -m 644 "$SOURCE_DIR/plugins/fcitx5.json" "$PLUGIN_DIR/fcitx5.json"

# Add input-method environment variables idempotently; preserve all other launcher logic.
for setting in 'export QT_IM_MODULE=fcitx' 'export GTK_IM_MODULE=fcitx' 'export XMODIFIERS=@im=fcitx'; do
    grep -Fqx "$setting" "$LAUNCHER" || sed -i "/^export QT_PLUGIN_PATH=/a\\$setting" "$LAUNCHER"
done
bash -n "$LAUNCHER"

trap - ERR
printf '\n============================================\n CAI DAT THANH CONG!\n============================================\n'
printf 'Plugin: %s/%s\n' "$PLUGIN_DIR" "$PLUGIN"
printf 'Backup plugin: %s\n' "$BACKUP_DIR"
printf 'Backup launcher: %s\n' "$LAUNCH_BACKUP"
printf '\nHay dong va mo lai FAHASA de thu go tieng Viet.\n'
