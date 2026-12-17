#!/usr/bin/env bash
set -Eeuo pipefail

# LONG PRO - Google Chrome + VDKey/Fcitx5 on Kubuntu Wayland
# Per-user launcher fix. No system-wide changes, no KWin edits, no pkill.

BIN="/usr/bin/google-chrome-stable"
WRAPPER_DIR="${HOME}/.local/bin"
WRAPPER="${WRAPPER_DIR}/google-chrome-vdkey"
APP_DIR="${HOME}/.local/share/applications"
DESKTOP="${APP_DIR}/google-chrome-vdkey.desktop"
BACKUP="${DESKTOP}.vdkey-backup"

log() { printf '[INFO] %s\n' "$*"; }
die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

[[ "${EUID}" -ne 0 ]] || die "Không chạy bằng sudo/root. Hãy chạy bằng tài khoản desktop Kubuntu."
[[ -n "${HOME:-}" && -d "$HOME" ]] || die "Không xác định được HOME."
command -v python3 >/dev/null 2>&1 || die "Thiếu python3."

find_chrome_desktop() {
    local f
    for f in /usr/share/applications/google-chrome.desktop \
             /usr/share/applications/google-chrome-stable.desktop; do
        if [[ -f "$f" ]]; then printf '%s\n' "$f"; return 0; fi
    done
    return 1
}

install_fix() {
    local source_desktop
    source_desktop="$(find_chrome_desktop)" ||
        die "Không tìm thấy Google Chrome desktop launcher."
    [[ -x "$BIN" ]] || die "Không tìm thấy $BIN."

    mkdir -p "$WRAPPER_DIR" "$APP_DIR"

    if [[ -e "$DESKTOP" && ! -e "$BACKUP" ]]; then
        cp -a "$DESKTOP" "$BACKUP"
        log "Đã sao lưu launcher cũ: $BACKUP"
    fi

    cat > "$WRAPPER" <<'WRAPPER_EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
exec /usr/bin/google-chrome-stable --ozone-platform=wayland "$@"
WRAPPER_EOF
    chmod 755 "$WRAPPER"

    cp "$source_desktop" "$DESKTOP"
    python3 - "$DESKTOP" "$WRAPPER" <<'PY'
import re
import sys
from pathlib import Path

desktop = Path(sys.argv[1])
wrapper = sys.argv[2]
lines = desktop.read_text(encoding="utf-8").splitlines()
out = []
count = 0

for line in lines:
    if line.startswith("Exec="):
        value = line[5:]
        value = re.sub(r'--ozone-platform=[^\s]+', '', value).strip()
        match = re.match(r'(?:"[^"]+"|\S+)', value)
        value = wrapper + (value[match.end():] if match else "")
        line = "Exec=" + value
        count += 1
    out.append(line)

if not count:
    raise SystemExit("Không tìm thấy dòng Exec= trong launcher Chrome.")

for i, line in enumerate(out):
    if line.startswith("Name="):
        out[i] = "Name=Google Chrome (VDKey)"
        break

desktop.write_text("\n".join(out) + "\n", encoding="utf-8")
PY
    chmod 644 "$DESKTOP"

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
    fi

    log "Đã tạo launcher: $DESKTOP"
    log "Đóng Chrome bình thường, sau đó mở 'Google Chrome (VDKey)' từ menu."
    log "Launcher đặt Chrome ở Wayland native và truyền biến môi trường Fcitx5."
}

uninstall_fix() {
    rm -f "$DESKTOP" "$WRAPPER"
    if [[ -f "$BACKUP" ]]; then
        mv "$BACKUP" "$DESKTOP"
        log "Đã khôi phục launcher trước đó."
    else
        log "Không có launcher sao lưu để khôi phục."
    fi
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
    fi
    log "Đã gỡ cấu hình VDKey; không thay đổi cấu hình hệ thống."
}

case "${1:-install}" in
    install|--install) install_fix ;;
    uninstall|--uninstall|remove) uninstall_fix ;;
    *)
        echo "Cách dùng: $0 [--install|--uninstall]"
        exit 2
        ;;
esac
