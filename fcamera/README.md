# FAHASA Camera Viewer - Fcitx5 / VDKey support (v1.0.3)

Bo cai ho tro nhap lieu Fcitx5 cho FAHASA Camera Viewer dung Qt 6.4.2 tren Linux x86-64.

## Cai dat

Mo Terminal tai thu muc `fahasa-fcitx5` va chay:

```bash
sudo bash install.sh
```

Trinh cai dat se kiem tra he thong, Qt runtime cua FAHASA, Fcitx5 va dependency cua plugin. Neu can cai them goi APT, script se liet ke va hoi xac nhan truoc khi cai. Neu ban tu choi, script dung lai va khong tu y thay doi goi he thong.

Neu can truy tim goi chua thu vien bi thieu, script co the hoi cai `apt-file` va cap nhat co so du lieu APT. Viec cap nhat co so du lieu khong tu dong nang cap cac goi da cai.

Sau khi cai, dong va mo lai FAHASA. VDKey phai duoc cai va them vao danh sach Input Method cua Fcitx5; bo cai nay kiem tra trang thai nhung khong tu dong tai/cai VDKey tu nguon ben ngoai.

## Go cai dat

```bash
sudo bash uninstall.sh
```

Trinh go cai dat khoi phuc plugin goc va `launch.sh` tu ban sao luu neu ban sao luu ton tai. Cac thu muc backup duoc giu lai de du phong.

## Yeu cau

- FAHASA Camera Viewer tai `/opt/fahasa-camera-viewer`
- FAHASA kem Qt 6.4.2 trong `lib/qt6`
- Linux x86-64, APT (Ubuntu/Kubuntu/Linux Mint/Debian-based)
- Fcitx5; VDKey duoc cai va cau hinh rieng

## An toan va gioi han

- Khong thay the Qt runtime cua FAHASA bang Qt he thong.
- Chi goi y/cai cac goi dependency khi nguoi dung xac nhan.
- Neu khong xac dinh duoc goi chua SONAME bi thieu, script dung lai thay vi doan ten goi.
- Sao luu launcher truoc khi them cac bien `QT_IM_MODULE`, `GTK_IM_MODULE`, `XMODIFIERS`; giu nguyen co che `sg fahasa-camera-viewer`.
