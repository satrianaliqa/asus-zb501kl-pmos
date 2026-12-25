## Status Verifikasi Terbaru (2026-12-25, `dev` `86f95d6`)

- **§1 GPU Adreno A305B (`/dev/dri`):** **FIXED & VERIFIED (`86f95d6`)** — `0012-drm-msm-headless-adreno.patch` mendaftarkan dummy headless DRM master `"msm"` saat `&mdss` nonaktif. `/dev/dri/card0` & `/dev/dri/renderD128` aktif (`DRM 1.12.0`, `qcom/a330_pm4.fw` + `qcom/a330_pfp.fw`, `24m VRAM` dari pool CMA 96 MiB, `rptr: 18 == wptr: 18`). Setelah close, `fdb00000.gpu` masuk `suspended` dan `oxili_cx` kembali **`off-0`** (bersama `mdss` dan `venus0`). *(Panel/framebuffer `/dev/fb*` sengaja tetap nonaktif karena LCD fisik rusak.)*
- **§2 Audio (`/dev/snd`):** **FIXED & VERIFIED (`672b0c8`)** — `pcmC0D0p` (playback speaker & headphone `HPHL`/`HPHR` dengan `BUCK`+`NCP`+`RX_BIAS`) dan `pcmC0D1c` (capture mic `ADC1/2/3 -> DEC1 -> SLIM TX1`, RMS `ADC1=32.47`, `ADC3=78.06`). *(Speaker fisik dihentikan karena diduga rusak; integrasi PipeWire/WirePlumber userspace ditahan atas permintaan user.)*
- **§3 Kamera & Venus (`/dev/video*`):** **FIXED & VERIFIED (`58a1011`, `fc596ff`, `150b3d0`)** — `OV5695` 5 MP, `OV13850` 13 MP 4-lane CSI-2 (`4224x3136`, juga lolos 4/4 buffer `<<<<` bersamaan dengan VRAM GPU 24 MiB di `86f95d6`), dan `Venus` HW codec (`/dev/video3..4`, VP8/H.264 HW encode).
- **§4 Wi-Fi `wcn36xx` BMPS:** **FIXED & VERIFIED** — `Power save: off` aktif sejak boot; **0 error BMPS** di `dmesg`.
- **§5 Warning boot minor:** Non-blocking (`hw-breakpoint`, `msm_hsusb` device-link, `adsp.mdt` `-2` saat `t=2.1s` sebelum rootfs di-mount lalu sukses `Booting` di `t=27.6s`).

---

# Bug Report: ASUS A007 (`zb501kl`) — `/dev/dri`, Audio (`/dev/snd`), Video (`/dev/video*`), Wi-Fi `wcn36xx` BMPS & Warning Kernel

**Tanggal:** 2026-12-23  
**Device:** `asus-zb501kl` (ASUS ZenFone Live A007, MSM8928 / PM8226)  
**Kernel:** `6.16.12` (`#5-postmarketos-qcom-msm8226 SMP PREEMPT Thu Nov 5 22:26:00 UTC armv7l`)  
**OS:** Alpine Linux v3.25 (`edge`)  
**Status source code:** Tidak diubah (*read-only diagnosis*).

---

## 1. GPU / Display DRM (`/dev/dri`) & Framebuffer (`/dev/fb*`) Tidak Ada

### Gejala
- `/dev/dri` tidak ada (`NONE`).
- `/dev/fb*` tidak ada (`NONE`).
- Tidak tersedia render node (`/dev/dri/renderD*`) maupun output DRM/KMS.

### Dampak
- Akselerasi GPU hardware (`freedreno` / Mesa) tidak bisa digunakan.
- Wayland/Sway dan aplikasi GUI (Firefox ESR, Thunar, dll.) hanya bisa berjalan secara headless dengan software rendering (`WLR_BACKENDS=headless`, `WLR_RENDERER=pixman`, `LIBGL_ALWAYS_SOFTWARE=1`).

### Dugaan Arah Perbaikan untuk Maintainer
1. Periksa node `mdss` / `mdp5` / `gpu` (`a3xx`) dan status `status = "okay"` serta firmware/clock di DTS untuk `qcom-msm8928-asus-zb501kl`.
2. Verifikasi apakah driver kernel `msm` / DRM dan firmware GPU (`a300`/`a330`/`a305` sesuai SKU MSM8928) sudah terpasang dan di-load.

---

## 2. Audio (`/dev/snd`) Tidak Terdeteksi (Hanya `timer`)

### Gejala
- Isi `/dev/snd` hanya:
  ```text
  timer
  ```
- Tidak ada node PCM playback/capture, control, maupun sound card ALSA yang terdaftar.

### Dampak
- Speaker dan mikrofon tidak berfungsi.
- PipeWire / WirePlumber / `pipewire-pulse` tetap bisa jalan di userspace, tetapi hanya sebagai dummy/null sink tanpa output suara fisik.

### Dugaan Arah Perbaikan untuk Maintainer
1. Periksa node `sound` / `lpass` / `wcd9xxx` / `apr` di DTS serta ketersediaan driver ASoC QCOM MSM8926/8928/8226 di kernel `6.16.12`.
2. Pastikan firmware audio DSP (`adsp` / `mba` / `modem`) dan remoteproc terkait berjalan normal.

---

