# Scripts Reference (`scripts/`)

Ringkasan seluruh skrip build, packaging, flashing, dan ekstraksi firmware di repositori ini.

| Skrip | Fungsi | Contoh Pemakaian |
|---|---|---|
| `build-all.sh` | Orkestrator build end-to-end: DTB → kernel source (atau offline `.apk`/`--kernel-dir`) → initramfs → rootfs Alpine → `boot-*.img` → Smart TWRP ZIP → `SHA256SUMS.txt`. | `./scripts/build-all.sh --profile prod` |
| `build-kernel.sh` | Menerapkan `kernel/patches/0001..0012*.patch`, menggabungkan `msm8226_defconfig` + `kernel/configs/zb501kl.fragment`, memverifikasi guard simbol Kconfig, lalu compile `zImage` + stripped modules. | `./scripts/build-kernel.sh kernel/linux build/local-kernel` |
| `build-dtb.sh` | Pre-process (`cpp`) dan kompilasi (`dtc`) `dts/qcom-msm8928-asus-zb501kl.dts` → `qcom-msm8928-asus-zb501kl.dtb`. | `./scripts/build-dtb.sh out/` |
| `fetch-packages.py` | Mengunduh paket APK Alpine (`armv7`, termasuk `alsa-utils`, `kmod`, `iptables`, `dropbear`, `dhcpcd`, dll.) dan mengekstrak ke staging rootfs (mendukung cache offline). | Dipanggil otomatis oleh `build-all.sh` |
| `mkbootimg.py` | Membungkus `zImage`+DTB (`zImage-dtb`) dan `initramfs` menjadi Android boot image dengan **`--ramdisk_offset 0x02000000`** (mencegah initramfs tertimpa dekompresi kernel 6.16.12). | Dipanggil otomatis oleh `build-all.sh` |
| `build-twrp-zip.sh` | Mengemas `boot-*.img`, `zb501kl-rootfs-*.tar.gz`, metadata profil, dan [`twrp/update-binary`](../twrp/update-binary) menjadi **Smart TWRP Flashable ZIP** (`zb501kl-pmos-*.zip`). | Dipanggil otomatis oleh `build-all.sh` |
| `flash-smart-zip-over-ssh.sh` | Mengunggah Smart TWRP ZIP ke `/mnt/cache/`, memverifikasi SHA-256 remote, menulis **OpenRecoveryScript** + BCB `boot-recovery`, lalu reboot otomatis ke TWRP untuk flash unattended & kembali ke Linux. | `./scripts/flash-smart-zip-over-ssh.sh root@172.16.42.1 zb501kl-pmos-prod.zip` |
| `flash-via-twrp.sh` | Alternatif helper flash manual melalui `adb` saat perangkat sudah berada di TWRP recovery. | `./scripts/flash-via-twrp.sh out/zb501kl-pmos-prod.zip` |
| `extract-wcnss-firmware.sh` | Mengekstrak file `wcnss.*` bertanda tangan Qualcomm dari backup Android 6 (`/system/etc/firmware/`) agar bisa disalin ke rootfs tanpa meng-commit blob proprietary ke git. | `./scripts/extract-wcnss-firmware.sh /path/to/system/etc/firmware ./wcnss_out` |

## Opsi Penting `build-all.sh`

- `--profile prod|dev` — memilih `config/profile.main.env` (`DEBUG_MODE=0`) atau `config/profile.dev.env` (`DEBUG_MODE=1`, menyertakan `a007-debug-dump`).
- `--offline` — build tanpa akses internet menggunakan cache `build/cache` dan kernel lokal.
- `--kernel-dir <path>` — pakai output kernel hasil `build-kernel.sh`.
- `--kernel-apk <path>` — alternatif memakai `.apk` kernel prebuilt lokal.
- `--no-rootfs` — hanya rebuild DTB + initramfs + `boot-*.img` (lebih cepat saat debug initramfs/kernel).
- `--refresh-index` — paksa unduh ulang `APKINDEX` Alpine.
- `--extra-cmdline "<flags>"` — tambah parameter cmdline kernel (untuk eksperimen `dev`).

## Catatan Keamanan

- Semua skrip shell diuji dengan `sh -n` di gerbang `CI-Sync dev to main`.
- `flash-smart-zip-over-ssh.sh` tidak pernah menyentuh `recovery`, `aboot`, `modem*`, `factory`, `persist`, atau `asuskey*`.
