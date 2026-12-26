# ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`) — Mainline Linux 6.16.12

Open-source, from-source **mainline Linux 6.16.12** (`msm8226-mainline/linux`, tag `v6.16.12-msm8226-u2`) + **Alpine Linux (`armv7l`, edge)** headless port for **ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`, MSM8928 / PM8226, 2 GB RAM, 16 GB eMMC)** with automated GitHub Actions builds, Smart TWRP flashable ZIP updates, and an unbrickable RAM rescue initramfs.

> [!NOTE]
> No proprietary Qualcomm firmware blobs or personal Wi-Fi credentials are committed to this repository. See [docs/07_firmware_dan_partisi.md](docs/07_firmware_dan_partisi.md) to extract signed firmware (`wcnss`, `adsp`, `venus`, `sns.reg`, `a330_{pm4,pfp}.fw`) from your own Android 6 device backup.

---

## Hardware Status (`v1.2-prod`)

| Subsystem | Status | Highlights |
|---|---|---|
| CPU (`4× Cortex-A7`) | Working | Full MSM8928 OPP **`300–1401.6 MHz`** (`pm8226_s2` RANGE 1 fix); kernel default `schedutil` |
| RAM (`2 GB`) & CMA | Working | `~1.85 GiB` free idle; **`96 MiB` reusable `linux,cma`** (`0x7a000000`) |
| eMMC (`16 GB`) | Working | `HS200`, `ext4` (`noatime,commit=60`), clean unmount & `0` orphan inodes |
| USB Gadget (`ci_hdrc.0`) | Working | Composite `RNDIS` + `ACM` (`/dev/ttyACM0`), DHCP `172.16.42.1 → .2` |
| Wi-Fi (`WCN3620`) | Working | Signed `wcnss.*` + factory MAC, `power_save off` (`0` BMPS errors) |
| Bluetooth (`btqcomsmd`) | Working | `hci0` registered |
| Tailscale (`nf_tables`) | Working | `xt_mark`/`xt_connmark` + `nf_tables` IPv4/IPv6; **`Health: []`** with native `nftables` mode |
| Charger (`PM8226 SMBB`) | Working | Hardware bypass (`charge_behaviour`: `auto` / `inhibit-charge`), `0` IRQ storm |
| VADC / IADC & Thermal | Working | Calibrated `vbat_sns`, `vchg_sns`, `xo_therm`, `die_temp` + **6 `TSENS` zones** |
| **GPU (`Adreno A305B`)** | **Working** | Headless DRM **`/dev/dri/renderD128` + `card0`** (`a330_{pm4,pfp}.fw`, `24m` VRAM carveout); `oxili_cx` collapses to **`off-0`** |
| **Video Codec (`Venus 1.3.2`)** | **Working** | `/dev/video3..4` HW encode/decode (H.264 & VP8 `v4l2m2m`) via `QCOM_IOMMU` v1 (`ARM_V7S`) |
| **Front Camera (`OV5695`, 5 MP)** | **Working** | `24 MHz` MCLK0, 1-lane CSI-2 (`1296x972` & `2592x1944`) |
| **Rear Camera (`OV13850`, 13 MP)** | **Working** | **4-lane CSI-2** (`2112x1568` & **`4224x3136`**, 4/4 buffers alongside GPU VRAM) |
| **Audio (`WCD9306` + `QDSP6`)** | **Working** | `pcmC0D0p` (speaker & 3.5 mm `HPHL`/`HPHR` playback) + `pcmC0D1c` (mic capture `ADC1/2/3`) |
| Power Domains (Idle) | Working | All **9/9 GenPD domains** (`oxili_cx`, `camss_vfe`, `camss_jpeg`, `mdss`, `venus0`, `cx*`, `usb_hs_hsic`) at **`off-0`** |
| LEDs & Headless LCD | Working | `green:indicator`/`red:indicator` active; `gpio5`/`gpio25` hogged `out low` |
| `pstore` / `ramoops` & Rescue | Working | `ramoops@1ff00000` (3 MiB), optional `BOOT_GUARD=1` dead-man's switch to TWRP |
| MicroSD (`sdhc_2`) | Configured | GPIO 38 card-detect pull-up (untested physically) |
| Modem / SIM & LCD Panel | Disabled | No signed `modem.*` in stock archive; LCD panel disabled for headless mode |

> Notes on audio: on the maintainer's unit the physical internal speaker appears damaged (digital route proven end-to-end). 3.5 mm headphone jack playback and mic capture routes are exposed in ALSA (`pcmC0D0p`/`pcmC0D1c`); PipeWire/WirePlumber UCM2 integration is left for a future release.

---

## Quick Start

### Flash via Smart TWRP ZIP (Recommended)
1. Download `zb501kl-pmos-prod.zip` and `SHA256SUMS.txt` from [GitHub Releases](https://github.com/satrianaliqa/asus-zb501kl-pmos/releases).
2. Verify checksum (`sha256sum -c SHA256SUMS.txt`).
3. Flash directly in TWRP **or** unattended over SSH from an existing install:
   ```bash
   ./scripts/flash-smart-zip-over-ssh.sh root@172.16.42.1 zb501kl-pmos-prod.zip
   ```
   See [twrp/README.md](twrp/README.md) for fresh-install formatting flags, `STAGE_UPDATE`, and `BOOT_GUARD` recovery details.

### Build From Source
```bash
# 1. Production build (compiles Linux 6.16.12 + patches 0001..0012 + DTB + initramfs + rootfs + TWRP ZIP)
./scripts/build-all.sh --profile prod

