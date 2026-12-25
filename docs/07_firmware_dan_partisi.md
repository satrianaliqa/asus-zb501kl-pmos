# 07 — Firmware Proprietary & Keamanan Partisi

Repositori ini **tidak menyertakan** binary firmware proprietary Qualcomm. Anda wajib mengekstraknya sendiri dari backup `/system/etc/firmware/` milik unit Android 6 Anda.

## 1. Daftar Firmware & Lokasi Tujuan di Rootfs

| Subsistem | File yang Dibutuhkan | Tujuan di Rootfs Perangkat | Catatan |
|---|---|---|---|
| **Wi-Fi / BT (`WCN3620`)** | `wcnss.mdt`, `wcnss.b00`–`wcnss.b09` | `/lib/firmware/qcom/msm8926/zb501kl/` | Ekstrak mudah dengan [`scripts/extract-wcnss-firmware.sh`](../scripts/extract-wcnss-firmware.sh). Wajib agar Wi-Fi & BT (`hci0`) aktif. |
| **Audio DSP (`QDSP6 ADSP`)** | `adsp.mdt`, `adsp.b00`–`adsp.b12` | `/lib/firmware/qcom/msm8926/zb501kl/` | Wajib agar `remoteproc0` (`adsp`), `WCD9306` audio, dan `qcom-smgr-*` berjalan. |
| **Video Codec (`Venus 1.3.2`)** | `venus.mdt`, `venus.b00`–`venus.b04` | `/lib/firmware/qcom/msm8926/zb501kl/` | Wajib agar `venus_core`/`venus_dec`/`venus_enc` aktif. |
| **Sensor Registry (`ADSP`)** | `sns.reg` | `/lib/firmware/qcom/sensors/sns.reg` | Fallback otomatis dari pesan `sns.reg-asus,zb501kl failed -2` (normal). |
| **GPU (`Adreno A305B`, `0x03000512`)** | `a330_pm4.fw`, `a330_pfp.fw` | `/lib/firmware/qcom/` | **Wajib `a330_*`**, bukan `a300_*` — sesuai `a3xx_catalog.c` (`adreno_is_a305b`). |
| **GPU Fallback (`A300`)** | `a300_pm4.fw`, `a300_pfp.fw` | `/lib/firmware/qcom/` | Opsional jika menggunakan `linux-firmware` standar. |

### Contoh Ekstraksi `wcnss.*`
```bash
./scripts/extract-wcnss-firmware.sh /path/to/android/system/etc/firmware ./wcnss_out
# Salin ./wcnss_out/wcnss.* ke /lib/firmware/qcom/msm8926/zb501kl/ di perangkat
```

*(Salin `adsp.*`, `venus.*`, `sns.reg`, dan `a330_{pm4,pfp}.fw` dengan cara serupa dari `/system/etc/firmware/` ke jalur tujuan di atas. Dropbear bawaan tidak memiliki `sftp-server`, sehingga transfer bisa memakai `cat file | ssh root@172.16.42.1 'cat > /lib/firmware/...'`.)*

---

## 2. Daftar Partisi yang Tidak Boleh Disentuh

Selalu pertahankan backup EDL penuh (`checkpoint_1_edl/`) sebelum bereksperimen.

| Partisi | Keterangan | Status Port |
|---|---|---|
| `recovery` (`mmcblk0p35`) | **TWRP 3.3.1-0** | **JANGAN DITIMPA** |
| `aboot` | Bootloader Qualcomm LK | **JANGAN DITIMPA** |
| `modem*` | Radio & firmware modem | **JANGAN DITIMPA** |
| `factory` (`mmcblk0p13`) | Kalibrasi & MAC pabrik (`wifi.nv`) | **Read-only** saat boot |
| `persist` (`mmcblk0p22`) | Data persisten vendor | **JANGAN DITIMPA** |
| `asuskey*` | Kunci & identitas unit | **JANGAN DITIMPA** |
| `misc` (`mmcblk0p19`) | BCB (`boot-recovery`) | Hanya ditulis/dibersihkan oleh `BOOT_GUARD` & `flash-smart-zip-over-ssh.sh` |
| `boot` (`mmcblk0p34`) | Kernel + DTB + initramfs | Dikelola oleh Smart TWRP ZIP |
| `userdata` (`mmcblk0p40`) | Rootfs Alpine Linux (`ext4`) | Dikelola oleh Smart TWRP ZIP (`-O ^metadata_csum_seed,^orphan_file`) |
