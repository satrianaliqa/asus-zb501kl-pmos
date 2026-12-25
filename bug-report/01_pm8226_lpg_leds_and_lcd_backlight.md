## Status Verifikasi Terbaru (2026-12-25, `dev` `86f95d6`)

- **§1 LED (`green:indicator` & `red:indicator`):** **FIXED & VERIFIED** — terdaftar dan aktif (`green=32/511`, `red=0/511`, trigger charging/mmc/rfkill/heartbeat tersedia).
- **§2 LCD Backlight & Reset:** **FIXED & VERIFIED** — DT hog menjaga `gpio5` dan `gpio25` `out low` sejak awal boot; `mdss_gdsc` collapsed (`off-0`).
- **§3 Tailscale `nf_tables`:** **FIXED & VERIFIED** — `nf_tables` + `xt_mark` + `TS_DEBUG_FIREWALL_MODE=nftables` → `Health: []`.
- **§4 CPU OPP `1.4 GHz`:** **FIXED & VERIFIED** — `300000 .. 1401600 kHz` aktif (`0001-spmi-regulator-s2-range1-fix.patch`), default kernel `powersave`, preferensi user `performance` saat AC/USB.

---

# Bug Report: ASUS A007 (`zb501kl`) — LED Indikator PM8226 LPG & LCD Backlight

**Tanggal:** 2026-12-22  
**Device:** `asus-zb501kl` (ASUS ZenFone Live A007, MSM8928 / PM8226)  
**Kernel:** `6.16.12` (`linux-postmarketos-qcom-msm8226-6.16.12-r4`)  
**Status source code:** Tidak diubah (*read-only diagnosis*).

---

## 1. LED Indikator (`green:indicator` & `red:indicator`) Mati Total

### Gejala
- Kedua node sysfs terdaftar tanpa error di `dmesg`:
  - `/sys/class/leds/green:indicator` (`max_brightness=511`, trigger `[none]`)
  - `/sys/class/leds/red:indicator` (`max_brightness=511`, trigger `[none]`)
- Pengujian menulis `brightness=32` dan `brightness=255` (termasuk siklus hijau 2 detik → merah 2 detik → keduanya `255`) **tidak menyalakan LED fisik sama sekali**.

### Perbandingan `stock_dtb2.dts` vs `qcom-msm8928-asus-zb501kl.dts`

| Properti | `stock_dtb2.dts` (Android 6) | `qcom-msm8928-asus-zb501kl.dts` (Mainline) |
| --- | --- | --- |
| **Green (`mpp4`, `qcom,leds@a300`)** | | |
| PWM channel | `qcom,pwm-channel = <0x00>` | `led@1` (`reg = <1>`) |
| Source / DTEST | `qcom,source-sel = <0x08>` (`dtest1`) | `qcom,dtest = <1>` |
| Mode / Current | `qcom,mode-ctrl = <0x60>`, `qcom,current-setting = <0x1e>` (30 mA), `qcom,max-current = <0x28>` | `function = "sink"`, `output-low` (tidak ada konfigurasi sink current eksplisit) |
| **Red (`mpp6`, `qcom,leds@a500`)** | | |
| PWM channel | `qcom,pwm-channel = <0x05>` | `led@6` (`reg = <6>`) |
| Source / DTEST | **`qcom,source-sel = <0x0a>` (`dtest3`)** | **`qcom,dtest = <2>` (`dtest2`)** |
| Mode / Current | `qcom,mode-ctrl = <0x60>`, `qcom,current-setting = <0x05>` (5 mA), `qcom,max-current = <0x28>` | `function = "sink"`, `output-low` (tidak ada konfigurasi sink current eksplisit) |

### Referensi Baris
- Mainline DTS: `dts/qcom-msm8928-asus-zb501kl.dts` baris 129–163
- Stock DTS: `dts/stock_dtb2.dts` baris 5177–5231

