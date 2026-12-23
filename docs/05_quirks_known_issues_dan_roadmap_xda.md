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

## 3. Verdict Batasan Kernel Prebuilt (`linux-postmarketos-qcom-msm8226`)

- **GPU Adreno A305 (`/dev/dri`):** Tidak bisa diaktifkan dengan aman di kernel prebuilt karena `# CONFIG_MSM_IOMMU`, `# CONFIG_QCOM_IOMMU`, `# CONFIG_ARM_SMMU` mati. `a3xx_gpu_init` gagal dengan `No memory protection without IOMMU` (`-6`) dan menahan `oxili_cx=on` saat idle. Membutuhkan kernel custom dengan IOMMU (atau pengujian parameter `msm.allow_vram_carveout=1`).
- **CPU OPP > `787.2 MHz` (`1.2–1.4 GHz`):** `# CONFIG_QCOM_CPR` dan `# CONFIG_ARM_QCOM_CPUFREQ_NVMEM` mati, serta scaling tegangan `pm8226_s2` belum dihubungkan. Menaikkan frekuensi tanpa CPR/scaling tegangan tidak aman.
- **Audio (`WCD9306`), Video (`venus`), BMS Fuel Gauge (`capacity` %):** Memerlukan kompilasi kernel custom / porting driver (`CONFIG_SND_SOC_QCOM` & `CONFIG_VIDEO_QCOM_VENUS` mati; driver `qpnp-bms` belum ada di mainline).
- **Modem / SIM (`&modem`):** Firmware bertanda tangan `modem.*`/`mba.*` tidak tersedia di `/system/etc/firmware/`.
- **Bluetooth (`hci0`) & MicroSD (`sdhc_2`):** Interface siap; pairing (`bluez`) dan kartu MicroSD fisik belum diuji.

## 4. Roadmap Pengembangan Multimedia & Power (`dev`)

Target lanjutan pada branch `dev` (**rilis stabil `v1.1-prod` di `main` / `latest-prod` tetap dibekukan & tidak disentuh**):

1. **[In Progress] HW Video Encoder/Decoder (`Venus` → `/dev/video*` M2M):**
   - Tambah `qcom,msm8226-venus` (`msm8226_res`, HFI v1, `max_load = 352800`, `160 MHz` max dari `stock_dtb2.dts`) di `drivers/media/platform/qcom/venus/core.c`.
   - Aktifkan `CONFIG_QCOM_IOMMU=y` (`qcom,msm-iommu-v1`) menggantikan `CONFIG_MSM_IOMMU=y` (APQ8064).
   - Wire `venus_iommu@fdc84000` (`venus_ns` `0xfdc8c000`, `qcom,ctx-asid = <0>`) + `venus@fdc00000` (`venus_region@f500000`, `qcom/msm8926/zb501kl/venus.mdt`) di DTS.
   - Verifikasi `v4l2-ctl --list-devices` & uji encode/decode HW via `ffmpeg` (plus fallback software `ffmpeg`/`x264`).
2. **[Planned — setelah #1 & #4] Kamera Depan (`OV5695`, 5 MP → `/dev/video*`):**
   - Cek kompatibilitas `CAMSS_8x16` di `drivers/media/platform/qcom/camss/camss.c` untuk MSM8226 (`VFE40` `0xfda10000`, `ISPIF` `0xfda0a000`, `CSID1` `0xfda08400`, `CSIPHY1` `0xfda0b000`).
   - Wire `camss` + `cci` + `ov5695@6c` (MCLK GPIO `26`, reset GPIO `37`, `cam_vdig=1.2V`, `cam_vio=1.8V`, `cam_vana=2.85V`, lane mask `0x03`) di DTS.
   - Driver `drivers/media/i2c/ov5695.c` sudah ada di Linux 6.16; uji capture via `media-ctl` + `v4l2-ctl`.
3. **[Planned — setelah #1 & #4] Kamera Belakang (`OV13850`, 13 MP) & Audio Internal (`WCD9306` Tapan):**
   - Port/adaptasi driver `ov13850.c` (slave `0x20`, ID `0xd850`, reset GPIO `28`, CSIPHY0/CSID0, actuator `0x18`, EEPROM `0x13`) dari downstream atau adaptasi `ov13858.c`.
   - Port driver ASoC `wcd9306` (Tapan) + machine driver `msm8226-tapan` (`slim@fe12f000`, reset GPIO `72`, MCLK `pm8226` GPIO 1, SPKR VDD `pm8226` GPIO 2, `apr_audio_svc` + `q6afe`/`q6asm`/`q6adm`). Fallback langsung: `snd-usb-audio` (USB Audio Class).
   - Lengkapi skrip ekstraksi firmware signed untuk `adsp.*`, `venus.*`, dan `sns.reg` (jangan commit binary proprietary ke git).
4. **[In Progress] Idle Power Win — Gate `mdss` & evaluasi `venus0` GenPD:**
   - Investigasi kenapa 8 clock `mdss_*` (`mdss_mdp_clk=200MHz`, `mdss_mdp_lut_clk=200MHz`, `mdss_axi_clk=100MHz`, `mdss_ahb_clk=80MHz`, `mdss_vsync_clk`, `mdss_esc0_clk`, `mdss_byte0_clk`, `mdss_pclk0_clk`) & `mdss` GenPD tetap `on` (karena `mmcc-msm8974` menunggu `rpmcc` sehingga deferred probe melewati `clk_disable_unused` & `genpd_power_off_unused`).
   - Matikan 8 clock `mdss_*` & collapse `mdss_gdsc` (`0x2304`) hanya saat `qcom,mdss` disabled (headless) sebelum `qcom_cc_really_probe()`.
   - Evaluasi `venus0_gdsc` (`.pwrsts = PWRSTS_ON` upstream — tidak mendukung collapse power di driver mainline; tetap dikelola runtime PM reset oleh driver Venus).

## 5. Checklist Publikasi GitHub / XDA

- [ ] **Jangan commit** firmware proprietary (`firmware/signed_wcnss/*`, `WCNSS_*`), maupun kredensial Wi-Fi (`/etc/wifi.conf`).
- [ ] Sertakan skrip `scripts/extract-wcnss-firmware.sh` untuk mengambil firmware *signed* dari `/system/etc/firmware/` perangkat pengguna.
- [ ] Pisahkan `device-asus-zb501kl` (`APKBUILD`, `deviceinfo` dengan `ramdisk_offset="0x02000000"`, `modules-initfs`, `kernel-cmdline.conf`) dan patch DTS.
- [ ] Tambahkan `LICENSE` (`BSD-3-Clause` untuk DTS, `MIT`/`GPL-2.0` untuk skrip).
