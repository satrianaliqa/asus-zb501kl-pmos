# 06 — Multimedia, GPU Adreno A305B, Venus, Kamera & Audio

Panduan praktis penggunaan seluruh subsistem multimedia yang sudah aktif di **`v1.2-prod`** (Linux `6.16.12` + patch `0004`–`0012`).

---

## 1. Headless GPU — Adreno A305B (`/dev/dri`)

- **Driver:** `msm` (`DRM 1.12.0`, `qcom,adreno-305.18` / `0x03000512`, patch [`0012-drm-msm-headless-adreno.patch`](../kernel/patches/0012-drm-msm-headless-adreno.patch)).
- **Mode:** Pure headless render node (**`/dev/dri/renderD128` + `/dev/dri/card0`**) tanpa mengaktifkan `&mdss` (8 clock MDSS dan `mdss_gdsc` tetap mati / `off-0`).
- **Firmware wajib:** `/lib/firmware/qcom/a330_pm4.fw` dan `/lib/firmware/qcom/a330_pfp.fw` (lihat [07_firmware_dan_partisi.md](07_firmware_dan_partisi.md)).
- **Memori:** `allow_vram_carveout=1` ([`rootfs-overlay/etc/modprobe.d/msm.conf`](../rootfs-overlay/etc/modprobe.d/msm.conf)) mengambil **`24 MiB`** dari pool `linux,cma` `96 MiB` (`~72 MiB` tersisa untuk kamera).
- **Power management:** `adreno_load_gpu()` berjalan lazy saat pertama kali `/dev/dri/renderD128` dibuka; setelah ditutup, `fdb00000.gpu` kembali `suspended` dan `oxili_cx` kembali **`off-0`**.

```bash
# Cek node DRM & parameter VRAM
ls -l /dev/dri/
cat /sys/module/msm/parameters/allow_vram_carveout   # Y

# Verifikasi status hardware GPU setelah node dibuka
cat /sys/kernel/debug/dri/0/gpu | head -n 15
# Harus menunjukkan: 3.0.5.18 Status, rptr == wptr (mis. 18 == 18)
```

---

## 2. Hardware Video Codec — Venus 1.3.2 (`/dev/video3..4`)

- **Driver:** `qcom-venus` (`venus_core`, `venus_dec`, `venus_enc`) + `qcom,msm8226-venus-iommu` (`ARM_V7S`), patch `0004`, `0005`, `0007`.
- **Firmware wajib:** `/lib/firmware/qcom/msm8926/zb501kl/venus.{mdt,b00..b04}`.
- **Node:**
  - Decoder (`H264`, `VP80`, `VC1G/L`, `MPG4`, `MPG2`, `H263`, `XVID` → `NV12`).
  - Encoder (`NV12` → `H264`, `VP80`, `MPG4`, `H263`).
- **Catatan clock/GenPD:** `venus0_gdsc` berstatus `PWRSTS_ON` di upstream `mmcc-msm8974.c:2362`, namun saat idle ketiga clock Venus (`ahb`, `axi`, `vcodec0`) berada di `enable_count=0` dan `fdc00000.video-codec/power/runtime_status = suspended`.
- **Benchmark terverifikasi (`ffmpeg` `v4l2m2m`):**
  - `h264_v4l2m2m` decode: `320×240` `12.7×`, `720p` High `3.65×` (~104 fps), `1080p` High `1.49×` (~45 fps).
  - `h264_v4l2m2m` encode (`320×240` NV12): `6.53×–6.81×` (30/30 frame).
  - `vp8_v4l2m2m` round-trip (`320×240`): encode `1.13×`, HW decode `6.97×`.

---

## 3. Kamera Depan (`OV5695`, 5 MP) & Belakang (`OV13850`, 13 MP 4-Lane)

Kedua sensor terhubung ke `qcom,msm8226-camss` (fallback `vb2_dma_contig` CMA tanpa IOMMU, patch `0008`, `0009`, `0011`) dan berbagi `cam_mclk0` (`gpio26`, **`24.000 MHz`**) lewat `&cci`.

| Kamera | Sensor | I²C | Port CAMSS | CSI-2 | Resolusi Terverifikasi |
|---|---|---|---|---|---|
| Depan | `OV5695` (`5 MP`) | `2-0036` | `CSIPHY1` / `CSID1` | **1-lane** (`data-lanes = <0>`) | `1296×972`, `2592×1944` |
| Belakang | `OV13850` (`13 MP`) | `2-0010` | `CSIPHY0` / `CSID0` | **4-lane** (`data-lanes = <0 2 3 4>`) | `2112×1568`, **`4224×3136`** (4/4 buffer `pBAA`) |

