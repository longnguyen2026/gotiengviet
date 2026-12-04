#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "Vui lòng chạy script với quyền root/sudo: sudo bash $0"
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive

GDRIVE_MS_FONTS_ID="1a4Z3aPT3lAIy_V8SwKsZgDv7eY1RptvN"
GDRIVE_VNI_FONTS_ID="1N6mkOZonvxfjLowAxza961lkaIJwrGH_"
TMP_DIR="/tmp/fahasa-wps-fix-$$"
mkdir -p "$TMP_DIR"

cleanup_tmp() {
    rm -rf "$TMP_DIR" 2>/dev/null || true
}
trap cleanup_tmp EXIT

prepare_dpkg_clean() {
    if command -v dkms >/dev/null 2>&1 && dkms status 2>/dev/null | grep -qi "ovpn-dco"; then
        dkms remove -m ovpn-dco --all 2>/dev/null || true
    fi
    rm -rf /var/lib/dkms/ovpn-dco 2>/dev/null || true
    dpkg --remove --force-all ovpn-dco-dkms ovpn-dco 2>/dev/null || true
    apt-get purge -y "ovpn-dco*" >/dev/null 2>&1 || true

    if ! pgrep -x apt >/dev/null 2>&1 && ! pgrep -x apt-get >/dev/null 2>&1 && ! pgrep -x dpkg >/dev/null 2>&1; then
        rm -f /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/cache/apt/archives/lock 2>/dev/null || true
    fi

    dpkg --configure -a || true
    apt-get install -f -y
}

download_gdrive_zip() {
    local file_id="$1"
    local out_zip="$2"
    local url="https://drive.google.com/uc?export=download&id=${file_id}"

    curl -fsSL -L -c "$TMP_DIR/cookies.txt" "$url" -o "$out_zip" 2>/dev/null || return 1
    if unzip -tq "$out_zip" >/dev/null 2>&1; then
        return 0
    fi

    local confirm_token
    confirm_token=$(grep -oE 'confirm=([0-9A-Za-z_-]+)' "$out_zip" | head -n 1 | cut -d= -f2 || true)
    if [[ -n "$confirm_token" ]]; then
        curl -fsSL -L -b "$TMP_DIR/cookies.txt" "https://drive.google.com/uc?export=download&confirm=${confirm_token}&id=${file_id}" -o "$out_zip" 2>/dev/null || return 1
        unzip -tq "$out_zip" >/dev/null 2>&1 && return 0
    fi

    curl -fsSL -L "https://drive.usercontent.google.com/download?id=${file_id}&export=download&confirm=t" -o "$out_zip" 2>/dev/null || return 1
    unzip -tq "$out_zip" >/dev/null 2>&1
}

install_zip_fonts() {
    local zip_path="$1"
    local dest_dir="$2"
    local extract_sub="$3"

    mkdir -p "$dest_dir" "$extract_sub"
    unzip -oq "$zip_path" -d "$extract_sub"
    find "$extract_sub" -type f \( -iname "*.ttf" -o -iname "*.otf" -o -iname "*.ttc" \) -exec cp -f {} "$dest_dir/" \;
    find "$dest_dir" -type f -size 0c -delete
    find "$dest_dir" -type f -exec chmod 0644 {} +
    chmod 0755 "$dest_dir"
}

echo "[1/6] Kiểm tra hệ thống gói và cài đặt công cụ hỗ trợ (curl, unzip, cabextract, fontconfig)..."
prepare_dpkg_clean
apt-get update -y
apt-get install -y curl unzip cabextract fontconfig

echo "[2/6] Tải và cài đặt bộ font Microsoft (Times New Roman) & font VNI từ Google Drive..."
if download_gdrive_zip "$GDRIVE_MS_FONTS_ID" "$TMP_DIR/ms-fonts.zip"; then
    install_zip_fonts "$TMP_DIR/ms-fonts.zip" "/usr/local/share/fonts/ms-fonts" "$TMP_DIR/ex-ms"
    echo "  - Đã cài xong bộ font Microsoft (Times New Roman) vào /usr/local/share/fonts/ms-fonts"
else
    echo "  - Cảnh báo: Không tải được gói font Microsoft từ Google Drive (kiểm tra kết nối hoặc quyền chia sẻ link)."
fi