## 3. Kamera & Hardware Video Decoder (`/dev/video*`) Tidak Ada

### Gejala
- `/dev/video*` tidak ada (`NONE`).

### Dampak
- Kamera maupun hardware video decode/encode (`venus`) tidak tersedia.
- Pemutaran video di Firefox ESR seluruhnya menggunakan CPU (software decoding).

*(Catatan hardware: arsitektur Snapdragon 400 / MSM8928 juga tidak memiliki hardware decoder VP9/AV1.)*

---

## 4. Wi-Fi (`wcn36xx`) Error BMPS Berulang & TX Bitrate Drop

### Gejala
Pada `dmesg`, driver `wcn36xx` menampilkan error berulang terkait *Beacon Mode Power Save* (BMPS):

```text
[   11.675980] wcn36xx: firmware WLAN version 'WCN v2.0 RadioPhy vUnknown with 19.2MHz XO' and CRM version 'CNSS-PR-1-4-1-c3-118-88773-1'
[   11.676070] wcn36xx: firmware API 1.5.1.2, 12 stations, 2 bssids
[ 1116.630062] wcn36xx: ERROR hal_enter_bmps response failed err=1
[ 1116.630188] wcn36xx: ERROR Can not enter BMPS!
[ 1638.495388] wcn36xx: ERROR hal_enter_bmps response failed err=1
[ 1638.495463] wcn36xx: ERROR Can not enter BMPS!
[11309.584999] wcn36xx: ERROR hal_enter_bmps response failed err=1
[11309.585061] wcn36xx: ERROR Can not enter BMPS!
[12879.834242] wcn36xx: ERROR hal_enter_bmps response failed err=1
[12879.834303] wcn36xx: ERROR Can not enter BMPS!
[14447.334623] wcn36xx: ERROR hal_enter_bmps response failed err=1
[14447.334686] wcn36xx: ERROR Can not enter BMPS!
```

Pengukuran `iw dev wlan0 link` saat terhubung ke `Arrasta_LT2` (2462 MHz):
- **Signal:** `-75 dBm`
- **RX bitrate:** `58.5 MBit/s` (MCS 6)
- **TX bitrate:** **`6.5 MBit/s` (MCS 0)**

### Dampak
- Latensi dan upload/TX melambat (kecepatan download `apk` terpantau ~317 kbps).
- Koneksi Tailscale (UDP) sempat mengalami timeout sementara akses LAN langsung (`192.168.11.115`) masih merespons (32–114 ms, 0% packet loss).

### Dugaan Arah Perbaikan untuk Maintainer
1. Coba nonaktifkan power save Wi-Fi (`iw dev wlan0 set power_save off`) sebagai workaround atau cek kompatibilitas firmware WCN v2.0 dengan `wcn36xx` BMPS di kernel `6.16.12`.
2. Periksa juga pesan `RadioPhy vUnknown` pada log firmware WLAN.

---

## 5. Warning / Error Lain di `dmesg`

```text
[    0.002441] /cpus/cpu@0 missing clock-frequency property
[    0.002480] /cpus/cpu@1 missing clock-frequency property
[    0.002511] /cpus/cpu@2 missing clock-frequency property
[    0.002542] /cpus/cpu@3 missing clock-frequency property
[    0.041691] hw-breakpoint: CPU 0 failed to disable vector catch
[    1.420884] msm_hsusb f9a55000.usb: Failed to create device link (0x180) with supplier remoteproc:smd-edge:rpm-requests:clock-controller for /soc/usb@f9a55000/ulpi/phy
[    1.422408] msm_hsusb f9a55000.usb: Failed to create device link (0x180) with supplier remoteproc for /soc/usb@f9a55000/ulpi/phy
[    1.462570] msm_hsusb f9a55000.usb: Failed to create device link (0x180) with supplier remoteproc:smd-edge:rpm-requests:clock-controller for /soc/usb@f9a55000/ulpi/phy
```

- **`/cpus/cpu@0..3 missing clock-frequency property`:** properti `clock-frequency` belum didefinisikan di node CPU pada DTS.
- **`msm_hsusb f9a55000.usb`:** gagal membuat device link ke supplier `remoteproc` / `rpm-requests:clock-controller` untuk ULPI PHY (USB networking `usb0` sendiri tetap aktif).
- **`hw-breakpoint: CPU 0 failed to disable vector catch`:** warning inisialisasi debug register CPU 0.

---

## 6. Status Hardware / Interface Lain yang Terdeteksi

- **Bluetooth:** `hci0` terdeteksi di `/sys/class/bluetooth`.
- **Network:** `lo`, `tailscale0`, `usb0`, `wlan0`.
- **Power supply:** `smbb-bif`, `smbb-dcin`, `smbb-usbin`.
- **LEDs (sysfs):** `green:indicator`, `red:indicator`, `mmc0::`, `mmc1::`.

---

## 7. Catatan Tambahan Lingkungan (Non-Kernel Bug)
- Saat `startx` headless (Sway `960x540@60Hz` `pixman` + `wayvnc` + PipeWire + Firefox ESR), RAM terpakai ~319 MB / 1964 MB (`swap: 0 MB`). Saat `stopx`, RAM kembali ke ~81 MB (`available: 1822 MB`), tanpa proses GUI tersisa.
- Baseline idle tanpa GUI: ~66 MB RAM.