# 2. Development/debug build (adds a007-debug-dump & verbose boot logs)
./scripts/build-all.sh --profile dev
```
Full build options (including offline builds) are documented in [docs/02_build_kernel_dtb_dan_rootfs.md](docs/02_build_kernel_dtb_dan_rootfs.md).

---

## Documentation Map

Each directory carries focused documentation so nothing piles up in one file:

| Location | Guide |
|---|---|
| [docs/README.md](docs/README.md) | Complete index & reading order (`01`–`07`) |
| [docs/01_hardware_recon_dan_dts.md](docs/01_hardware_recon_dan_dts.md) | Hardware recon & Device Tree mapping |
| [docs/02_build_kernel_dtb_dan_rootfs.md](docs/02_build_kernel_dtb_dan_rootfs.md) | Source kernel, DTB, rootfs & offline build guide |
| [docs/03_instalasi_emmc_dan_rescue.md](docs/03_instalasi_emmc_dan_rescue.md) | Permanent eMMC install, partition safety & rescue |
| [docs/04_penggunaan_ssh_wifi_dan_tuning.md](docs/04_penggunaan_ssh_wifi_dan_tuning.md) | SSH, Wi-Fi, Tailscale, power tuning & hooks |
| [docs/05_quirks_known_issues_dan_roadmap_xda.md](docs/05_quirks_known_issues_dan_roadmap_xda.md) | Bug-fix log, harmless warnings & open roadmap |
| [docs/06_multimedia_gpu_audio_dan_kamera.md](docs/06_multimedia_gpu_audio_dan_kamera.md) | **Venus, `OV5695`, `OV13850` 4-lane, `WCD9306` & Adreno A305B usage** |
| [docs/07_firmware_dan_partisi.md](docs/07_firmware_dan_partisi.md) | **Proprietary firmware list, paths & safe partition table** |
| [kernel/patches/README.md](kernel/patches/README.md) | **Full kernel patch catalog (`0001`–`0012`)** |
| [dts/README.md](dts/README.md) | **DT structure, memory map & local `cpp`+`dtc` validation** |
| [scripts/README.md](scripts/README.md) | **Reference for every build, flash & extraction script** |
| [twrp/README.md](twrp/README.md) | **Smart TWRP ZIP installer, `STAGE_UPDATE` & `BOOT_GUARD`** |

---

## Branches & CI/CD

| Branch | Profile | Purpose |
|---|---|---|
| `main` | `BUILD_PROFILE=prod` (`DEBUG_MODE=0`) | Clean verified production release (no `bug-report/` or `research/`) |
| `dev` | `BUILD_PROFILE=dev` (`DEBUG_MODE=1`) | Development, hardware bring-up, debug snapshots & bug reports |

- **CI-Build Dev** (`workflow_dispatch` only — pushing docs to `dev` does **not** trigger CI).
- **CI-Sync dev to main** (`workflow_dispatch` — validates DTS, `sh -n`, strips `bug-report/`/`research/`, guards against blobs/secrets, and optionally tags a release).
- **CI-Build Main** (automatic after `CI-Sync dev to main` succeeds — verifies `a007-debug-dump` is absent and uploads `prod` artifacts).

## License

Device Tree files in `dts/` are licensed under **BSD-3-Clause**. Scripts, overlays, and documentation are licensed under **MIT**. See [LICENSE](LICENSE).
