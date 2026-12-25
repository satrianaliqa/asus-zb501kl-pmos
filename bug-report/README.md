# Bug Reports & Audit Notes — ASUS ZenFone Live (`ZB501KL` / `A007`)

Indeks laporan temuan dan catatan audit untuk branch `dev` (`asus-zb501kl-pmos`).

| File | Topik | Status / Urutan |
| :--- | :--- | :--- |
| [01_pm8226_lpg_leds_and_lcd_backlight.md](01_pm8226_lpg_leds_and_lcd_backlight.md) | PM8226 LPG LED (hijau/merah) & backlight LCD | LED hijau/merah **selesai**; LCD tetap nonaktif (headless) |
| [02_missing_dri_audio_video_and_wcn36xx_bmps.md](02_missing_dri_audio_video_and_wcn36xx_bmps.md) | DRI/GPU, audio, video codec (Venus), dan `wcn36xx` BMPS | Venus `#1` **SELESAI (`58a1011`)**; Audio `#3a` `WCD9306` speaker **SELESAI (`be4a26e`)** |
| [03_pm8226_smbb_missing_bms_and_bypass_charging.md](03_pm8226_smbb_missing_bms_and_bypass_charging.md) | PM8226 SMBB bypass charging (`charge_behaviour`) & BMS/VADC | `charge_behaviour` & VADC scaling **selesai** (`0002`, `0003`) |
| [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md) | Audit uptime >36 jam: SPMI `transaction denied`, `l20`, TSENS IRQ 55, suhu idle, Tailscale, catatan Venus & CMA | **SELESAI DITINDAKLANJUTI** (SPMI fix di `a007-debug-dump`; sisanya terverifikasi aman/harmless) |

## Urutan Kerja Aktif

1. **#4 Idle `mdss` & `venus0` GenPD** — **SELESAI & TERVERIFIKASI** (seluruh GenPD `off-0`).
2. **#1 Venus HW Video Codec** — **SELESAI & TERVERIFIKASI** (`58a1011`, VP8 & H.264 HW encode).
3. **#2 Kamera Depan (`OV5695`, 5 MP)** — **SELESAI & TERVERIFIKASI ZERO-HACK** (`fc596ff`, `1296x972` & `2592x1944`).
4. **#3a Audio Internal (`WCD9306` Tapan + `SLIMbus NGD PIO` + `QDSP6`)** — **SELESAI & TERVERIFIKASI** (`be4a26e`, `aplay` 48 kHz mono 0 error).
5. **#3b Kamera Belakang (`OV13850`, 13 MP)** — **SELESAI & TERVERIFIKASI** (`be4a26e`, `2112x1568` & `4224x3136`, foto nyata + SMPTE color bars).
6. **Audit `04`** — **SELESAI DITINDAKLANJUTI** (lihat [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md)).
