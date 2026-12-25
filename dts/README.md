# Device Tree (`dts/`)

Direktori ini berisi Device Tree mainline **ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`, MSM8928 / PM8226)** beserta referensi minimal agar DTB dapat dikompilasi secara mandiri dan cepat tanpa menunggu seluruh tree kernel.

## Struktur Direktori

```text
dts/
├── qcom-msm8928-asus-zb501kl.dts       # DTS utama board ZB501KL (multi-revisi SR/SR2/PR)
├── include/dt-bindings/                # Header dt-bindings minimal (termasuk APR/Q6 vendored)
│   ├── soc/qcom,apr.h
│   └── sound/{qcom,q6afe,qcom,q6asm,qcom,q6dsp-lpass-ports}.h
└── ref/                                # Referensi SoC qcom-msm8226.dtsi & pm8226.dtsi
```

## Peta `reserved-memory` & CMA

| Node / Region | Alamat Fisik | Ukuran | Flag | Keterangan |
|---|---|---|---|---|
| `mpss_region` | `0x08000000` | `81 MiB` (`0x5100000`) | `no-map`, `disabled` | Hole PIL modem (nonaktif; tidak ada `modem.*`) |
| `mba_region` | `0x0d100000` | `1 MiB` (`0x100000`) | `no-map`, `disabled` | Hole MBA modem (nonaktif) |
| `wcnss_region` | `0x0d200000` | `10 MiB` (`0xa00000`) | `no-map` | Firmware Wi-Fi/BT `wcnss.mdt` |
| `adsp_region` | `0x0dc00000` | `20 MiB` (`0x1400000`) | `no-map` | Tepat berakhir di `0x0f000000` (akhir `adsp.mdt`) |
| `venus_region` | `0x0f000000` | `5 MiB` (`0x500000`) | `no-map` | Di dalam batas PIL TrustZone `0x08000000..0x0f500000` |
| `reserved_venus_old` | `0x0f500000` | `5 MiB` (`0x500000`) | `no-map` | Area sisa untuk menghindari tabrakan alokasi lama |
| `ramoops` | `0x1ff00000` | `3 MiB` (`0x300000`) | `map` | Log panic/boot persisten `pstore` (tanpa argumen cmdline duplikat) |
| `linux,cma` | `0x7a000000` | **`96 MiB`** | `reusable` (align `4 MiB`) | Dipakai bersama oleh **GPU VRAM carveout (`24 MiB`)** dan **CAMSS (`OV13850` 13 MP ~`63 MiB` 4-buffer)** |

## Blok Hardware Utama di `qcom-msm8928-asus-zb501kl.dts`

- **CPU & Thermal:** `cpu0..3` OPP `300–1401.6 MHz` (`pm8226_s2` `1.15–1.35 V`), 6 thermal zone `TSENS` (`cpu0`, `cpu1`, `tsens0`, `tsens1`, `tsens3`, `tsens4`).
- **Display (Headless):** `&mdss` tetap `disabled`; `gpio-hog` TLMM `GPIO 5` (BL EN) & `GPIO 25` (LCD reset) dikunci `output-low` sejak early boot.
- **GPU:** `&gpu` (`qcom,adreno-305.18` / `0x03000512`) `status = "okay"`, tanpa `&mdss` (headless DRM via patch `0012`).
- **Venus:** `venus_iommu` (`qcom,msm8226-venus-iommu`, CB0 NS + CB1/CB2 sec) + `venus` (`qcom,msm8226-venus`, `66.7/133.3/160 MHz`).
- **Kamera:** `&cci` (`pinctrl-0 = <&cci_default &cam_mclk0_default>` agar `gpio26` dipakai bersama tanpa `-EBUSY`), `camss` (`port@0` → `OV13850` 4-lane data `0 2 3 4`, `port@1` → `OV5695` 1-lane data `0`), `cam1_2v8` (`GPIO 13`).
- **Audio:** `cdc_mclk` (`RPM_SMD_DIV_CLK1 / 2 = 9.6 MHz`), `slim_ngd` (`qcom,slim-ngd-v1.3.0`, IRQ 163), `wcd9306` (reset `GPIO 72`, 5 supply `S4`/`L25`/`L6`/`L6`/`L4`), `sound` (`mm1`/`mm2`, `SLIMBUS_0_RX`/`TX`, `SPK_OUT`/`EXT_VDD_SPKR`, `AMIC1`/`AMIC2` micbias).
- **Power & LED:** `&smbb` (`auto-recharge-threshold-voltage = 3.50 V`, `fast-charge = 1.5 A / 4.35 V`), `&pm8226_vadc`, `&pm8226_lpg` (`green` `mpp4` / `red` `mpp6`).
- **USB & Storage:** `&usb` (`peripheral`, `extcon = <&smbb>`), `l20` fixed `3.075 V` (sesuai stock), `l16` fixed `3.0 V` (WCN3620 PA), `sdhc_2` CD `GPIO 38`.

## Validasi Lokal Cepat (Sebelum Push)

```bash
cpp -nostdinc -I dts/include -I dts/ref -undef -x assembler-with-cpp \
  dts/qcom-msm8928-asus-zb501kl.dts /tmp/zb501kl.dts \
&& dtc -I dts -O dtb -o /tmp/zb501kl.dtb /tmp/zb501kl.dts \
&& ls -lh /tmp/zb501kl.dtb \
&& rm -f /tmp/zb501kl.dts /tmp/zb501kl.dtb
```

Atau gunakan `./scripts/build-dtb.sh out/`. Ukuran normal DTB: **`~40 KiB`**, tanpa warning baru.

## Lisensi

File Device Tree di direktori ini berlisensi **BSD-3-Clause**.
