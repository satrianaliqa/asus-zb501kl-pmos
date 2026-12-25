# 05 — Quirks, Bug-Fix Log, Known Issues, dan Roadmap Publikasi GitHub / XDA

Dokumen ini mencatat bug yang **sudah berhasil diperbaiki**, peringatan non-fatal yang tersisa, keterbatasan kernel prebuilt, serta checklist publikasi ke GitHub dan XDA.

## 1. Bug Kritis yang Sudah Diperbaiki (2026-12-23)

| Masalah Awal | Akar Masalah | Solusi | Verifikasi |
|---|---|---|---|
| Badai IRQ `chg-done`/`chg-fast` (~80 Hz, >3.6 juta IRQ dalam 12,5 jam) | `qcom,auto-recharge-threshold-voltage` belum diset di DTS sehingga berosilasi di sekitar float cap `3.70 V` | Tambah `qcom,fast-charge-high-threshold-voltage = <4350000>` & `qcom,auto-recharge-threshold-voltage = <3500000>` | `0` IRQ dalam 10 detik, `STATUS=Discharging` |
| Backlight LCD menyala terang saat boot (PMIC panas `53.6°C`) | `aboot` meninggalkan TLMM `GPIO 5` (`rt,bl-en`) & `GPIO 25` (`lcd reset`) di `out high` | Tambah `gpio-hog` `output-low` di `&tlmm` | `gpio5`/`gpio25` `out low` sejak early boot, `die_temp=41.8°C` |
| Error `wcn36xx: hal_enter_bmps response failed err=1` & TX drop ke `6.5 MBit/s` | Firmware WCN v2.0 tidak kompatibel dengan BMPS power-save `wcn36xx` | Set `WIFI_POWER_SAVE=off` di `/etc/a007.conf`, `/sbin/init`, dan `wifi-connect` | `Power save: off`, `0` error BMPS, TX `19.5 MBit/s`, RX `72.2 MBit/s`, ping `3.47 ms` |
| Tailscale warning `create table: socket: protocol not supported` | `depmod` BusyBox gagal membangun `modules.alias` untuk `.ko.zst` | Pasang `kmod`, jalankan `depmod -a 6.16.12`, muat `nf_tables`/`nft_*` di `/sbin/init` | `modules.alias` `161 KB`, Tailscale `"Health": []` |
| Warning `no such user dhcpcd` / `refusing chroot: dhcpcd: /home/dhcpcd` | User sistem `dhcpcd` & direktori chroot belum ada | `adduser -S -D -H -s /sbin/nologin dhcpcd` + `mkdir -p /home/dhcpcd` (`0:0`, `755`) | `dhcpcd` berjalan privilege-separated tanpa warning |
| `/cpus/cpu@0..3 missing clock-frequency property` | Properti `clock-frequency` belum didefinisikan di DTS | Tambah `clock-frequency = <787200000>` di `&cpu0`–`&cpu3` | Hilang dari `dmesg` |
| Telemetri VADC terbatas | Channel `usb_in`, `vchg_sns`, `vbat_sns`, `batt_therm`, `batt_id`, `xo_therm` belum dideklarasikan | Tambahkan ke `&pm8226_vadc` dengan `qcom,pre-scaling` Linux 6.16 | `usb_in=4.89 V`, `vbat_raw=37297`, `iadc=39` terbaca |
| LED indikator mati total | `qcom,dtest` di `&pm8226_lpg` dan `drive-strength` di `&pm8226_mpps` belum diset | Tambah `qcom,dtest = <1 1> ... <2 1>` + `drive-strength` `5`/`1` | Register PM8226 `a340=0x68`, `a34c=0x05`, `a540=0x6a`, `a54c=0x01`, `b1e2=0x01`, `b6e3=0x01` terverifikasi aktif (*konfirmasi visual fisik disarankan*) |
| `reboot`/`poweroff` BusyBox salah sinyal & unmount `ext4` kotor (`1 orphan inode deleted`) | `trap` lama memetakan `SIGTERM` (`reboot`) ke `poweroff -f` dan mengabaikan `SIGUSR2` (`poweroff`), tanpa `swapoff`/`remount,ro` | Handler `do_shutdown` (`TERM/INT`→reboot, `USR2/PWR`→poweroff, `USR1`→halt) + `swapoff -a` + `remount,ro` | Uji `reboot` tanpa `-f` sukses & boot berikutnya bersih tanpa `orphan inode`/`recovery complete` |
| Keausan eMMC tinggi (`life_time=0x0b 0x0b`, `pre_eol_info=0x01`, `errors_count=0`) | Penulisan journal default 5 detik & `tailscaled.log` di eMMC | Mount `ext4` dengan `commit=60` (`initramfs`, `fstab`, `/sbin/init`) + arahkan `tailscaled.log` ke `/run/tailscaled.log` (symlink `/var/log/tailscaled.log`) | `mount` menunjukkan `rw,noatime,commit=60`, symlink `tmpfs` aktif |
| `resolvconf: signature mismatch: /etc/resolv.conf` | `/etc/resolv.conf` sebelumnya ditulis manual | Jalankan `resolvconf -u` | Zero warning di `/run/boot.log`, `nslookup` normal |
| `ramoops: already initialized` (`error -22`) | Parameter `ramoops.*` di cmdline duplikat dengan node DT `ramoops@1ff00000` | Hapus `ramoops.mem_address`/`ramoops.mem_size` dari cmdline `boot.img` | `ramoops: using 0x300000@0x1ff00000` aktif bersih tanpa `error -22` |

