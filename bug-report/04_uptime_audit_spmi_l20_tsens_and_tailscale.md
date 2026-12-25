# Bug Report / Audit Uptime: ASUS A007 (`zb501kl`) — Temuan Non-Venus (SPMI, L20, TSENS IRQ, Tailscale & Termal)

**Tanggal:** 2026-12-25  
**Device:** `asus-zb501kl` (ASUS ZenFone Live A007, MSM8928 / PM8226)  
**Compatible:** `asus,zb501kl`, `qcom,msm8926`, `qcom,msm8226`  
**OS:** Alpine Linux v3.25 (`armv7l`, headless)  
**Kernel:** `Linux asus-zb501kl 6.16.12-g57a693c8bfc6-dirty #1 SMP PREEMPT Wed Dec 23 13:33:20 UTC 2026 armv7l Linux` (commit `059637c`)  
**Uptime saat audit:** `1 hari, 12 jam, 27 menit` (`load average: 0.00, 0.00, 0.00`)  
**Prioritas:** **Rendah / Dikerjakan TERAKHIR** (setelah Venus `#1` rampung dan kamera depan/belakang `#2` & `#3` selesai).  
**Status source code:** Belum diubah (*read-only audit*).

---

## Ringkasan Kesehatan Sistem

Secara umum sistem sangat stabil selama uptime >36 jam:

- **Memori:** `58.1 MiB / 1.9 GiB` terpakai (`1.8 GiB` available), swap `0` terpakai (`zram0` 1 GiB + `mmcblk0p39` 3.9 GiB).
- **Disk `/`:** `1.2G / 9.8G` (12%).
- **Pstore / ramoops:** `/sys/fs/pstore/` kosong (zero panic/oops/crash).
- **Level error kernel (di luar Venus):** `kern_err=0`, `kern_warn=0`.
- **Daya / charger:** `smbb-bif` `status=Charging`, `health=Good`, `present=1`, `charge_behaviour=[auto] inhibit-charge`.
- **Power domains (sebelum modprobe Venus):** Seluruh 10 genpd `off-0` (termasuk `mdss` dan `venus0`).
- **Jaringan:** `usb0` `172.16.42.1`, `wlan0` `192.168.11.113`, `tailscale0` `100.87.176.123`.

---

## Daftar Temuan Non-Venus (Untuk Ditindaklanjuti Terakhir)

### 1. Sapuan SPMI `transaction denied (0x5)` saat boot (`t=26.28s–31.09s`)

- **Gejala di `dmesg`:**
  ```text
  [   26.288136] spmi spmi-0: pmic_arb_wait_for_done: 0x0 0x0: transaction denied (0x5)
  ...
  [   28.102832] qcom_sns_reg.qcom-sns-reg qcom_common.sns-reg.0: Direct firmware load for qcom/sensors/sns.reg-asus,zb501kl failed with error -2
  [   28.119140] qcom_sns_reg.qcom-sns-reg qcom_common.sns-reg.0: firmware loaded, error above can be ignored.
  ...
  [   31.096032] spmi spmi-0: pmic_arb_wait_for_done: 0x1 0xff: transaction denied (0x5)
  ```
- **Dampak:** Tidak berulang selama runtime (`t > 31.1s` bersih). Hanya mengotori ring buffer `dmesg` saat boot.
- **Rencana investigasi & perbaikan:**
  - Cari skrip boot / layanan / driver yang membaca rentang alamat SPMI `0x0:0x00..0x1:0xff` pada `t=26s–31s` (mis. `regmap` debugfs dump atau probe sensor/userspace).
  - Hentikan pembacaan sapuan alamat PMIC yang tidak dimiliki APSS (ditolak PMIC Arbiter dengan status `0x5`).

---

### 2. `l20: voltage operation not allowed` saat event USB

- **Gejala di `dmesg`:**
  ```text
  [    6.493153] l20: voltage operation not allowed
  [10099.509940] l20: voltage operation not allowed
  [78453.814877] l20: voltage operation not allowed
  [79139.944729] l20: voltage operation not allowed
  [79140.034488] l20: voltage operation not allowed
  [79149.834394] l20: voltage operation not allowed
  ```
