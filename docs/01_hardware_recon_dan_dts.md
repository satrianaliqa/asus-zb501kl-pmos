# 01 — Hardware Recon & Device Tree (`qcom-msm8928-asus-zb501kl.dts`)

Dokumentasi ini merangkum temuan perangkat keras hasil dekompilasi DTB bawaan Android 6 (`stock_dtb0.dts`, `dtb_1.dtb`, `stock_dtb2.dts`) dan penyesuaian ke Device Tree mainline Linux 6.16.12 (`dts/qcom-msm8928-asus-zb501kl.dts`).

## 1. Identitas SoC & Dukungan Multi-Revisi

ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`) memakai **Qualcomm Snapdragon 400 MSM8928** (keluarga `msm8226`, 32-bit ARMv7) dengan PMIC **PM8226**. Dari tiga DTB bawaan, perbedaan revisi PCB hanya terletak pada properti `model` dan `qcom,board-id`:

| Revisi | DTB Bawaan | `qcom,board-id` |
|---|---|---|
| SR | `stock_dtb0.dts` | `<0x08 0x28>` |
| SR2 | `dtb_1.dtb` | `<0x08 0x29>` |
| PR | `stock_dtb2.dts` | `<0x08 0x2a>` |

```dts
qcom,msm-id = <0xc8 0x00 0xe0 0x00 0xc8 0x10001 0xe0 0x10001>;
qcom,board-id = <0x08 0x00 0x08 0x28 0x08 0x29 0x08 0x2a>;
```

## 2. Peta Reserved Memory (`memblock-remove`)

| Node | Alamat | Ukuran | Fungsi |
|---|---|---|---|
| `mpss@8000000` | `0x08000000` | `0x5100000` | Modem (status `disabled`) |
| `mba@d100000` | `0x0d100000` | `0x100000` | Modem Boot Authenticator (`disabled`) |
| `wcnss@d200000` | `0x0d200000` | `0xa00000` (10 MiB) | Wi-Fi/BT Pronto (`no-map`) |
| `adsp@dc00000` | `0x0dc00000` | `0x1900000` | ADSP (`no-map`) |
| `smem@fa00000` | `0x0fa00000` | `0x100000` | Shared Memory (`no-map`) |
| `reserved_smem_tail@fb00000` | `0x0fb00000` | `0x400000` | Sisa lubang SMEM (`no-map`) |
| `ramoops@1ff00000` | `0x1ff00000` | `0x300000` (3 MiB) | `pstore` crash/console log (`record=0x40000`, `console=0x100000`, `pmsg=0x40000`, `ecc=0`) |

## 3. Temuan Krusial saat Bring-up & Bug-Fix Deep-Dive

### A. eMMC gagal terdeteksi (`mmc0: Invalid vdd 0x13`)
- DTB bawaan memakai `pm8226_l17 = 3.1V`, ditolak oleh `sdhci_set_power_noreg` di kernel mainline.
- **Solusi:** Turunkan `pm8226_l17` ke `2950000` µV (2.95V).

### B. Wi-Fi / WCNSS gagal start (`error -5`, timeout, dan hard SoC reset)
1. **Firmware bertanda tangan:** `/firmware/image/wcnss.mdt` (732 B) *unsigned* → TrustZone menolak `-EIO`. Gunakan versi *signed* dari `/system/etc/firmware/` (`wcnss.mdt` = 7132 B, `wcnss.b01` = 6760 B).
2. **Tipe Iris RF:** `ZB501KL` memakai **`qcom,wcn3620`** (single-band 2.4 GHz, **19.2 MHz XO**), bukan `wcn3660a` (48 MHz XO).
3. **`vdd_pronto_pll` (`pm8226_l8`):** `qcom_wcnss_pil` mainline tidak meminta `l8` sehingga dimatikan regulator framework → hard SoC reset saat `WCNSS_DOWNLOAD_NV_REQ`. **Solusi:** `pm8226_l8 { regulator-always-on; }`.
4. **Tegangan PA (`pm8226_l16`):** Diselaraskan ke `3000000` µV (3.0V) sesuai Android 6 — **jangan dinaikkan ke 3.3V**.

### C. Badai IRQ Charger 80 Hz (`chg-done` / `chg-fast`) — Bug Kritis (2026-12-23)
- Sebelumnya, `/proc/interrupts` mencatat **`3,628,175` `chg-done` dan `3,628,178` `chg-fast` dalam 12,5 jam** (~80 IRQ/detik, >6 menit CPU time) karena `qcom,auto-recharge-threshold-voltage` belum diset dan berosilasi ketika `voltage_max` diturunkan ke `3700000` µV.
- **Solusi:** Tambahkan di `&smbb`:
  ```dts
  qcom,fast-charge-high-threshold-voltage = <4350000>;
  qcom,auto-recharge-threshold-voltage = <3500000>; /* tepat pada step 20mV: 3240000 + 13*20000 */
  ```
- **Hasil terverifikasi:** `chg-done = 0`, `chg-fast = 0` selama sampel 10 detik, dan `smbb-bif/status` terkunci bersih di **`Discharging`** pada `voltage_max = 3700000` µV.

### D. Backlight LCD & Reset Panel Dibiarkan Menyala oleh `aboot`
- `aboot` meninggalkan **TLMM GPIO 5** (`rt,bl-en-gpio` IC Richtek `RT4532`) dan **TLMM GPIO 25** (`qcom,platform-reset-gpio`) dalam kondisi `out high`, membuat layar menyala dan PMIC panas (~`53.6°C`).
- **Solusi:** Tambahkan dua `gpio-hog` `output-low` di `&tlmm` (`lcd-bl-en-off-hog` GPIO 5 dan `lcd-reset-off-hog` GPIO 25) agar mati sejak early kernel boot. Hapus kedua hog ini jika kelak mengaktifkan panel DSI.

### E. LED Indikator (`pm8226_lpg` + `pm8226_mpps`)
- Analisis `leds-qcom-lpg.c` dan `pinctrl-spmi-mpp.c` membuktikan dua hal yang kurang pada konfigurasi awal:
  1. `qcom,dtest` belum ditulis di node `&pm8226_lpg`, sehingga `PWM_DTEST_REG` (`0xe2 + line - 1`) tidak pernah diaktifkan.
  2. `drive-strength` pada `mpp4`/`mpp6` belum diset (arus current-sink default rendah).
- Catatan bit-math `qcom,source-sel`: pada `pinctrl-spmi-mpp.c`, `PMIC_MPP_SELECTOR_DTEST_FIRST = 4`, sehingga `qcom,dtest = <2>` menghasilkan `(4+2-1) << 1 = 0x0a` — **cocok persis** dengan `qcom,source-sel = <0x0a>` pada `stock_dtb2.dts` untuk `mpp6` (merah).
- **Perbaikan:**
  - `&pm8226_lpg`: `qcom,dtest = <1 1>, <0 0>, <0 0>, <0 0>, <0 0>, <2 1>;`
  - `led_mpp4_default` (hijau): `drive-strength = <5>;` (~30 mA, sesuai `0x1e` stock)
  - `led_mpp6_default` (merah): `drive-strength = <1>;` (~10 mA)

### F. Ekstensi Telemetri PM8226 VADC (`&pm8226_vadc`)
Menggunakan `vadc_prescale_ratios` resmi Linux 6.16 (`0=1/1, 1=1/3, 2=1/4, 3=1/6, 4=1/20`):
- `channel@0` (`VADC_USBIN`, `qcom,pre-scaling = <1 20>`, `"usb_in"`) → terukur `4.887 V`
- `channel@2` (`VADC_VCHG_SNS`, `qcom,pre-scaling = <1 6>`, `"vchg_sns"`) → `_raw`
- `channel@6` (`VADC_VBAT_SNS`, `qcom,pre-scaling = <1 3>`, `"vbat_sns"`) → `_raw` (`37297` ≈ `3.70 V` relatif ke `vph_pwr`)
- `channel@30` (`VADC_LR_MUX1_BAT_THERM`, `qcom,ratiometric`, `hw-settle-time = <200>`, `"batt_therm"`) → `_raw`
- `channel@31` (`VADC_LR_MUX2_BAT_ID`, `qcom,ratiometric`, `hw-settle-time = <200>`, `"batt_id"`)
- `channel@b2` (`VADC_LR_MUX3_PU2_XO_THERM`, `qcom,ratiometric`, `hw-settle-time = <200>`, `"xo_therm"`) → `_raw`

Penambahan ini mempertahankan penomoran lama `in_voltage7_input` (`vph_pwr`) dan `in_temp8_input` (`die_temp`).

### G. CPU `clock-frequency` & Verifikasi Regulator `l20` / `l24`
- Menambahkan `clock-frequency = <787200000>;` pada `&cpu0`–`&cpu3` (menghilangkan 4 warning boot).
- Verifikasi `stock_dtb2.dts` mengonfirmasi:
  - `8226_l20` memang tetap di `0x2eebb8` (`3075000` µV) pada stock → dibiarkan `3075000`.
  - `qcom,iris-vdddig-supply = <0x4a>` sama dengan `vddrfa` (`pm8226_l24`, `1.3–1.35V`) → dibiarkan sesuai stock.

## 4. Eksperimen GPU Adreno A305 (`&mdss` / `&gpu`) & Pembaruan `v1.2-prod`

### Fase Awal (Kernel Prebuilt Tanpa IOMMU)
Pengujian awal pada kernel prebuilt (`linux-postmarketos-qcom-msm8226`, tanpa `CONFIG_QCOM_IOMMU`) gagal dengan `No memory protection without IOMMU` (`-ENXIO`) sehingga `&mdss` & `&gpu` sempat dinonaktifkan.

### Status Terkini (`v1.2-prod`, Kernel Source `6.16.12` + Patch `0001`–`0012`)
Setelah berpindah ke kompilasi **from-source** ([`kernel/patches/README.md`](../kernel/patches/README.md)), seluruh blok utama berikut sudah aktif dan terverifikasi:
- **`linux,cma` (`96 MiB`, `reusable`, `0x7a000000`)** — dipakai bersama oleh GPU VRAM carveout (`24 MiB`) dan CAMSS 13 MP.
- **CPU `pm8226_s2` (`0001`)** — penuh **`300–1401.6 MHz`** (1.80×) + **6 zona `TSENS`**.
- **Headless Adreno A305B (`&gpu`, `0012`)** — `/dev/dri/renderD128` + `/dev/dri/card0` aktif (`a330_{pm4,pfp}.fw`, `allow_vram_carveout=1`), sementara **`&mdss` tetap nonaktif** (`off-0`).
- **Venus 1.3.2 (`0004`, `0005`, `0007`)** — `venus_region` di `0x0f000000` (`5 MiB`), `venus_iommu` (`ARM_V7S`), `H.264`/`VP8` HW encode/decode.
- **Kamera (`0008`, `0009`, `0011`)** — `&cci` berbagi `cam_mclk0` (`gpio26`, `24 MHz`) untuk `OV5695` 1-lane (5 MP) dan `OV13850` 4-lane (13 MP).
- **Audio (`0010`)** — `cdc_mclk` `9.6 MHz`, `slim_ngd` PIO, `wcd9306` (5 supply), `sound` (`mm1`/`mm2`, `SLIMBUS_0_RX`/`TX`, `AMIC1`/`AMIC2` micbias).

Lihat peta memori lengkap di [dts/README.md](../dts/README.md) dan panduan pemakaian di [06_multimedia_gpu_audio_dan_kamera.md](06_multimedia_gpu_audio_dan_kamera.md).