if download_gdrive_zip "$GDRIVE_VNI_FONTS_ID" "$TMP_DIR/vni-fonts.zip"; then
    install_zip_fonts "$TMP_DIR/vni-fonts.zip" "/usr/local/share/fonts/vni-fonts" "$TMP_DIR/ex-vni"
    echo "  - Đã cài xong bộ font VNI vào /usr/local/share/fonts/vni-fonts"
else
    echo "  - Cảnh báo: Không tải được gói font VNI từ Google Drive (kiểm tra kết nối hoặc quyền chia sẻ link)."
fi

find /usr/local/share/fonts -type f -size 0c -delete 2>/dev/null || true
fc-cache -fv >/dev/null 2>&1 || fc-cache -f

echo "[3/6] Dọn tiến trình WPS Office cũ và cập nhật wrapper bộ gõ (Fcitx5 / IBus)..."
pkill -9 -f "/opt/kingsoft/wps-office" 2>/dev/null || true
pkill -9 -f "wpscloudsvr" 2>/dev/null || true

IM_BLOCK_START="# >>> FAHASA IME FIX >>>"
IM_BLOCK_END="# <<< FAHASA IME FIX <<<"

IM_LINES='if pgrep -x fcitx5 >/dev/null 2>&1; then
  export GTK_IM_MODULE=fcitx
  export QT_IM_MODULE=xim
  export XMODIFIERS=@im=fcitx
elif pgrep -x ibus-daemon >/dev/null 2>&1; then
  export GTK_IM_MODULE=ibus
  export QT_IM_MODULE=ibus
  export XMODIFIERS=@im=ibus
else
  export GTK_IM_MODULE=fcitx
  export QT_IM_MODULE=xim
  export XMODIFIERS=@im=fcitx
fi'

for wrapper in /usr/bin/wps /usr/bin/et /usr/bin/wpp; do
    if [[ -f "$wrapper" ]]; then
        [[ -f "${wrapper}.bak" ]] || cp -f "$wrapper" "${wrapper}.bak"
        python3 - "$wrapper" "$IM_BLOCK_START" "$IM_BLOCK_END" "$IM_LINES" <<'PY'
import sys

path, start_marker, end_marker, im_lines = sys.argv[1:5]
with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

for old_s, old_e in [("# >>> FAHASA FCITX5 IME FIX >>>", "# <<< FAHASA FCITX5 IME FIX <<<")]:
    if old_s in content and old_e in content:
        pre, rest = content.split(old_s, 1)
        _, post = rest.split(old_e, 1)
        if post.startswith("\n"):
            post = post[1:]
        content = pre + post

block = f"{start_marker}\n{im_lines}\n{end_marker}\n"

if start_marker in content and end_marker in content:
    pre, rest = content.split(start_marker, 1)
    _, post = rest.split(end_marker, 1)
    if post.startswith("\n"):
        post = post[1:]
    new_content = pre + block + post
else:
    lines = content.splitlines(keepends=True)
    if lines and lines[0].startswith("#!"):
        new_content = lines[0] + block + "".join(lines[1:])
    else:
        new_content = block + content

if new_content != content:
    with open(path, "w", encoding="utf-8") as f:
        f.write(new_content)
PY
        chmod +x "$wrapper"
        bash -n "$wrapper"
        echo "  - Đã cập nhật wrapper: $wrapper"
    fi
done

echo "[4/6] Cấu hình Fontconfig ưu tiên Times New Roman và chống nhảy font tiếng Việt..."
mkdir -p /etc/fonts/conf.d
cat <<'EOF' > /etc/fonts/conf.d/99-wps-vietnamese-fix.conf
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <match target="pattern">
    <test qual="any" name="family">
      <string>Times New Roman</string>
    </test>
    <edit name="family" mode="prepend" binding="strong">
      <string>Times New Roman</string>
    </edit>
  </match>
  <match target="pattern">
    <test name="lang" compare="contains">
      <string>vi</string>
    </test>
    <edit name="family" mode="append">
      <string>Times New Roman</string>
      <string>Liberation Sans</string>
      <string>Noto Sans</string>
    </edit>
  </match>
</fontconfig>
EOF
fc-cache -f

target_users=()
[[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]] && target_users+=("${SUDO_USER}")
for u in it nhanvien fhs long; do
    if id "$u" >/dev/null 2>&1; then
        target_users+=("$u")
    fi
