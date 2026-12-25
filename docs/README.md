# Documentation Index — ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`)

Panduan disusun per topik dan per direktori agar mudah dicari dan dirawat:

## Panduan Utama (`docs/`)

| Dokumen | Isi | Cocok Untuk |
|---|---|---|
| [01_hardware_recon_dan_dts.md](01_hardware_recon_dan_dts.md) | Rekognisi hardware dari stock DTB Android 6, revisi PCB SR/SR2/PR, regulator, VADC, LED, LCD hog, multimedia & GPU | Developer DTS / kernel |
| [02_build_kernel_dtb_dan_rootfs.md](02_build_kernel_dtb_dan_rootfs.md) | Build dari source Linux `6.16.12` (`kernel/linux` + patch `0001`–`0012`), DTB, initramfs, rootfs Alpine, mode offline | Builder & CI maintainer |
| [03_instalasi_emmc_dan_rescue.md](03_instalasi_emmc_dan_rescue.md) | Tata letak partisi eMMC, instalasi permanen, mode rescue RAM & rollback | Pengguna awal / rescue |
| [04_penggunaan_ssh_wifi_dan_tuning.md](04_penggunaan_ssh_wifi_dan_tuning.md) | SSH USB/Wi-Fi, `dhcpcd`, Tailscale (`nf_tables`), bypass charging `3.70 V`, `commit=60`, `reboot`/`poweroff` bersih, hook `/etc/local.d/*.start` | Pengguna harian / server 24/7 |
| [05_quirks_known_issues_dan_roadmap_xda.md](05_quirks_known_issues_dan_roadmap_xda.md) | Log perbaikan bug kritis, warning kernel harmless yang tersisa, batasan historis, dan item opsional ke depan | Maintainer / kontributor XDA |
| [06_multimedia_gpu_audio_dan_kamera.md](06_multimedia_gpu_audio_dan_kamera.md) | Perintah uji & konfigurasi live untuk **Venus HW codec**, **`OV5695`**, **`OV13850` 4-lane**, **Audio `WCD9306` (`HPHL`/`HPHR` + `ADC1/2/3`)**, dan **Headless Adreno A305B GPU** | Pengguna multimedia / developer |
| [07_firmware_dan_partisi.md](07_firmware_dan_partisi.md) | Daftar lengkap firmware proprietary (lokasi asal, tujuan di rootfs, fungsi) dan tabel partisi yang **harus dijaga utuh** | Pengguna baru / porting |

## Dokumentasi Per Direktori Repo

| Direktori | README | Fokus |
|---|---|---|
| [`kernel/patches/`](../kernel/patches/README.md) | Katalog Patch `0001`–`0012` | Daftar lengkap patch kernel Linux `6.16.12`, file target, tujuan, dan status verifikasi |
| [`dts/`](../dts/README.md) | Device Tree & Memory Map | Struktur file DTS/dt-bindings, peta `reserved-memory` & CMA, perintah cek `cpp` + `dtc` |
| [`scripts/`](../scripts/README.md) | Referensi Skrip | Fungsi & argumen tiap skrip build, packaging, flash TWRP, dan ekstraksi firmware |
| [`twrp/`](../twrp/README.md) | Smart TWRP ZIP Installer | Mekanisme `update-binary`, fresh install vs `STAGE_UPDATE`, flag `ext4`, dan `BOOT_GUARD` |

## Urutan Baca Singkat

- **Baru pertama kali flash:** [07_firmware_dan_partisi.md](07_firmware_dan_partisi.md) → [twrp/README.md](../twrp/README.md) → [03_instalasi_emmc_dan_rescue.md](03_instalasi_emmc_dan_rescue.md) → [04_penggunaan_ssh_wifi_dan_tuning.md](04_penggunaan_ssh_wifi_dan_tuning.md).
- **Mau pakai kamera/GPU/audio/Venus:** [06_multimedia_gpu_audio_dan_kamera.md](06_multimedia_gpu_audio_dan_kamera.md).
- **Mau build sendiri / kontribusi kernel:** [02_build_kernel_dtb_dan_rootfs.md](02_build_kernel_dtb_dan_rootfs.md) → [dts/README.md](../dts/README.md) → [kernel/patches/README.md](../kernel/patches/README.md) → [scripts/README.md](../scripts/README.md).
