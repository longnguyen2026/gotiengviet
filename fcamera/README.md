# FAHASA Camera Viewer - Fcitx5 Vietnamese Input Support

Bo cai ho tro go tieng Viet Fcitx5 cho FAHASA Camera Viewer su dung Qt 6.4.2 tren Linux x86-64.

## Cai dat

Mo Terminal tai thu muc `fahasa-fcitx5` va chay:

```bash
sudo bash install.sh
```

Installer tu dong:
- Kiem tra dung Qt 6.4.2, chap nhan ca ten thu vien `libQt6Core.so.6` va `libQt6Core.so.6.4.2`.
- Cai plugin Fcitx5 Qt neu chua co.
- Sao luu `launch.sh` truoc khi bo sung `QT_IM_MODULE`, `GTK_IM_MODULE` va `XMODIFIERS`.
- Giu nguyen cac cau hinh Qt, co che phan quyen camera va logic `sg fahasa-camera-viewer` hien co.
- Khong chen lap cac bien Fcitx5 neu da co.

## Go cai dat

```bash
sudo bash uninstall.sh
```

Trinh go cai dat khoi phuc plugin goc va khoi phuc `launch.sh` tu ban sao neu installer da tao ban sao. Cac thu muc backup plugin duoc giu lai de du phong.

## Yeu cau

- FAHASA Camera Viewer tai `/opt/fahasa-camera-viewer`
- FAHASA kem Qt 6.4.2
- Linux x86-64
- Fcitx5 da duoc cai dat va dang chay

## Luu y

- Plugin danh rieng cho Qt 6.4.2.
- Khong thay the Qt he thong.
- Khong sua file desktop entry hoac `/usr/bin/fahasa-camera-viewer`.