- **Korelasi:** Muncul saat USB gadget bind (`t=6.49s`) dan bertepatan dengan event colok/cabut USB (`usb-valid=10`, `chg-gone=8` di `/proc/interrupts`).
- **Akar masalah:** Pada `dts/qcom-msm8928-asus-zb501kl.dts`, `pm8226_l20` (`v3p3-supply` untuk `&usb_hs_phy`) dikunci fixed `3075000–3075000` (`min == max`), sementara driver PHY USB mencoba memanggil `regulator_set_voltage()`.
- **Dampak:** Minor / tidak memutus koneksi USB, hanya menghasilkan warning log.
- **Rencana investigasi & perbaikan:**
  - Cek range tegangan yang diminta driver `phy-msm-usb` / `usb_hs_phy` di mainline Linux 6.16.
  - Pertimbangkan melonggarkan rentang `pm8226_l20` sesuai datasheet & `stock_dtb2.dts` (mis. `3075000–3300000` bila aman) atau pastikan driver hanya memakai fixed voltage tanpa error log.

---

### 3. Jumlah Interrupt Tinggi pada `fc4a9000.thermal-sensor` (IRQ 55)

- **Bukti di `/proc/interrupts`:**
  ```text
  55:    3713417          0          0          0 GIC-0 216 Level     fc4a9000.thermal-sensor
  ```
  - Selama 1d12h27m tercatat `3.713.417` interrupt (~28 IRQ/detik rata-rata kumulatif).
  - Namun pengukuran langsung saat idle (selang 2 detik): `delta_2s=0` (`0 IRQ/s`).
- **Dampak:** Tidak storming saat idle saat ini, tetapi patut diselidiki pemicunya (mis. saat suhu berada dekat threshold, atau saat governor `performance` / beban tinggi).
- **Rencana investigasi & perbaikan:**
  - Pantau `delta` IRQ 55 saat idle vs beban CPU vs suhu >55°C.
  - Cek konfigurasi polling & trip point `tsens` di DTS (`polling-delay-passive`, `polling-delay`, hysterisis) dan driver `qcom-tsens`.

---

### 4. Suhu Idle Agak Hangat (`58–60°C` di `cpu0-thermal`)

- **Bukti:**
  - `scaling_governor = performance`, `scaling_cur_freq = 1401600` (1.40 GHz terkunci terus).
  - Suhu saat audit (idle, USB tercolok):
    - `cpu0-thermal`: `58–60°C`
    - `tsens1-thermal`: `57°C`
    - `tsens0-thermal`: `54–55°C`
    - `tsens4-thermal`: `52°C`
    - `cpu1-thermal`: `51°C`
    - `tsens3-thermal`: `50°C`
- **Catatan:** Ini sesuai konfigurasi preferensi user di perangkat (governor `performance` saat on AC/USB, default kernel `powersave` jika unconfigured). Tidak perlu diubah di kernel tanpa izin user; dicatat sebagai referensi perbandingan suhu.

---

### 5. Gangguan Jaringan Sementara di `tailscaled.log` (Pulih Otomatis)

- **Bukti di `/run/tailscaled.log` (`2026-12-25 00:52–00:54 UTC`):**
  - `PollNetMap` / `control: lite map update error` (`context canceled`, `connection reset by peer` ke `192.200.0.107:443`).
  - `logtail` gagal dial IPv6 (`[2606:b740:1:20::103]:443: connect: network is unreachable`).
  - `health(warnable=no-derp-connection)` ke relay `Mumbai` sempat error pada `00:53:34`, lalu pulih `ok` pada `00:53:45`.
- **Dampak:** Gangguan koneksi ISP/router sesaat; Tailscale pulih otomatis tanpa intervensi.
- **Catatan opsional:** Cek konfigurasi IPv6 di Wi-Fi lokal atau opsi `--no-logs-no-support` bila log `logtail` dianggap terlalu berisik.

---

### 6. Catatan Tambahan Minor (Non-Bug)

- **Perubahan IP DHCP Wi-Fi:** `wlan0` saat audit berada di `192.168.11.113` (sebelumnya `192.168.11.115`). Disarankan reservasi DHCP di router atau tetap memakai Tailscale (`100.87.176.123`) / USB RNDIS (`172.16.42.1`).
- **Pesan `sns.reg`:** `Direct firmware load for qcom/sensors/sns.reg-asus,zb501kl failed with error -2` langsung diikuti `firmware loaded, error above can be ignored.` (fallback normal ke `sns.reg`).

---

## Status Tindak Lanjut (2026-12-25, post-`be4a26e`)