### Dugaan Arah Perbaikan untuk Maintainer
1. Periksa `led_mpp6_default` (`mpp6` / red): di `stock_dtb2.dts` tertulis `qcom,source-sel = <0x0a>` (`dtest3`), bukan `dtest2`.
2. Periksa konfigurasi pinctrl `pinctrl-spmi-mpp` + `leds-qcom-lpg` pada PM8226 di kernel `6.16.12` (routing `qcom,dtest`, `output-low` vs `output-enable`, dan level arus current-sink).
3. Verifikasi apakah `reg` pada `led@1`/`led@6` sudah sesuai indeks channel LPG di `pm8226_lpg`.

---

## 2. LCD Backlight & Panel Reset Dibiarkan Hidup oleh Bootloader (`aboot`)

### Gejala
- Meskipun `/sys/class/backlight/` kosong, `/sys/class/drm/` tidak memiliki panel aktif, dan GenPD `mdss` berada di status `off-0`, **backlight LCD tetap menyala terang** setelah boot dan membuat perangkat panas.
- Pemeriksaan `/sys/kernel/debug/gpio` sebelum workaround menunjukkan:
  - `gpio5   : out high func0 2mA no pull`
  - `gpio25  : out high func0 8mA no pull`

### Pemetaan dari `stock_dtb2.dts`
- **TLMM GPIO 5** (`rt,bl-en-gpio = <0x08 0x05 0x00>`, node `rt@22` / `compatible = "rt,4532"`, baris 6135–6139) → pin enable IC backlight Richtek `RT4532`.
- **TLMM GPIO 25** (`qcom,platform-reset-gpio = <0x08 0x19 0x00>`, baris 2816) → pin reset panel LCD.
- Touchscreen `gt915l@14` (`goodix,gt9xx`, baris 6201–6209): GPIO 16 (`rst-gpio`) dan GPIO 17 (`irq-gpio`) terpantau sudah `out low`.

### Workaround Sementara (Userspace, Tanpa Reflash)
Mengeset keduanya ke `low` lewat `/sys/class/gpio/` (`512 + 5 = 517` dan `512 + 25 = 537`) melalui hook `/etc/local.d/lcd-off.start`:
- Layar LCD langsung mati total.
- Suhu `die` PMIC (`in_temp8_input`) turun dari **`53.6°C` (`53610`)** menjadi **`46.9°C` (`46945`)**.
- `cpu0`: `55°C` → `53°C`, `cpu1`: `52°C` → `50°C`.

### Saran untuk Maintainer
- Tambahkan pengaturan default-low (hog/regulator/driver) untuk TLMM **GPIO 5** (`rt,bl-en-gpio`) dan **GPIO 25** (`panel reset`) di DTS atau initramfs agar backlight mati lebih awal sebelum userspace `/etc/local.d/` berjalan (terutama penting untuk unit headless / layar rusak).

---

## 3. Catatan Tambahan (Minor / Terverifikasi Jalan)
- **Charger voltage cap (`qcom,pm8226-charger`):** `/sys/class/power_supply/smbb-bif/voltage_max` bersifat writable dan menerima `3750000` (3.75 V); `in_voltage7_input` (`vph`) langsung stabil di kisaran ~3.75–3.80 V.
- **Tailscale (`1.106.7`):** berjalan normal menggunakan modul `tun` (`CONFIG_TUN=m`) untuk koneksi SSH IPv4 point-to-point, namun menampilkan health warning non-fatal: `create table: get table: get tables: socket: protocol not supported` karena `nf_tables` tidak aktif di kernel prebuilt.

---

## 4. Feature Request: CPU OPP Table MSM8928 (`787.2 MHz` → `1.2–1.4 GHz`)
- **Kondisi saat ini:** `cpufreq` di kernel `6.16.12` (`linux-postmarketos-qcom-msm8226`) hanya menyediakan OPP sampai `787200 kHz` (`300 / 384 / 600 / 787.2 MHz`).
- **Catatan hardware:** Qualcomm Snapdragon 400 **MSM8928** (4× ARM Cortex-A7) memiliki clock maksimal pabrik ~1.2–1.4 GHz.
- **Permintaan untuk maintainer:** Tambahkan/aktifkan OPP table penuh untuk bin MSM8928 jika aman secara termal & regulator (`s2`/`vdd_apc`), sehingga userspace bisa memakai `schedutil`/`powersave` saat mode baterai dan `performance` penuh saat daya eksternal terhubung.