done
mapfile -t unique_users < <(printf '%s\n' "${target_users[@]}" | awk '!seen[$0]++')

echo "[5/6] Tắt tăng tốc phần cứng, khóa font Sheet Times New Roman và dọn cache WPS..."
for u in "${unique_users[@]}"; do
    user_home=$(getent passwd "$u" | cut -d: -f6)
    [[ -n "$user_home" && -d "$user_home" ]] || continue

    conf_dir="${user_home}/.config/Kingsoft"
    conf_file="${conf_dir}/Office.conf"
    mkdir -p "$conf_dir"

    python3 - "$conf_file" <<'PY'
import os, sys

conf = sys.argv[1]
lines = []
if os.path.exists(conf):
    with open(conf, "r", encoding="utf-8", errors="replace") as f:
        lines = f.readlines()

filtered = [
    l for l in lines
    if not l.strip().startswith((
        "common\\EnableHardwareAcceleration=",
        "wpscloudsvr\\",
        "et\\Application%20Settings\\StandardFont=",
        "et\\Application%20Settings\\ThemeStandardFont=",
    ))
]
if not any(l.strip() == "[6.0]" for l in filtered):
    filtered.insert(0, "[6.0]\n")

out = []
inserted = False
for l in filtered:
    out.append(l)
    if l.strip() == "[6.0]" and not inserted:
        out.append("common\\EnableHardwareAcceleration=false\n")
        out.append("et\\Application%20Settings\\StandardFont=Times New Roman\n")
        out.append("et\\Application%20Settings\\ThemeStandardFont=Times New Roman\n")
        inserted = True

with open(conf, "w", encoding="utf-8") as f:
    f.writelines(out)
PY

    rm -rf "${user_home}/.cache/Kingsoft" "${user_home}/.local/share/Kingsoft/office6/data/backup/"*.tmp 2>/dev/null || true
    chown -R "$u:$u" "$conf_dir" 2>/dev/null || true
    echo "  - Đã tối ưu cấu hình, khóa font Sheet & dọn cache cho user: $u"
done

echo "[6/6] Khóa font mặc định Times New Roman trong template Normal.dotm cho các tài khoản..."
BASE_DOTM="$TMP_DIR/Normal-TimesNewRoman.dotm"
python3 - "$BASE_DOTM" <<'PY'
import sys, zipfile

out_path = sys.argv[1]
content_types = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
</Types>
"""
rels = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>
"""
styles_xml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:docDefaults>
    <w:rPrDefault>
      <w:rPr>
        <w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman" w:eastAsia="Times New Roman"/>
      </w:rPr>
    </w:rPrDefault>
  </w:docDefaults>
