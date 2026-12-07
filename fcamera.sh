#!/usr/bin/env bash
set -Eeuo pipefail

# FAHASA Camera Viewer - Fcitx5 installer bootstrapper
# Run with:
# bash <(curl -fsSL https://raw.githubusercontent.com/longnguyen2026/gotiengviet/main/fcamera.sh)

REPO_BASE="https://raw.githubusercontent.com/longnguyen2026/gotiengviet/main/fcamera"
ZIP_NAME="fahasa-fcitx5-qt6.4.2-v1.0.3.zip"
ZIP_SHA256="cec5c82ddb03a2a99b85af1486ac2573d6799ac7ccbe970234781d815abd9589"

say() { printf '\n[FAHASA Fcitx5] %s\n' "$*"; }
die() { printf '\n[LOI] %s\n' "$*" >&2; exit 1; }

for cmd in curl unzip sha256sum mktemp find; do
    command -v "$cmd" >/dev/null 2>&1 || die "Thieu lenh '$cmd'. Hay cai dat truoc khi tiep tuc."
done

if [[ "$EUID" -eq 0 ]]; then
    SUDO=()
else
    command -v sudo >/dev/null 2>&1 || die "Khong tim thay sudo."
    SUDO=(sudo)
fi

TMP_DIR="$(mktemp -d -t fahasa-fcitx5.XXXXXX)"
cleanup() { rm -rf -- "$TMP_DIR"; }
trap cleanup EXIT INT TERM

say "Dang tai $ZIP_NAME tu GitHub..."
curl --fail --location --silent --show-error \
    "$REPO_BASE/$ZIP_NAME" \
    --output "$TMP_DIR/$ZIP_NAME"

say "Dang kiem tra SHA256..."
printf '%s  %s\n' "$ZIP_SHA256" "$TMP_DIR/$ZIP_NAME" | sha256sum --check --status \
    || die "SHA256 khong khop. Tu choi chay bo cai de dam bao an toan."

say "Dang giai nen..."
unzip -oq "$TMP_DIR/$ZIP_NAME" -d "$TMP_DIR/unpacked"

INSTALLER="$(find "$TMP_DIR/unpacked" -type f -name install.sh -print -quit)"
[[ -n "$INSTALLER" ]] || die "Khong tim thay install.sh trong goi cai dat."

say "Chuan bi chay bo cai FAHASA Fcitx5 v1.0.3..."
"${SUDO[@]}" bash "$INSTALLER"

say "Da ket thuc trinh cai dat."
