#!/usr/bin/env bash
set -euo pipefail
# Fix lỗi Chrome không gõ được tiếng việt VDkey
# 1. Ghi cờ --ozone-platform=x11 vào chrome-flags.conf cho user hiện tại
USER_NAME="${SUDO_USER:-$USER}"
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)

mkdir -p "$USER_HOME/.config" "$USER_HOME/.local/share/applications"
cat <<'EOF' > "$USER_HOME/.config/chrome-flags.conf"
--ozone-platform=x11
EOF
chown "$USER_NAME:$USER_NAME" "$USER_HOME/.config/chrome-flags.conf"

# 2. Ghi đè launcher cục bộ của Chrome để mọi cách mở từ menu đều nhận fcitx5
if [[ -f /usr/share/applications/google-chrome.desktop ]]; then
    cp -f /usr/share/applications/google-chrome.desktop "$USER_HOME/.local/share/applications/google-chrome.desktop"
    sed -i 's|^Exec=/usr/bin/google-chrome-stable|Exec=env GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx /usr/bin/google-chrome-stable --ozone-platform=x11|g' "$USER_HOME/.local/share/applications/google-chrome.desktop"
    chown "$USER_NAME:$USER_NAME" "$USER_HOME/.local/share/applications/google-chrome.desktop"
    sudo -u "$USER_NAME" update-desktop-database "$USER_HOME/.local/share/applications" </dev/null >/dev/null 2>&1 || true
fi
