## Status Verifikasi Terbaru (2026-12-25, `dev` `86f95d6`)

- **Kontrol bypass charging:** **FIXED & VERIFIED** via `0002-smbb-charge-behaviour.patch` (`smbb-bif/charge_behaviour = [auto] inhibit-charge`).
- **Telemetri tegangan & suhu baterai:** **TERSEDIA VIA IIO VADC** (`0003-vadc-zb501kl-scaling.patch`): `iio:device0` mengekspos `vbat_sns` (`~3.69 V`), `vph_pwr` (`~3.85 V`), `xo_therm` (`~43.7°C`), dan `die` (`~48.1°C`).
- **Open (opsional / minor):** Node BMS/fuel-gauge terpadu (`capacity`, `voltage_now`, `current_now`, `temp`) di dalam `/sys/class/power_supply/smbb-bif` belum ditambahkan karena data fisik sudah bisa dibaca lewat IIO VADC.

---

# Bug Report / Feature Request: ASUS A007 (`zb501kl`) — PM8226 SMBB Tidak Mengekspos BMS/Fuel Gauge & Kontrol Bypass Charging

**Tanggal:** 2026-12-23  
**Device:** `asus-zb501kl` (ASUS ZenFone Live A007, MSM8926/MSM8928 / PM8226)  
**Compatible:** `asus,zb501kl`, `qcom,msm8926`, `qcom,msm8226`  
**OS:** Alpine Linux v3.25 (postmarketOS)  
**Kernel:** `Linux asus-zb501kl 6.16.12 #5-postmarketos-qcom-msm8226 SMP PREEMPT Thu Nov  5 22:26:00 UTC armv7l Linux`  
**Status source code:** Tidak diubah (*read-only diagnosis*).

---

## Ringkasan Masalah

Pada build postmarketOS mainline untuk `asus-zb501kl`, subsistem daya hanya mendaftarkan driver charger **`qcom_smbb`** (`compatible = "qcom,pm8226-charger"`). Hal ini menimbulkan dua keterbatasan utama untuk penggunaan perangkat sebagai server 24/7 / *headless*:

1. **Tidak ada telemetri baterai real-time (`capacity`, `voltage_now`, `current_now`, `temp`)** karena belum ada node/driver BMS atau *fuel gauge* yang aktif di Device Tree maupun `sysfs`.
2. **Tidak ada kontrol *true bypass charging* yang diekspos ke userspace** (seperti `charging_enabled` atau `input_suspend`), sehingga pengguna tidak dapat mematikan arus pengisian ke baterai secara bersih tanpa memutus suplai USB.

---

## Bukti / Output Diagnostik

### 1. Daftar `/sys/class/power_supply/`
Hanya terdapat 3 node dari driver `qcom_smbb`:
```text
smbb-bif   -> .../fc4cf000.spmi:pm8226@0:charger@1000/power_supply/smbb-bif
smbb-dcin  -> .../fc4cf000.spmi:pm8226@0:charger@1000/power_supply/smbb-dcin
smbb-usbin -> .../fc4cf000.spmi:pm8226@0:charger@1000/power_supply/smbb-usbin
```

Tidak ditemukan node `bms` / `fuel-gauge` di `/sys/firmware/devicetree/base`:
```text
/sys/firmware/devicetree/base/soc/spmi@fc4cf000/pm8226@0/charger@1000
```

### 2. Isi `uevent` Saat Terhubung USB

**`/sys/class/power_supply/smbb-bif/uevent`**
```ini
DEVTYPE=power_supply
OF_NAME=charger
OF_FULLNAME=/soc/spmi@fc4cf000/pm8226@0/charger@1000
OF_COMPATIBLE_0=qcom,pm8226-charger
OF_COMPATIBLE_N=1
POWER_SUPPLY_NAME=smbb-bif
POWER_SUPPLY_TYPE=Battery
POWER_SUPPLY_STATUS=Charging
POWER_SUPPLY_CHARGE_TYPE=Fast
POWER_SUPPLY_HEALTH=Good
POWER_SUPPLY_PRESENT=1
POWER_SUPPLY_TECHNOLOGY=Li-ion
POWER_SUPPLY_VOLTAGE_MAX=3700000
POWER_SUPPLY_VOLTAGE_MIN_DESIGN=3000000
POWER_SUPPLY_CURRENT_MAX=1500000
POWER_SUPPLY_TYPE=Battery
```