</w:styles>
"""
with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    zf.writestr("[Content_Types].xml", content_types)
    zf.writestr("_rels/.rels", rels)
    zf.writestr("word/styles.xml", styles_xml)
PY

for u in "${unique_users[@]}"; do
    u_home=$(getent passwd "$u" | cut -d: -f6)
    [[ -n "$u_home" && -d "$u_home" ]] || continue

    tpl_base="$u_home/.local/share/Kingsoft/office6/templates/wps"
    tpl_dirs=$(find "$tpl_base" -mindepth 1 -maxdepth 1 -type d 2>/dev/null || true)
    [[ -z "$tpl_dirs" ]] && tpl_dirs="$tpl_base/en_US"

    while IFS= read -r d; do
        [[ -n "$d" ]] || continue
        mkdir -p "$d"
        target_dotm="$d/Normal.dotm"
        if [[ -f "$target_dotm" && -s "$target_dotm" ]]; then
            [[ -f "${target_dotm}.bak" ]] || cp -f "$target_dotm" "${target_dotm}.bak" 2>/dev/null || true
            python3 - "$target_dotm" "$BASE_DOTM" <<'PY'
import os, shutil, sys, zipfile, xml.etree.ElementTree as ET

target, fallback = sys.argv[1:3]
W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
ET.register_namespace("w", W_NS)

try:
    tmp_zip = target + ".tmp.zip"
    patched = False
    with zipfile.ZipFile(target, "r") as zin, zipfile.ZipFile(tmp_zip, "w", compression=zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            data = zin.read(item.filename)
            if item.filename == "word/styles.xml":
                root = ET.fromstring(data)
                for elem in root.iter(f"{{{W_NS}}}rFonts"):
                    for attr in ("ascii", "hAnsi", "cs", "eastAsia"):
                        elem.set(f"{{{W_NS}}}{attr}", "Times New Roman")
                    patched = True
                data = ET.tostring(root, encoding="utf-8", xml_declaration=True)
            zout.writestr(item, data)
    if patched:
        shutil.move(tmp_zip, target)
    else:
        os.remove(tmp_zip)
        shutil.copyfile(fallback, target)
except Exception:
    shutil.copyfile(fallback, target)
PY
        else
            cp -f "$BASE_DOTM" "$target_dotm"
        fi
        chown -R "$u:$u" "$u_home/.local/share/Kingsoft" 2>/dev/null || true
        echo "  - Đã khóa Times New Roman trong template cho [$u]: $target_dotm"
    done <<< "$tpl_dirs"
done

# Fix gõ đúp từ trên WPS 12

apply_vdkey_wps_fix() {
    if pgrep -x fcitx5 >/dev/null 2>&1 || command -v vdkey >/dev/null 2>&1; then
        if command -v im-config >/dev/null 2>&1; then
            im-config -n fcitx5 2>/dev/null || true
            for u in "${SUDO_USER:-}" it nhanvien fhs long; do
                if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
                    su - "$u" -c "im-config -n fcitx5" 2>/dev/null || true
                fi
            done
        fi

        mkdir -p /etc/environment.d /etc/profile.d
        cat <<'EOF' > /etc/environment.d/90-vdkey-fcitx5.conf
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
QT_IM_MODULES=wayland;fcitx
XMODIFIERS=@im=fcitx
EOF

        cat <<'EOF' > /etc/profile.d/vdkey-fcitx5.sh
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export QT_IM_MODULES="wayland;fcitx"
export XMODIFIERS=@im=fcitx
EOF
        chmod 0644 /etc/environment.d/90-vdkey-fcitx5.conf /etc/profile.d/vdkey-fcitx5.sh

        for u in "${SUDO_USER:-}" it nhanvien fhs long; do
            if [[ -n "$u" && "$u" != "root" ]] && id "$u" >/dev/null 2>&1; then
                u_uid=$(id -u "$u")
                if [[ -S "/run/user/${u_uid}/bus" ]]; then
                    su - "$u" -c "export GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx QT_IM_MODULES=wayland\;fcitx XMODIFIERS=@im=fcitx; dbus-update-activation-environment --systemd GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS 2>/dev/null || true; systemctl --user import-environment GTK_IM_MODULE QT_IM_MODULE QT_IM_MODULES XMODIFIERS 2>/dev/null || true" || true
                fi
            fi
        done

        for wrapper in /usr/bin/wps /usr/bin/et /usr/bin/wpp; do
            if [[ -f "$wrapper" ]]; then
                [[ -f "${wrapper}.bak" ]] || cp -f "$wrapper" "${wrapper}.bak"
                python3 - "$wrapper" <<'PY'
import sys

path = sys.argv[1]
start_m = "# >>> FAHASA IME FIX >>>"
end_m = "# <<< FAHASA IME FIX <<<"
block = (
    f"{start_m}\n"
    "export GTK_IM_MODULE=fcitx\n"
    "export QT_IM_MODULE=fcitx\n"
    "export QT_IM_MODULES=wayland;fcitx\n"
    "export XMODIFIERS=@im=fcitx\n"
    f"{end_m}\n"
)

with open(path, "r", encoding="utf-8", errors="replace") as f:
    content = f.read()

if start_m in content and end_m in content:
    pre, rest = content.split(start_m, 1)
    _, post = rest.split(end_m, 1)
    if post.startswith("\n"):
        post = post[1:]
    new_content = pre + block + post
else:
    lines = content.splitlines(keepends=True)
    if lines and lines[0].startswith("#!"):
        new_content = lines[0] + block + "".join(lines[1:])
    else:
        new_content = block + content

with open(path, "w", encoding="utf-8") as f:
    f.write(new_content)
PY
                chmod +x "$wrapper"
            fi
        done
    fi
}

# đoạn này trở lên fix gõ đúp từ

echo "Hoàn tất [6/6]. Mở lại WPS Office từ menu/shortcut để kiểm tra."
echo "NOTES: Kiểm tra trên WPS Docs ở mục Ctrl+D tại 3 dòng cần Font Times New Roman => Default."
