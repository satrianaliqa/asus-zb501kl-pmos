# Bug Reports & Audit Notes — ASUS ZenFone Live (`ZB501KL` / `A007`)

Indeks laporan temuan dan catatan audit untuk branch `dev` (`asus-zb501kl-pmos`).

| File | Topik | Status / Urutan |
| :--- | :--- | :--- |
| [01_pm8226_lpg_leds_and_lcd_backlight.md](01_pm8226_lpg_leds_and_lcd_backlight.md) | PM8226 LPG LED (hijau/merah), LCD backlight & CPU OPP | **SELESAI** — LED aktif, `gpio5`/`gpio25` `out low`, CPU OPP `300–1401.6 MHz`, Tailscale `nf_tables` bersih |
| [02_missing_dri_audio_video_and_wcn36xx_bmps.md](02_missing_dri_audio_video_and_wcn36xx_bmps.md) | DRI/GPU, audio, video codec (Venus), dan `wcn36xx` BMPS | **SELESAI (`86f95d6`)** — Adreno A305B `/dev/dri/renderD128` + `card0`, Venus, `OV5695`/`OV13850` 4-lane, `WCD9306` `pcmC0D0p`/`pcmC0D1c`, `wcn36xx` 0 BMPS error |
| [03_pm8226_smbb_missing_bms_and_bypass_charging.md](03_pm8226_smbb_missing_bms_and_bypass_charging.md) | PM8226 SMBB bypass charging (`charge_behaviour`) & BMS/VADC | **SELESAI** (`0002`, `0003`) — `charge_behaviour` & VADC (`vbat_sns`/`vph_pwr`/suhu); BMS unified node opsional |
| [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md) | Audit uptime >36 jam & verifikasi ulang `86f95d6`: SPMI, `l20`/`l16`, TSENS IRQ 55, `venus0` GenPD, Tailscale `XT_MARK`/`nftables` | **SELESAI (`86f95d6`)** — SPMI `0`, Tailscale `Health: []`, seluruh 9 GenPD `off-0` |
| [05_full_codebase_audit_20261226.md](05_full_codebase_audit_20261226.md) | Audit menyeluruh seluruh codebase (patch `0001`–`0014`, config, DTS vs `stock_dtb2.dts`, init, TWRP, scripts, CI) | **SELESAI & TERVERIFIKASI (`e379a59`)** |

## Urutan Kerja Aktif (Seluruh Item Kernel Selesai di `dev` `86f95d6`)

1. **#4 Idle `mdss` & `venus0` GenPD** — **SELESAI & TERVERIFIKASI** (`86f95d6`: seluruh 9 domain GenPD `off-0`, termasuk `oxili_cx`, `mdss`, `venus0`).
2. **#1 Venus HW Video Codec** — **SELESAI & TERVERIFIKASI** (`58a1011`, VP8 & H.264 HW encode).
3. **#2 Kamera Depan (`OV5695`, 5 MP)** — **SELESAI & TERVERIFIKASI ZERO-HACK** (`fc596ff`, `1296x972` & `2592x1944`).
4. **#3a Audio Internal (`WCD9306` Tapan + `SLIMbus NGD PIO` + `QDSP6`)** — **SELESAI & TERVERIFIKASI** (`be4a26e` → `30c38e8`, pipeline digital speaker terverifikasi; speaker fisik dihentikan karena kemungkinan rusak).
5. **#3b Kamera Belakang (`OV13850`, 13 MP)** — **SELESAI & TERVERIFIKASI** (`150b3d0`, 4-lane CSI-2 `4224x3136`, juga lolos 4/4 buffer bersama GPU VRAM 24 MiB di `86f95d6`).
6. **#2 Audio Headphone (`HPHL`/`HPHR`) & Mic (`SLIM TX1` `ADC1/2/3`)** — **SELESAI & TERVERIFIKASI** (`672b0c8`, `pcmC0D0p` + `pcmC0D1c`, RMS `ADC1=32.47` / `ADC3=78.06`; uji dengar jack 3.5 mm menunggu headset).
7. **Tailscale `XT_MARK` & Native `nftables`** — **SELESAI & TERVERIFIKASI** (`86f95d6`, `xt_mark.ko` + `TS_DEBUG_FIREWALL_MODE=nftables` → `Health: []`).
8. **Headless Adreno A305B GPU (`/dev/dri`)** — **SELESAI & TERVERIFIKASI** (`86f95d6`, `0012-drm-msm-headless-adreno.patch`, `a330_{pm4,pfp}.fw`, `rptr=wptr=18`, `oxili_cx` kembali `off-0`).
9. **Audit `04`** — **SELESAI DITINDAKLANJUTI** (lihat [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md)).

> **Ditahan atas permintaan user:** PipeWire/WirePlumber userspace (`#3`) dan promosi `dev` → `main` / rilis baru (`#4`).