### Capture Kamera Belakang `OV13850` 13 MP (`pBAA`, 4-lane)
```bash
media-ctl -d /dev/media0 -V '"ov13850 2-0010":0[fmt:SBGGR10_1X10/4224x3136 field:none]'
media-ctl -d /dev/media0 -V '"msm_csid0":0[fmt:SBGGR10_1X10/4224x3136 field:none]'
media-ctl -d /dev/media0 -V '"msm_ispif0":0[fmt:SBGGR10_1X10/4224x3136 field:none]'
media-ctl -d /dev/media0 -V '"msm_vfe0_rdi0":0[fmt:SBGGR10_1X10/4224x3136 field:none]'
media-ctl -d /dev/media0 -l '"msm_csiphy0":1->"msm_csid0":0[1],"msm_csid0":1->"msm_ispif0":0[1],"msm_ispif0":1->"msm_vfe0_rdi0":0[1]'
v4l2-ctl -d /dev/video0 --set-fmt-video=width=4224,height=3136,pixelformat=pBAA \
  --stream-mmap=4 --stream-count=4 --stream-to=/tmp/rear_13mp.raw
```

> Untuk `OV5695` (depan), arahkan link `msm_csiphy1 → msm_csid1 → msm_ispif0 → msm_vfe0_rdi0` dengan format `SBGGR10_1X10/2592x1944` (atau `1296x972`). Output berupa RAW Bayer 10-bit packed (`pBAA`).

---

## 4. Audio — `WCD9306` (Tapan) + `SLIMbus NGD PIO` + `QDSP6`

- **Firmware wajib:** `/lib/firmware/qcom/msm8926/zb501kl/adsp.{mdt,b00..b12}`.
- **Sound card:** `card 0 [zb501kl]` dengan dua PCM:
  - `00-00: MultiMedia1 (*) : : playback 1` (`hw:0,0`)
  - `00-01: MultiMedia2 (*) : : capture 1` (`hw:0,1`)
- **Default saat boot (`/sbin/init`):** rute pabrik speaker (`SLIM RX1 → RX4`, `SPK DAC Switch=1`, `SPK DRV Volume=7`).

### Playback Headphone 3.5 mm Stereo (`HPHL` / `HPHR`)
```bash
amixer -c 0 cset name="SLIMBUS_0_RX Audio Mixer MultiMedia1" 1
amixer -c 0 cset name="SLIM RX1 MUX" AIF1_PB
amixer -c 0 cset name="SLIM RX2 MUX" AIF1_PB
amixer -c 0 cset name="SLIM_0_RX Channels" Two
amixer -c 0 cset name="RX1 MIX1 INP1" RX1
amixer -c 0 cset name="RX2 MIX1 INP1" RX2
amixer -c 0 cset name="CLASS_H_DSM MUX" RX_HPHL
amixer -c 0 cset name="HPHL DAC Switch" 1
amixer -c 0 cset name="RX1 Digital Volume" 84
amixer -c 0 cset name="RX2 Digital Volume" 84
amixer -c 0 cset name="HPHL Volume" 17
amixer -c 0 cset name="HPHR Volume" 17
amixer -c 0 cset name="SPK DAC Switch" 0
amixer -c 0 cset name="RX4 MIX1 INP1" ZERO

aplay -D hw:0,0 stereo_48k.wav
```

*(Sekuens register `BUCK_MODE_1` `0x181`, `NCP_EN` `0x192`, `RX_COM_BIAS` `0x1a2`, `RX_HPH_CNP_EN` `0x1ab`, `HPHL/R DAC` `0x1b1/0x1b7`, `RDAC_CLK` `0x30d`, `RX_B1_CLK` `0x30f` menyala otomatis saat playback dan kembali mati setelah selesai.)*

### Capture Mikrofon (`ADC1` / `ADC2` / `ADC3` → `DEC1` → `SLIM TX1`)
```bash
amixer -c 0 cset name="MultiMedia2 Mixer SLIMBUS_0_TX" 1
amixer -c 0 cset name="AIF1_CAP Mixer SLIM TX1" 1
amixer -c 0 cset name="SLIM_0_TX Channels" One
amixer -c 0 cset name="SLIM TX1 MUX" DEC1
amixer -c 0 cset name="DEC1 Volume" 84

# Pilih ADC1 (mic utama), ADC2 (mic headset 3.5 mm), atau ADC3 (mic sekunder):
amixer -c 0 cset name="DEC1 MUX" ADC1
amixer -c 0 cset name="ADC1 Volume" 12

arecord -D hw:0,1 -f S16_LE -r 48000 -c 1 -d 3 /tmp/mic.wav
```

> **Catatan:** Pada unit pengembang, speaker fisik internal kemungkinan rusak sehingga tidak bersuara (pipeline digital `SPKR_DRV_STATUS_PA` terbukti termodulasi normal). Verifikasi dengar langsung jack 3.5 mm & integrasi userspace PipeWire/WirePlumber (ALSA UCM2) masih terbuka untuk rilis berikutnya.