**`/sys/class/power_supply/smbb-usbin/uevent`**
```ini
DEVTYPE=power_supply
POWER_SUPPLY_NAME=smbb-usbin
POWER_SUPPLY_TYPE=USB
POWER_SUPPLY_ONLINE=1
POWER_SUPPLY_CHARGE_CONTROL_LIMIT=500000
POWER_SUPPLY_CHARGE_CONTROL_LIMIT_MAX=2500000
POWER_SUPPLY_TYPE=USB
```

**`/sys/class/power_supply/smbb-dcin/uevent`**
```ini
DEVTYPE=power_supply
POWER_SUPPLY_NAME=smbb-dcin
POWER_SUPPLY_TYPE=Mains
POWER_SUPPLY_ONLINE=0
POWER_SUPPLY_CHARGE_CONTROL_LIMIT=100000
POWER_SUPPLY_CHARGE_CONTROL_LIMIT_MAX=2500000
POWER_SUPPLY_TYPE=Mains
```

### 3. Properti Sysfs yang Tersedia & Permission

- **`smbb-bif/`** (writable hanya `current_max` dan `voltage_max`):
  - `charge_type` (r--)
  - `current_max` (rw-)
  - `health` (r--)
  - `present` (r--)
  - `status` (r--)
  - `technology` (r--)
  - `type` (r--)
  - `voltage_max` (rw-)
  - `voltage_min_design` (r--)
  - *Tidak ada:* `capacity`, `voltage_now`, `current_now`, `temp`, `charging_enabled`.
- **`smbb-usbin/`** (writable hanya `charge_control_limit`):
  - `charge_control_limit` (rw-)
  - `charge_control_limit_max` (r--)
  - `online` (r--)
  - `type` (r--)
  - *Tidak ada:* `input_suspend`, `voltage_now`, `current_now`.
- **`smbb-dcin/`** (writable hanya `charge_control_limit`):
  - `charge_control_limit` (rw-)
  - `charge_control_limit_max` (r--)
  - `online` (r--)
  - `type` (r--)

---

## Analisis Akar Masalah (Software / Driver Mainline, Bukan Hardware)

Hardware PM8226 SMBB secara fisik mendukung pembacaan status baterai (melalui blok BMS/Fuel Gauge terpisah) dan pemutusan arus charging melalui register charger (`SMBB_CHG_CTRL` / `CTRL_EN`). Keterbatasan saat ini berasal dari implementasi kernel mainline:

1. Driver `drivers/power/supply/qcom_smbb.c` (`CONFIG_CHARGER_QCOM_SMBB`) pada kernel `6.16.12` hanya menangani status dan batas pengisian (`status`, `charge_type`, `current_max`, `voltage_max`, `charge_control_limit`), **tidak mengekspos** node kontrol `charging_enabled` / `input_suspend` ke userspace.
2. Pada kondisi saat ini, walaupun `voltage_max` diturunkan ke `3700000` (`3.7 V`) dan `smbb-usbin/charge_control_limit` dibatasi ke `500000` (`500 mA`), `smbb-bif/status` tetap melaporkan **`Charging`** (`Fast`). Tanpa `current_now` atau `voltage_now`, tidak dapat diverifikasi dari userspace apakah kondisi tersebut benar-benar *true bypass* (`~0 mA` ke baterai) atau masih melakukan pengisian arus kecil / *trickle*.

---

## Usulan / Permintaan untuk Maintainer

1. **Tambahkan / aktifkan driver BMS / Fuel Gauge PM8226** (jika tersedia di kernel mainline atau patch postmarketOS) beserta node Device Tree-nya pada `asus-zb501kl`, agar properti dasar baterai (`capacity`, `voltage_now`, `current_now`, `temp`) dapat dibaca dari userspace.
2. **Ekspos kontrol *charging enable/disable* atau *input suspend*** pada driver `qcom_smbb.c` (misalnya `charging_enabled` di `smbb-bif` yang memetakan ke bit `CTRL_EN` pada `SMBB_CHG_CTRL`, atau `input_suspend` di `smbb-usbin`), sehingga perangkat dapat menjalankan *charge limiting* / *bypass charging* secara deterministik saat digunakan sebagai server 24/7.
3. Konfirmasi apakah ada mekanisme/register resmi di `qcom_smbb` untuk memverifikasi status *idle / not charging* ketika `voltage_max` disetel rendah (`3.7 V`).
