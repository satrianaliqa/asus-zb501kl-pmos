# Kernel Patches (`kernel/patches/`)

Seluruh patch di bawah diterapkan otomatis dan berurutan (zero-fuzz, idempoten) di atas submodule **`kernel/linux`** (`msm8226-mainline/linux`, tag `v6.16.12-msm8226-u2`, commit `57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8`) oleh [`scripts/build-kernel.sh`](../../scripts/build-kernel.sh), lalu diverifikasi dengan guard `grep` sebelum kompilasi.

Konfigurasi tambahan ada di [`kernel/configs/zb501kl.fragment`](../configs/zb501kl.fragment).

## Katalog Patch (`0001`–`0014`)

| # | File Patch | Subsistem & Target Utama | Tujuan & Hasil Terverifikasi |
|---|---|---|---|
| `0001` | `0001-spmi-regulator-s2-range1-fix.patch` | `drivers/regulator/qcom_spmi-regulator.c` | Memperbaiki bug overlap range pada `pm8226_s2` (APC CPU) agar tetap terkunci di `RANGE 1` (step 10 mV, `1.150–1.350 V`). Membuka penuh **CPU OPP `300–1401.6 MHz`** (1.80×) tanpa brownout. |
| `0002` | `0002-smbb-charge-behaviour.patch` | `drivers/power/supply/qcom_smbb.c` | Mengekspos `POWER_SUPPLY_PROP_CHARGE_BEHAVIOUR` (`auto` / `inhibit-charge` ke `SMBB_CHG_CTRL CTRL_EN`), melaporkan status akurat **`Not charging`** saat USB/DC valid namun idle/inhibit/thermal-held, menghapus bit stale `STATUS_BAT_HOT`, memanggil `power_supply_changed(bat_psy)` saat plug/unplug & ubah mode, serta mengekspos `voltage_max_design` (`ATTR_BAT_VSAFE`). |
| `0003` | `0003-vadc-zb501kl-scaling.patch` | `drivers/iio/adc/qcom-spmi-vadc.c` | Memperbaiki kalibrasi/scaling `VBAT_SNS` (`SCALE_DEFAULT`), `VCHG_SNS`, dan `XO_THERM` agar nilai `_input` terbaca akurat di IIO sysfs (`vbat_sns ~3.69 V`, `xo_therm ~43.7°C`). |
| `0004` | `0004-enable-venus-arm32.patch` | `drivers/media/platform/qcom/{venus,camss}/Kconfig` | Membuka dependensi Kconfig ARM32 (`ARCH_QCOM && (ARM || ARM64)`) untuk Venus dan CAMSS (`IOMMU_DMA \|\| IOMMU_API`). |
| `0005` | `0005-venus-msm8226-support.patch` | `drivers/media/platform/qcom/venus/{core,pm_helpers,firmware,hfi_venus,vdec,venc,venc_ctrls}.c` | Dukungan penuh **`qcom,msm8226-venus`**: pool IOVA non-secure `0x40000000..0x7f000000`, `devm_ioremap()`, batas clock `66.7–160 MHz`, `pas_shutdown(9)` sebelum load TZ, release `VBIF_AXI_HALT`, guard ISR, fix session HFI 1xx (`H.264`/`VP8` HW encode & decode), serta paksa `SYNC_FRAME_SEQUENCE_HEADER=1` & `idr_period=1` agar SPS/PPS selalu ikut di setiap IDR (`h264_v4l2m2m`). |
| `0006` | `0006-mmcc-msm8226-headless-mdss-gate.patch` | `drivers/clk/qcom/mmcc-msm8974.c` | Karena `mmcc-msm8974` deferred-probe di belakang `rpmcc`, patch ini mematikan 8 branch clock `mdss_*` sisa `aboot` dan meng-collapse `mdss_gdsc` (`0x2304`) pada boot headless sebelum `qcom_cc_really_probe()`. |
| `0007` | `0007-qcom-iommu-pm-runtime-before-populate.patch` | `drivers/iommu/arm/arm-smmu/qcom_iommu.c` | Menambah `qcom,msm8226-venus-iommu` (`ARM_V7S`, `oas=32`, `no_afe`, `no_stall`, `TLBIVA`, `VENUS0_RESET` + `ctx_restore`), menahan `pm_runtime_get_sync()` saat populate context banks, memperlakukan `qcom,msm-iommu-v1-sec` sebagai milik TZ, dan guard IRQ saat suspended. |
| `0008` | `0008-camss-msm8226-support.patch` | `drivers/media/platform/qcom/camss/*` | Dukungan **`qcom,msm8226-camss`** (`VFE 4.0` + `VBIF`, `CSID`, `CSIPHY`, `ISPIF`), fallback `vb2_dma_contig` CMA tanpa IOMMU, limit write-master RDI, alokasi UB dinamis non-overlap (`vfe_wm_set_ub_cfg_4_0`) agar `OV13850 4224×3136` (`660` kata/baris) tidak wrap `+340` kata, dan fix `stop_streaming` / `CSID1`. |
| `0009` | `0009-mmcc-msm8974-mclk-mnd-width.patch` | `drivers/clk/qcom/mmcc-msm8974.c`, `drivers/media/i2c/ov5695.c` | Menambahkan `.mnd_width = 8` pada `camss_mclk0_clk_src` (`0x3360`) agar clock kamera tepat **`24.000 MHz`**, serta dukungan **1-lane CSI-2** penuh pada `ov5695.c` (front 5 MP): `SW_STANDBY`, `0x3016=0x12`, **`0x3106=0x19`** (fix lebar `0.5×` → `1.0×`), dan **doubled `HTS`** (`0x0540`/`0x05c8` — fix cutoff `H/2` & header bocor di 720p/1080p/5MP). |
| `0010` | `0010-audio-msm8226-wcd9306.patch` | `drivers/base/regmap/regmap-slimbus.c`, `drivers/slimbus/qcom-ngd-ctrl.c`, `drivers/soc/qcom/qcom_pd_mapper.c`, `sound/soc/codecs/wcd9306*`, `sound/soc/qcom/{msm8226,qdsp6/*}.c` | Stack audio penuh MSM8226: mode PIO `qcom,slim-ngd-v1.3.0`, fix pointer `&slimbus->dev` di `regmap-slimbus`, domain `avs/audio` di `pd_mapper`, QDSP6 (`q6core`/`q6asm-dai`), machine driver `msm8226`, serta codec **`WCD9306` (Tapan)** — 5 supply stock, speaker (`RX4`), headphone 3.5 mm (`RX1/RX2 -> HPHL/HPHR`, fixed-headroom `BUCK`+`NCP` & `RX_BIAS`), dan capture mic (`AMIC1/2/3 -> ADC1/2/3 -> DEC1 -> SLIM TX1`). |
| `0011` | `0011-ov13850-camera-driver.patch` | `drivers/media/i2c/{Kconfig,Makefile,ov13850.c}` | Driver kamera belakang **`OV13850` (13 MP)** untuk Linux `6.16` (adapted dari `rockchip-linux/kernel` `develop-6.1`), mendukung DT 2/4-lane (`0x3012 = 0x21/0x41` — berjalan **4-lane CSI-2** di ZB501KL), pixel rate dinamis, init `global_regs` saat `start_stream()`, serta fix `0x3612=0x27` pada mode `4224×3136` (`rdiff=0.00`). |
| `0012` | `0012-drm-msm-headless-adreno.patch` | `drivers/gpu/drm/msm/adreno/adreno_device.c` | Memungkinkan `adreno_probe()` mendaftarkan dummy headless DRM master `"msm"` (seperti `amd,imageon`) ketika `qcom,mdss` dinonaktifkan. Membuka **`/dev/dri/renderD128` + `card0` (Adreno A305B)** tanpa menyalakan MDSS/LCD. |
| `0013` | `0013-arm-qcom-platsmp-cortex-a7-hotplug.patch` | `arch/arm/mach-qcom/platsmp.c` | Memperbaiki re-online CPU sekunder (`cpu1–cpu3`) pada MSM8226/MSM8928 Cortex-A7 (karena TZ tidak punya *warm-boot entry*) dengan handshake per-CPU `qcom_cpu_wake` + `wfe()` / `dsb_sev()` yang hanya di-set saat warm re-online, lalu kembali bersih ke jalur `secondary_start_kernel()`. |
| `0014` | `0014-leds-sky81296.patch` | `drivers/leds/{Kconfig,Makefile,leds-sky81296.c}` | Driver I2C dual flash/torch **Skyworks `SKY81296`** (`blsp1_i2c3 @ 0x37`, enable `TLMM GPIO 110` active-high). Mengekspos `/sys/class/leds/white:torch-front` (FL1) dan `/sys/class/leds/white:torch-rear` (FL2) dengan `max_brightness=8` dan otomatis menurunkan GPIO `110` ke LOW saat keduanya mati. |

## Menambah atau Menguji Patch Baru

1. Pastikan patch berlaku bersih dengan **`--fuzz=0`**:
   ```bash
   patch -d kernel/linux -p1 --forward --fuzz=0 --dry-run < kernel/patches/XXXX-nama.patch
   ```
2. Tambahkan verifikasi `grep` di [`scripts/build-kernel.sh`](../../scripts/build-kernel.sh) agar CI langsung gagal jika patch tidak ter-apply atau simbol Kconfig hilang.
3. Jangan taruh file firmware proprietary atau hasil kompilasi di folder ini.