| # | Temuan | Akar Masalah Terverifikasi | Status |
| :--- | :--- | :--- | :--- |
| 1 | SPMI `transaction denied (0x5)` (`t=26–31s`) | [a007-debug-dump](../rootfs-overlay/usr/local/bin/a007-debug-dump) (khusus `dev`, dipanggil `sbin/init:251`) melakukan `grep` pada seluruh `/sys/kernel/debug/regmap/0-00/registers` dan `0-01/registers` sehingga menyapu alamat TrustZone non-APSS. | **FIXED** — dump `regmap` sekarang opt-in via `--with-regmap`. |
| 2 | `l20: voltage operation not allowed` | `drivers/phy/qualcomm/phy-qcom-usb-hs.c:131` memanggil `regulator_set_voltage_triplet(v3p3, 3050000, 3300000, 3300000)`, sementara `stock_dtb2.dts` dan DTS kita mengunci `pm8226_l20` fixed `3075000–3075000 uV` (`0x2eebb8`). | **Harmless / Kept safe** — jangan naikkan `l20` di atas spek `stock_dtb2.dts` tanpa skematik. |
| 3 | `fc4a9000.thermal-sensor` (IRQ 55) | Pada boot segar (`be4a26e`), IRQ 55 = `0`. Hanya naik saat suhu tinggi/threshold transition. | **No action needed**. |
| 4 | Suhu idle `58–60°C` | Governor `performance` (`1.40 GHz`) sesuai preferensi user saat on AC/USB; default kernel tetap `powersave`. | **By design**. |
| 5 | Blip jaringan `tailscaled.log` IPv6 | Gangguan ISP/router sesaat; pulih otomatis dalam 11 detik. | **No action needed**. |
| 6 | Race 1x Venus `failed to reset venus core` (`58a1011`, `t=22.5s`) | Muncul sekali tepat setelah flash TWRP pertama pada `58a1011`; tidak berulang pada reboot bersih maupun pada `fc596ff`/`be4a26e`/`86f95d6`. | **Noted (watch item)**. |
| 7 | `OV13850` 13 MP CMA `alloc failed` | Diatasi permanen dengan `linux,cma` `96 MiB` (`150b3d0`). Pada `86f95d6`, capture 4/4 buffer `4224x3136` (`pBAA`) sukses penuh meski VRAM GPU 24 MiB aktif. | **FIXED & VERIFIED**. |
| 8 | `l16: voltage operation not allowed` (`t=13.7s` pada `672b0c8`) | `pm8226_l16` (`vddpa-supply` WCN3620) sengaja dikunci `3.0 V` sesuai Android 6 untuk mencegah lonjakan `3.3 V`. | **Harmless / Kept safe**. |
| 9 | `venus0` GenPD terbaca `on` pada sebagian boot (`672b0c8`) | `venus0_gdsc` memiliki `.pwrsts = PWRSTS_ON` di upstream `mmcc-msm8974.c:2362` (`gdsc.c:432`), tetapi ketiga clock Venus (`ahb`/`axi`/`vcodec0`) `enable_count=0` dan `venus` berstatus `suspended`. Pada boot bersih `86f95d6`, seluruh 9 domain GenPD (termasuk `oxili_cx`, `mdss`, **`venus0`**) berada di **`off-0`**. | **Root-caused / Verified**. |
| 10 | Tailscale `router` error: `MARK --set-mark` gagal (`672b0c8`) | `CONFIG_NETFILTER_XT_MARK` belum aktif; setelah diaktifkan (`86f95d6`), `iptables` v4 `ts-forward` langsung sukses, namun `ip6tables-nft` v1.8.13 (Alpine) tetap menolak `MARK` rev 0 tanpa `ip6_tables`. Switching `tailscaled` ke mode native **`TS_DEBUG_FIREWALL_MODE=nftables`** menghilangkan seluruh error. | **FIXED & VERIFIED** (`tailscale status --json`: **`"Health": []`**). |

---

## Rencana Urutan Pengerjaan (Selesai Semua di `dev` `86f95d6`)

1. **#4 — Idle `mdss` & `venus0` GenPD** — **SELESAI** (seluruh 9 domain `off-0` di `86f95d6`)
2. **#1 — Venus HW Video Codec (`qcom-venus` + `QCOM_IOMMU`)** — **SELESAI (`58a1011`)**
3. **#2 — Kamera Depan (`OV5695`, 5 MP)** — **SELESAI ZERO-HACK (`fc596ff`)**
4. **#3a — Audio Internal (`WCD9306` + `SLIMbus NGD PIO` + `QDSP6`)** — **SELESAI (`be4a26e` → `30c38e8`)**
5. **#3b — Kamera Belakang (`OV13850`, 13 MP 4-lane)** — **SELESAI (`150b3d0`)**
6. **#2 — Headphone `HPHL`/`HPHR` & Mic `SLIM TX1` (`ADC1/2/3`)** — **SELESAI (`672b0c8`)**
7. **Tailscale `XT_MARK` + `nftables` & Headless Adreno A305B GPU (`/dev/dri`)** — **SELESAI (`86f95d6`)**
8. **Terakhir — Tindak lanjut & sinkronisasi seluruh `bug-report/`** — **SELESAI**
