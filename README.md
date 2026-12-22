# ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`) — Mainline Linux / postmarketOS

Open-source headless **native mainline Linux 6.16+** (`linux-postmarketos-qcom-msm8226`) + **Alpine Linux (`armv7`)** port for **ASUS ZenFone Live (`ZB501KL` / `ASUS_A007`, MSM8928 / PM8226)** with automated GitHub Actions builds and an unbrickable RAM rescue initramfs.

> [!NOTE]
> No proprietary Qualcomm firmware blobs or personal credentials are committed to this repository. Use [`scripts/extract-wcnss-firmware.sh`](scripts/extract-wcnss-firmware.sh) to extract signed `wcnss.*` firmware from your own Android 6 device backup.

## Branches & CI/CD Workflows

| Branch | Purpose | Build Profile | Debug |
|---|---|---|---|
| `main` | Clean, verified production port (no `bug-report/` or `research/`) | `BUILD_PROFILE=prod` | `DEBUG_MODE=0`, `loglevel=4 quiet` |
| `dev` | Research, hardware debugging, and bug-fixing playground | `BUILD_PROFILE=dev` | `DEBUG_MODE=1`, `loglevel=7`, `a007-debug-dump`, auto `/run/debug-boot-snapshot.txt` |

| Workflow | Trigger | Action |
|---|---|---|
| **CI-Build Dev** | Manual click (`workflow_dispatch` on `dev`) | Compiles DTB, debug `boot-zb501kl-dev.img`, `zb501kl-rootfs-dev.tar.gz`, and `SHA256SUMS.txt` |
| **CI-Sync dev to main** | Manual click (`workflow_dispatch`) | Runs pre-promotion gate (DTB compile, `sh -n`, secret/blob guard), strips `bug-report/` & `research/`, and syncs `dev` → `main` |
| **CI-Build Main** | **Automatic** after `CI-Sync dev to main` succeeds (also `push` to `main` & manual) | Builds clean production artifacts (verifies `a007-debug-dump` is excluded) |

## Hardware Status

| Subsystem | Status | Notes |
|---|---|---|
| CPU (`4× Cortex-A7`) | Working | `cpufreq-dt` (`300–787.2 MHz`); `clock-frequency` set in DTS |
| RAM (`2 GB`) | Working | `~1.85 GiB` available idle |
| eMMC (`16 GB`) | Working | `HS200`, `ext4` (`noatime,commit=60`), clean unmount (`0` orphan inodes) |
| USB Gadget (`ci_hdrc.0`) | Working | Composite `RNDIS` + `ACM` (`/dev/ttyACM0`) + Windows OS desc, auto-DHCP `172.16.42.1 → .2` |
| Wi-Fi (`WCN3620`, `wcn36xx`) | Working | Signed firmware + factory MAC read, `power_save off` (`0` BMPS errors) |
| Bluetooth (`btqcomsmd`) | Detected | `hci0` registered (userspace pairing untested) |
| Charger (`PM8226 SMBB`) | Working | `auto-recharge-threshold-voltage = 3.50V` eliminates 80 Hz IRQ storm |
| VADC / IADC Telemetry | Working | `usb_in`, `vph_pwr`, `vbat_sns` (raw), `vchg_sns`, `batt_therm`, `batt_id`, `xo_therm`, `iadc`, `die_temp` |
| Headless LCD Power-Off | Working | TLMM `gpio-hog` keeps `GPIO 5` (BL EN) and `GPIO 25` (reset) low from early boot |
| LEDs (`pm8226_lpg`) | Configured | `qcom,dtest` + `drive-strength` configured (`mpp4` green, `mpp6` red) |
| Tailscale (`nf_tables`) | Working | `kmod` + `depmod` generates `.ko.zst` `modules.alias`; `nft-forced` works cleanly |
| `pstore` / `ramoops` | Working | DT-only `ramoops@1ff00000` (3 MiB), no duplicate cmdline warning |
| Clean `reboot`/`poweroff`/`halt` | Working | Proper BusyBox init signal traps + `swapoff -a` + `remount,ro` |
| MicroSD (`sdhc_2`) | Configured | `cd-gpios` GPIO 38 pull-up (untested physically) |
| GPU Adreno A305 / Video / Audio / Modem | Disabled | Prebuilt kernel lacks `MSM_IOMMU`, `VIDEO_QCOM_VENUS`, `SND_SOC_QCOM`; signed `modem.*` unavailable |

## Quick Local Build

Dependencies: `device-tree-compiler`, `cpp`, `zstd`, `cpio`, `kmod`, `openssl`, `python3`.

```bash
# Clean production build
./scripts/build-all.sh --profile prod

# Debug build (with a007-debug-dump & boot snapshot)
./scripts/build-all.sh --profile dev

# 100% offline build using local cache + locally compiled kernel tree (zero internet!)
./scripts/build-kernel.sh /path/to/linux-msm8226 build/local-kernel
./scripts/build-all.sh --profile dev --offline --kernel-dir build/local-kernel

# Or offline with a local prebuilt kernel .apk
./scripts/build-all.sh --profile dev --offline --kernel-apk /path/to/linux-postmarketos-qcom-msm8226.apk
```

Outputs are generated in `out/` along with `SHA256SUMS.txt`.

## Firmware Extraction (Required for Wi-Fi)

```bash
./scripts/extract-wcnss-firmware.sh /path/to/android/system/etc/firmware ./wcnss_out
# Copy ./wcnss_out/wcnss.* into /lib/firmware/qcom/msm8926/zb501kl/ on the device rootfs.
```

## Repository Layout

```text
├── .github/workflows/   # CI-Build Dev, CI-Sync dev to main, CI-Build Main
├── config/              # Build profiles (profile.main.env, profile.dev.env)
├── docs/                # Detailed hardware, build, install, usage & quirk docs
├── dts/                 # Multi-revision DTS (SR/SR2/PR), base SoC refs & dt-bindings
├── initramfs-overlay/   # Unbrickable switch_root + RAM rescue init
├── pmos_device/         # postmarketOS device metadata
├── rootfs-overlay/      # Headless init, configs & CLI utilities
└── scripts/             # Reproducible build, package fetch, mkbootimg & firmware helper
```

## Documentation

1. [01_hardware_recon_dan_dts.md](docs/01_hardware_recon_dan_dts.md)
2. [02_build_kernel_dtb_dan_rootfs.md](docs/02_build_kernel_dtb_dan_rootfs.md)
3. [03_instalasi_emmc_dan_rescue.md](docs/03_instalasi_emmc_dan_rescue.md)
4. [04_penggunaan_ssh_wifi_dan_tuning.md](docs/04_penggunaan_ssh_wifi_dan_tuning.md)
5. [05_quirks_known_issues_dan_roadmap_xda.md](docs/05_quirks_known_issues_dan_roadmap_xda.md)

## License

Device Tree files in `dts/` are licensed under **BSD-3-Clause**. Scripts, overlays, and documentation are licensed under **MIT**. See [LICENSE](LICENSE).
