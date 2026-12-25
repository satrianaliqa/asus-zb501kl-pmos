# Bug Reports & Audit Notes — ASUS ZenFone Live (`ZB501KL` / `A007`)

Indeks laporan temuan dan catatan audit untuk branch `dev` (`asus-zb501kl-pmos`).

| File | Topik | Status / Urutan |
| :--- | :--- | :--- |
| [01_pm8226_lpg_leds_and_lcd_backlight.md](01_pm8226_lpg_leds_and_lcd_backlight.md) | PM8226 LPG LED (hijau/merah) & backlight LCD | LED hijau/merah **selesai**; LCD tetap nonaktif (headless) |
| [02_missing_dri_audio_video_and_wcn36xx_bmps.md](02_missing_dri_audio_video_and_wcn36xx_bmps.md) | DRI/GPU, audio, video codec (Venus), dan `wcn36xx` BMPS | Venus `#1` **SELESAI & TERVERIFIKASI (`7aedb26`)**; Audio `#3` **roadmap** |
| [03_pm8226_smbb_missing_bms_and_bypass_charging.md](03_pm8226_smbb_missing_bms_and_bypass_charging.md) | PM8226 SMBB bypass charging (`charge_behaviour`) & BMS/VADC | `charge_behaviour` & VADC scaling **selesai** (`0002`, `0003`) |
| [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md) | Audit uptime >36 jam: SPMI `transaction denied`, `l20`, TSENS IRQ 55, suhu idle, Tailscale | **Deferred — dikerjakan terakhir** (setelah kamera `#2`/`#3`) |

## Urutan Kerja Aktif

1. **Venus `#1`** — **SELESAI** (clean build tanpa trace `0008` sedang diproses).
2. **Kamera `#2` & `#3`** — kamera depan (`OV5695`), kamera belakang (`OV13850`), serta catatan audio (`WCD9306`).
3. **Audit `04`** — baca ulang dan bereskan temuan minor non-Venus di [04_uptime_audit_spmi_l20_tsens_and_tailscale.md](04_uptime_audit_spmi_l20_tsens_and_tailscale.md).