## 2. Peringatan Kernel Non-Fatal Tersisa (`dmesg`)

| Pesan Log | Penyebab | Dampak |
|---|---|---|
| `l20: voltage operation not allowed` | Stock & mainline mengunci `pm8226_l20` tetap pada `3.075 V` sedangkan `usb_hs_phy` meminta `3.05–3.3V` | Tidak ada (USB gadget normal) |
| `l16: voltage operation not allowed` | `pm8226_l16` sengaja dikunci `3.0 V` (sesuai stock, cegah lonjakan `3.3 V` ke PA WCN3620) | Tidak ada (Wi-Fi normal) |
| `l24: unsupportable voltage range: 1800000-1350000uV` | `qcom,iris-vdddig` pada stock & mainline terhubung ke `l24` (`1.3–1.35 V`) | Tidak ada (Wi-Fi stabil) |
| `hw-breakpoint: CPU 0..3 failed to disable vector catch` | Pembatasan akses register debug CP14 oleh TrustZone | Tidak ada |
| `msm_hsusb ... Failed to create device link ...` | Urutan probe `msm_hsusb` vs `remoteproc` | Tidak ada |

## 3. Verdict Batasan Historis (Kernel Prebuilt vs Source `v1.2-prod`)

Pada kernel prebuilt lama, GPU, CPU OPP > `787.2 MHz`, audio, Venus, dan kamera tidak aktif. **Mulai `v1.1`–`v1.2-prod` (kernel source `6.16.12` + patch `0001`–`0012`)**, hampir seluruhnya **sudah selesai dan terverifikasi live**:
- **CPU OPP `300–1401.6 MHz`** — **DONE** (`0001-spmi-regulator-s2-range1-fix.patch`).
- **Bypass charging (`charge_behaviour`) & VADC** — **DONE** (`0002`, `0003`).
- **Venus 1.3.2 HW Video Codec (`H.264`/`VP8`)** — **DONE** (`0004`, `0005`, `0007`).
- **Idle `mdss` & `venus0` GenPD** — **DONE** (`0006`; seluruh 9/9 domain GenPD `off-0` di idle).
- **Kamera Depan `OV5695` (5 MP, 1-lane) & Belakang `OV13850` (13 MP, 4-lane)** — **DONE** (`0008`, `0009`, `0011`, `linux,cma` `96 MiB`).
- **Audio `WCD9306` + `SLIMbus NGD PIO` + `QDSP6`** — **DONE** (`0010`, `pcmC0D0p` speaker/`HPHL`/`HPHR` + `pcmC0D1c` mic `ADC1/2/3`).
- **Headless Adreno A305B GPU (`/dev/dri/renderD128` + `card0`)** — **DONE** (`0012`, `a330_{pm4,pfp}.fw`, `24m VRAM`, `oxili_cx` kembali `off-0`).
- **Tailscale `XT_MARK` & Native `nftables`** — **DONE** (`Health: []`).

**Yang masih opsional / belum diuji:**
- **Integrasi audio userspace (PipeWire / WirePlumber / ALSA UCM2)** dan uji dengar fisik jack 3.5 mm (speaker fisik pada unit pengembang kemungkinan rusak).
- **BMS Fuel Gauge terpadu (`capacity` %)** di `smbb-bif` (data `vbat_sns`/`vph_pwr`/suhu sudah tersedia lewat IIO VADC).
- **Pipeline kamera userspace** (`libcamera`/debayer/AE/AWB otomatis).
- **Modem / SIM (`&modem`):** Firmware bertanda tangan `modem.*`/`mba.*` tidak tersedia di arsip Android 6.
- **MicroSD (`sdhc_2`)** & **pairing Bluetooth (`bluez`)**: node siap, belum diuji fisik.
- **Panel LCD & touchscreen (`dsi`)**: sengaja nonaktif untuk mode headless.

## 4. Ringkasan Pencapaian Multimedia & Power (`v1.2-prod`)

Detail teknis & perintah penggunaan telah dipisah ke dokumen masing-masing agar tidak menumpuk di satu file:
- Katalog patch kernel lengkap (`0001`–`0012`): [kernel/patches/README.md](../kernel/patches/README.md)
- Panduan pakai GPU, Venus, kamera & audio: [06_multimedia_gpu_audio_dan_kamera.md](06_multimedia_gpu_audio_dan_kamera.md)
- Daftar firmware & partisi aman: [07_firmware_dan_partisi.md](07_firmware_dan_partisi.md)
- Detail `reserved-memory` & `linux,cma`: [dts/README.md](../dts/README.md)

## 5. Checklist Publikasi GitHub / XDA

- [x] **Jangan commit** firmware proprietary (`*.fw`, `*.mdt`, `*.b0*`, `WCNSS_*`), maupun kredensial Wi-Fi (`wifi.conf`) — dijaga otomatis oleh `CI-Sync dev to main`.
- [x] Sertakan skrip `scripts/extract-wcnss-firmware.sh` dan dokumentasi ekstraksi firmware lengkap (`07_firmware_dan_partisi.md`).
- [x] Dokumentasi terstruktur per direktori (`docs/`, `kernel/patches/`, `dts/`, `scripts/`, `twrp/`).
- [x] Lisensi (`BSD-3-Clause` untuk DTS, `MIT` untuk skrip/overlay/dokumen).
- [x] Build otomatis GitHub Actions (`dev` & `main`) + Smart TWRP Flashable ZIP (`STAGE_UPDATE` + `BOOT_GUARD`).
