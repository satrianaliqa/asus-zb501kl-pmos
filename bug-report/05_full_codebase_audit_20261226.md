# Full Codebase Audit Tracker — ASUS ZenFone Live (`ZB501KL` / `A007`)

**Tanggal:** 2026-12-26  
**Baseline:** branch `dev` commit `97e3a96` (kernel `msm8226-mainline/linux` `57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8`, Linux 6.16.12)  
**Scope:** Seluruh 14 patch kernel (`0001`–`0014`), `zb501kl.fragment`, Device Tree (`dts/` + cross-check `stock_dtb2.dts`), `initramfs-overlay`, `rootfs-overlay`, `twrp/update-binary`, `scripts/*`, `config/*`, dan `.github/workflows/*`.

> Checklist ini diperbarui bertahap per gelombang perbaikan dan pengujian live di `a007-wifi`.

---

## Wave 1 — Kernel Core, Power, Venus, IOMMU, CAMSS & Config (`0001`–`0009`)

### Critical
- [x] **K-C1** (`0007` `qcom_iommu.c`): Skip `devm_request_irq()` untuk `ctx->secured_ctx` (`v1-sec` sharing SPI 42) + guard `ctx->secured_ctx` & `ctx->domain` di `qcom_iommu_fault()` (cegah TZ XPU abort & hard-IRQ NULL deref).
- [x] **K-C2** (`0007` `qcom_iommu.c`): Clear `ctx->saved_valid = false`, `saved_ttbr0 = 0`, `saved_sctlr = 0` + `TLBIASID`/`TLBSYNC` di `qcom_iommu_identity_attach()` (cegah page-table UAF setelah detach/free).
- [x] **K-C3** (`0005` `core.c`): Tangani `-EAGAIN` di `venus_msm8226_reset_block()` dengan retry + jangan pernah propagate `-EAGAIN` dari `venus_runtime_resume()` (cegah permanent `runtime_error`).
- [x] **K-C4** (`0005` `hfi_venus.c`, `vdec.c`, `venc.c`): Guard `venus_is_valid_state()` / `venus_iface_cmdq_write_nolock()` saat `!power_enabled || suspended` dan skip HFI di `vdec_stop_streaming()` saat `!pm_runtime_active` (cegah unclocked MMIO bus hang saat `*_pm_get()` gagal).

### High
- [x] **K-H1** (`0007` `qcom_iommu.c`): Sinkronisasi `pm_lock` + `powered` + `synchronize_irq()` di `qcom_iommu_suspend()`/`resume()`/`fault()` (tutup race window `RPM_SUSPENDING`/`RPM_RESUMING`).
- [x] **K-H2** (`0005` `core.h`, `core.c`, `hfi_venus.c`): Flag `pm_active` + `synchronize_irq(core->irq)` sebelum `POWER_OFF` & guard `venus_isr()` (tutup race window `RPM_SUSPENDING`/`RPM_RESUMING` + risiko IRQ storm level-triggered IRQ 44).
- [x] **K-H3** (`0005` `vdec.c`): Clear `streamon_out`/`streamon_cap` unconditionally di `vdec_stop_streaming()` meski flush error + bebaskan `inst->internalbufs` lokal saat `pm_ret != 0` di `vdec_session_release()`.
- [x] **K-H4** (`0008` `camss-vfe-4-1.c`): Ikutsertakan `VFE_LINE_PIX` pada allocator UB non-overlapping `vfe_wm_set_ub_cfg_4_0()` + clamp aman `0..1023` saat UB penuh (cegah overlap & OOB).

### Medium
- [x] **K-M1** (`0001` `qcom_spmi-regulator.c`): Clamp & bounds-check `uV` terhadap `range->set_point_min_uV`/`set_point_max_uV` (bukan `min_uV`/`max_uV`) di `spmi_regulator_select_voltage_same_range()`.
- [x] **K-M2** (`0005` `vdec.c`, `venc.c`): Lindungi cek/clear `buf_count`, `release_deferred`, `streamon_*` di bawah `inst->lock`.
- [x] **K-M3** (`0005` `firmware.c`): Gate `venus_tz_load()` hanya untuk `qcom,msm8226-venus` + `qcom_scm_pas_shutdown()` saat `qcom_mdt_load_no_init()` gagal.
- [x] **K-M4** (`0006` `mmcc-msm8974.c`): Poll `BIT(31)` `CLK_OFF` tiap CBCR, clear `MEM_CORE`/`MEM_PERIPH` di `0x231c`/`0x2320`, skip bila `simple-framebuffer` aktif.
- [x] **K-M5** (`0007` `qcom_iommu.c`): Re-assert `qcom_iommu->rst` pada jalur error `qcom_iommu_resume()`.
- [x] **K-M6** (`0009` `ov5695.c`): Kalikan 2 `mode->hts_def` untuk `V4L2_CID_HBLANK` saat `num_data_lanes == 1`.
- [x] **K-M7** (`zb501kl.fragment`): Hardening (`# CONFIG_MODULE_FORCE_UNLOAD is not set`, `# CONFIG_USB_GADGET_DEBUG_FILES is not set`, `CONFIG_FORTIFY_SOURCE=y`, `CONFIG_HARDENED_USERCOPY=y`).

### Low (Applicable)
- [x] **K-L1** (`0002` `qcom_smbb.c`): Cek return `regmap_read` + `CHARGE_TYPE_NONE` saat `!CTRL_EN` + pindahkan `power_supply_changed(bat_psy)` ke dalam `if (!chg->dc_disabled)`.
- [x] **K-L2** (`0005` `hfi_venus.c`): Readback/poll `VBIF_AXI_HALT_CTRL1_HALT_ACK` setelah clear `HALT_REQ`.
- [x] **K-L3** (`0007` `Kconfig`, `qcom_iommu.c`): `select IOMMU_IO_PGTABLE_ARMV7S` di `QCOM_IOMMU` + log warning bila `TLBSTATUS` poll timeout di `qcom_iommu_restore_ctxs()`.
- [x] **K-L4** (`0008` `camss-vfe-4-1.c`): Guard `WARN_ON(!pix || !pix->height)` + warn jika `pix->height > 4096`.
- [x] **K-L5** (`0009` `ov5695.c`, `Kconfig`): Cek return `OV5695_MODE_SW_STANDBY` + `select V4L2_FWNODE`.
- [x] **K-L6** (`zb501kl.fragment`): Hapus dead `CONFIG_IOMMU_DMA=y` dan unused `CONFIG_VIDEO_OV13858=m`.

---

## Wave 2 — Kernel Drivers (`0010`–`0014`) & `build-kernel.sh`

### Critical
- [x] **D-C1** (`0010` `qcom-ngd-ctrl.c`): Panggil `complete(ctrl->pio_tx_comp)` DI DALAM `spin_lock(&ctrl->tx_buf_lock)` (cegah stack UAF).
- [x] **D-C2** (`0010` `wcd9306.c`): Cek `IS_ERR(dai_data->sruntime)` di `wcd9306_slim_set_hw_params()` (cegah ERR_PTR oops di `wcd9306_trigger()`).
- [x] **D-C3** (`0010` `wcd9306.c`): Tambah `struct mutex slim_ch_lock` melindungi semua akses `slim_ch_list`, `rx_port_value[]`, `tx_port_value[]` + bounds check `i < cfg->ch_count` (cegah TOCTOU heap OOB).

### High
- [x] **D-H1** (`0010` `qcom-ngd-ctrl.c`): Cek `READ_ONCE(ctrl->ngd)` & `pm_runtime_suspended()` di awal `qcom_slim_ngd_pio_interrupt()`.
- [x] **D-H2** (`0010` `qcom-ngd-ctrl.c`): Zero-init `rx[]` & skip `qcom_slim_ngd_rx()` bila `words == 0`.
- [x] **D-H3** (`0010` `wcd9306.c`): Panggil `slim_stream_free()` di `wcd9306_comp_remove()`.
- [x] **D-H4** (`0010` `wcd9306.c`): Tangani error `slim_stream_prepare()` & `slim_stream_enable()` di `wcd9306_trigger()`.
- [x] **D-H5** (`0010` `wcd9306.c`): Mutex `init_lock` melindungi `wcd9306_slim_status()` / `wcd->registered`.
- [x] **D-H6** (`0010` `wcd9306.c`): Reset `rx_chs[].list`/`tx_chs[].list`, `rx_port_value[]`/`tx_port_value[]`, `wcd->component = NULL` di `wcd9306_comp_remove()`.
- [x] **D-H7** (`0010` `msm8226.c`): `devm_add_action_or_reset()` cleanup `of_node` refcount di `msm8226_parse_of()`.
- [x] **D-H8** (`0011` `ov13850.c`): `dev_err_probe()` untuk `xvclk` & regulator (jangan telan `-EPROBE_DEFER`).
- [x] **D-H9** (`0011` `ov13850.c`): Ganti drop-mutex `v4l2_ctrl_handler_setup()` dengan `__v4l2_ctrl_handler_setup()`.
- [x] **D-H10** (`0011` `ov13850.c`): Ubah `!pm_runtime_get_if_in_use()` menjadi `<= 0` di `ov13850_set_ctrl()`.
- [x] **D-H11** (`0011` `ov13850.c`): Tolak `set_fmt()` saat streaming (`-EBUSY`), update range `exposure`, kunci `get_fmt()`.
- [x] **D-H12** (`0011` `ov13850.c`): Aktifkan `pm_runtime_set_active/enable` SEBELUM `v4l2_async_register_subdev_sensor()`.
- [x] **D-H13** (`0013` `platsmp.c`): Gunakan `smp_store_release` di `qcom_boot_secondary()` & `smp_load_acquire` + `smp_mb()` di `qcom_cpu_die()`.
- [x] **D-H14** (`0014` `leds-sky81296.c`): Set `LED_CORE_SUSPENDRESUME` pada tiap channel LED.

### Medium & Low
- [x] **D-M1** (`0010` `qcom-ngd-ctrl.c`): Reset `no_pdr` saat `qmi_del_server` + `cancel_work_sync(&ctrl->ngd_up_work)` di remove.
- [x] **D-M2** (`0010` `wcd9306.c`): `devm_add_action_or_reset` `put_device(&ifd->dev)`.
- [x] **D-M3** (`0010` `wcd9306.c`): Zero-init `d[8]` & cek `regmap_read()` di `wcd9306_is_9302()`.
- [x] **D-M4** (`0010` `wcd9306.c`): Track `wcd->mclk_on` di `wcd9306_audio_clk_enable()` + `allow_rco` mode `0444`.
- [x] **D-M5** (`0010` `wcd9306.c`): Disable slave port via `sconfig.port_mask` pada `POST_PMD`.
- [x] **D-M6** (`0010` `msm8226.c`): Guard `args.args_count` + `.shutdown` `spkr_vdd` LOW.
- [x] **D-M7** (`0010` `q6core.c`): Bounds-check `v->num_services` + `dev_dbg`.
- [x] **D-M8** (`0011` `ov13850.c`): Prepend `{0x0103, 0x01}` di `r2a` (hapus duplikat `0x4603`/`0x5400`, pertahankan `0x4601=0x20` & `0x4603=0x01`).
- [x] **D-M9** (`0011` `ov13850.c`): Tambah `SET_SYSTEM_SLEEP_PM_OPS`.
- [x] **D-M10** (`0011` `ov13850.c`): Drive `power_gpio` LOW di error unwind `__ov13850_power_on()`.
- [x] **D-M11** (`0011` `ov13850.c`): Perbaiki urutan teardown di `ov13850_remove()`.
- [x] **D-M12** (`0011` `ov13850.c`): Filter `ov13850_enum_frame_interval()` by `code/width/height` + skala FPS 4-lane.
- [x] **D-M13** (`0011` `ov13850.c`): Cek `ret` sebelum write `GAIN_L`, gunakan `abs_diff()`, rapikan deklarasi C90 di `get_mbus_config()`.
- [x] **D-M14** (`0012` `adreno_device.c`): `adreno_mdss_disabled()`, cek `IS_ERR`, `devm_add_action_or_reset` unregister dummy `"msm"` device.
- [x] **D-M15** (`0013` `platsmp.c`): Perbaiki komentar `WFE` (tetap pakai `wfe()` demi keamanan Wi-Fi-only) & catat inkompatibilitas `CONFIG_KEXEC`.
- [x] **D-M16** (`0014` `leds-sky81296.c`): Batas gabungan movie-mode 250 mA (`SKY81296_MAX_COMBINED_STEPS = 10`) + poll/log `REG_FAULT`.
- [x] **D-M17** (`0014` `leds-sky81296.c`): Flag `shutdown` + `devm_add_action_or_reset` power-off sebelum registrasi LED.
- [x] **D-M18** (`0014` `leds-sky81296.c`): Update `enabled_mask`/`mm_curr` hanya setelah I2C write sukses.
- [x] **D-M19** (`0014` `leds-sky81296.c`): Tolak duplikat child `reg` + clear `REG_ENABLE` eksplisit bila `!enable_gpio`.
- [x] **D-M20** (`scripts/build-kernel.sh`): Verifikasi `patch -R --dry-run` agar patch conflict tidak di-skip diam-diam + upgrade Kconfig checks ke `exit 1` + grep guards baru.

---

## Wave 3 — Device Tree & Hardware (`dts/`)

- [x] **DTS-C1** (`pm8226_l3`): Set `1287500..1337500 uV` + `regulator-always-on;` (pertahankan `pronto_v2` 1.2875 V & cegah drop `VDD_MX`).
- [x] **DTS-H1** (`cpu1-thermal`): Override ke `<&tsens 1>`, rename `tsens1-thermal` → `tsens2-thermal` (`<&tsens 2>`), `polling-delay-passive = <0>` pada critical-only zones.
- [x] **DTS-H2** (UART): Ganti `serial0 = &blsp1_uart3`, matikan `&blsp1_uart2`, aktifkan `&blsp1_uart3` (hilangkan konflik GPIO 5).
- [x] **DTS-H3** (`&cpu_opp_table`): Naikkan Turbo OPP intermediate untuk keamanan silicon slow-bin (`998=1.28V`, `1094=1.30V`, `1190=1.32V`, `1305=1.34V`, `1344=1.35V`, `1401=1.35V`).
- [x] **DTS-H4** (`regulator-allow-set-load`): Tambah pada `l5`, `l10`, `l15`, `l16`, `l17`, `l18`, `l20`, `l24`, `l28`.
- [x] **DTS-H5** (`pm8226_l16`): Set `3000000..3300000 uV` (sesuai `stock_dtb2.dts` & live HW); `pm8226_l24` tetap ketat `1300000..1350000`.
- [x] **DTS-H6** (`&venus` `power-domains`): **INTENTIONALLY OMITTED** — didokumentasikan (upstream `venus0_gdsc` `PWRSTS_ON` bentrok dengan TZ/`VENUS0_RESET`).
- [x] **DTS-M1** (`pm8226-thermal`): Tambah `cooling-maps` mengikat `trip0` (105 °C) ke `<&cpu0..3>`.
- [x] **DTS-M2** (`sdhc_1`, `sdhc_2`): Tambah pinctrl sleep state 2 mA + `sdc2_clk` `drive-strength = <16>`.
- [x] **DTS-M3** (`&cci`): Tambah `cam_mclk0_sleep` (GPIO 26 `bias-pull-down`) ke `pinctrl-1`.
- [x] **DTS-M4** (`&blsp1_i2c5`): Set `status = "disabled"`.
- [x] **DTS-M5** (`gpio-keys`): Tambah `vol_up_default` (GPIO 106 `bias-pull-up`) + `wakeup-source;`.
- [x] **DTS-M6** (`sound`): Tambah `"AMIC3", "MIC BIAS1 External"` ke `audio-routing`.
- [x] **DTS-M7** (`&usb_hs_phy`): Override `qcom,init-seq = <0x0 0x44 0x1 0x68 0x2 0x22 0x3 0x0f>`.
- [x] **DTS-M8** (`&smbb`): Tambah `qcom,disable-dc;`.
- [x] **DTS-M9** (`sky81296`): Tambah pinctrl `sky81296_en_default` (GPIO 110 `bias-pull-down`).
- [x] **DTS-L1/L2/L3**: Tambah `rotation`/`orientation` kamera (`flash-leds` sengaja dihilangkan — lihat temuan live `e379a59`); vendor `dt-bindings/reset/qcom,mmcc-msm8974.h` (`VENUS0_RESET`); hapus `reserved_venus_old@f500000` (hemat 5 MiB RAM) & dokumentasikan `qseecom` dalam `wcnss_region`.

---

## Wave 4 — Userspace, Init, TWRP Smart-ZIP, Scripts & CI

### Critical
- [x] **U-C1** (`twrp/update-binary`): Jangan anggap `FS_TYPE=""` kosong kecuali `blkid` ada DAN 1 MiB awal all-zero (cegah silent wipe FDE Android `/data`).
- [x] **U-C2** (`flash-via-twrp.sh`, `twrp/update-binary`): Push ke `/cache` + verifikasi `/proc/mounts` sebelum `e2fsck`/`mke2fs`.
- [x] **U-C3** (`sbin/a007-init`): Validasi `sh -n` sebelum sourcing `a007-build.env`, `a007.conf`, `wifi.conf` (cegah kernel panic bootloop PID 1).
- [x] **U-C4** (`build-all.sh`, `initramfs-overlay/init`, `twrp/update-binary`): Pindahkan init ke `/sbin/a007-init` (+ copy `/sbin/init`) agar `apk upgrade busybox` tidak pernah soft-brick boot.

### High
- [x] **U-H1** (`twrp/update-binary`): Fallback `tar -xzf` tanpa `--numeric-owner`.
- [x] **U-H2** (`twrp/update-binary`): Backup penuh `$BOOT_PART_SZ` dengan cek `df -Pk`.
- [x] **U-H3** (`twrp/update-binary`): Bersihkan `/cache/pmos-update` & restore backup `a007-init.prev`/`init.prev` saat rollback boot.
- [x] **U-H4** (`twrp/update-binary`): Helper `SHA256_CMD` (`sha256sum` / `busybox sha256sum`), gagal jika `READ_SHA` kosong.
- [x] **U-H5** (`initramfs-overlay/init`, `twrp/update-binary`): Verifikasi `SHA256SUMS.txt` di `STAGE_UPDATE`, copy atomik `.new` → `mv -f`, hapus `a007-debug-dump` saat `DEBUG_MODE=0`, sync `msm.conf`.
- [x] **U-H6** (`initramfs-overlay/init`): Loop tunggu 10s `/sys/class/udc` (+ `os_desc`) di rescue mode + cek `-s $INIT_BIN`, `-x /sysroot/bin/sh`, `mkdir -p /sysroot/{proc,sys,dev}`.
- [x] **U-H7** (`sbin/a007-init`): `do_shutdown()` lengkap (`kill -TERM -1`, sleep 2, `kill -KILL -1`, `umount -a -r`, `swapoff -a`, `sync`, `mount -o remount,ro /`).
- [x] **U-H8** (`scripts/build-all.sh`): Hapus fake QWERTY hash & salt statis; pakai `openssl passwd -6` (random salt) / `ROOT_PW_HASH`, gagal jika tidak tersedia.
- [x] **U-H9** (`scripts/build-all.sh`, `fetch-packages.py`): Manifest `initramfs-apks-manifest.txt` & `rootfs-apks-manifest.txt`, prune APK usang.
- [x] **U-H10** (`scripts/fetch-packages.py`): Cek `sha256` minirootfs, `Content-Length`, & integritas gzip stream APK sebelum rename `.part`.
- [x] **U-H11** (`scripts/flash-smart-zip-over-ssh.sh`): Cek `asus,zb501kl` & `PARTNAME=cache`/`PARTNAME=misc` sebelum mount/tulis raw.
- [x] **U-H12** (`wifi-connect`): Simpan config di `0700` `/run/wpa_supplicant/wlan0.conf` (`0600`), `wpa_passphrase`/safe quoting, stop hanya `wlan0`, `dhcpcd -4 -b wlan0`.
- [x] **U-H13** (`ci-build-dev.yml`): Hapus `eval`, pakai bash array.
- [x] **U-H14** (`ci-build-dev.yml`, `ci-build-main.yml`): Masukkan commit SHA submodule `kernel/linux` + `scripts/build-kernel.sh` ke cache key kernel.

### Medium & Low
- [x] **U-M1..M6** (`twrp/update-binary`): Fallback `/system` → `mmcblk0p39`, perketat device guard, verify `SHA256SUMS.txt` sebelum baca `metadata.env` (parser aman), `df -Pk`, cek exit code `e2fsck`, perluas daftar partisi terproteksi.
- [x] **U-M7** (`sbin/a007-init`): `/run` mode `0755`, `/run/wpa.conf` `0600` + safe quoting/open Wi-Fi, `dhcpcd -4 -b`, persistent `ntpd`.
- [x] **U-M8** (`sbin/a007-init`, `initramfs-overlay/init`): Pool `dnsmasq` `172.16.42.2..20,1h`.
- [x] **U-M9** (`initramfs-overlay/init`, `sbin/a007-init`, `flash-smart-zip-over-ssh.sh`): Sinkronisasi `BOOT_GUARD` + lockfile `/run/ota-reboot-recovery`.
- [x] **U-M10** (`sbin/a007-init`, `initramfs-overlay/init`): `getty` di `ttyGS0` untuk prod, trap `TERM`/`USR1`/`USR2` di rescue mode.
- [x] **U-M11** (`flash-smart-zip-over-ssh.sh`, `flash-via-twrp.sh`): Validasi `$ZIP_NAME`, cek ruang `/cache` dinamis, hapus ZIP setelah install, hapus IP default & `dd` redundan.
- [x] **U-M12** (`scripts/build-all.sh`): Hapus `|| true` di `extract_apk`, `cpio -R 0:0` + `LC_ALL=C sort -z` + `gzip -n -9`, assert `modules.dep`, batas ukuran `boot.img`, fix `decompress_mod`.
- [x] **U-M14** (`scripts/fetch-packages.py`): Split gzip dengan `zlib.decompressobj`, refresh `latest-releases.yaml`, respect `k:` priority, fail pada dep hilang.
- [x] **U-M15** (`a007-status`, `a007-debug-dump`): `df -Ph`, deteksi dinamis `iio:device*` (`*vadc*`/`*adc@3100*`, `*iadc*`/`*adc@3600*`) & `thermal_zone*`, tambah `camss_vfe`, `umask 077` & write atomik di `a007-debug-dump`.
- [x] **U-M16** (`ci-build-dev.yml`, `ci-build-main.yml`, `ci-sync-dev-to-main.yml`): Guard artifact zip saat `build_rootfs=false`, non-destructive `gh release upload --clobber`, perkuat syntax/blob gate & `RELEASE_TAG`.
- [x] **U-M17** (`config/profile.main.env`, `pmos_device/kernel-cmdline.conf`): Tambah `panic=10` untuk prod headless.
- [x] **U-L1** (`build-dtb.sh`, `build-twrp-zip.sh`, `extract-wcnss-firmware.sh`, `mkbootimg.py`, `sbin/a007-init`, `a007.conf`, `wifi.conf.example`): Cleanup `mktemp`, sort `os.walk`, validasi `--pagesize`, fix double-append `log()`, timestamp pstore, `[ -f "$s" ] && [ -x "$s" ]`, dokumentasi.

---

## Wave 5 — CI Build, Flash & Live Verification (`a007-wifi`)

- [x] **V-1** Seluruh 14 patch lolos `patch -p1 --fuzz=0 --dry-run` terhadap upstream `57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8`.
- [x] **V-2** `build-dtb.sh` lolos tanpa warning baru.
- [x] **V-3** `sh -n`, `python3 -m py_compile`, & YAML syntax check lolos semua.
- [x] **V-4** Commit & push ke `dev` (`37c47c2` → `9763263` → `e379a59`), `CI-Build Dev` hijau (`#51927022348`, `#51929301347`), `SHA256SUMS.txt` semua 5/5 `OK`.
- [x] **V-5** Flash via Smart TWRP ZIP (`STAGE_UPDATE`) ke `a007-wifi` berhasil (read-back SHA-256 `OK`, backup boot 32 MiB, ZIP dihapus otomatis oleh ORS) & boot normal ke `/bin/sh /sbin/a007-init`.
- [x] **V-6** Verifikasi live: boot health, DTS/regulator/thermal/MMC/SMBB/UART/I2C5, Venus encode + 8× overlap stress + `rmmod`/`modprobe` (`new_bug_004`), OV13850/OV5695/DW9714/SKY81296, CPU hotplug, Wi-Fi & Tailscale.

---

## Hasil Verifikasi Live (`9763263` → `e379a59`)

### Perbaikan Regresi yang Ditemukan saat Uji Live `9763263` (Selesai di `e379a59`)
1. **`dts/qcom-msm8928-asus-zb501kl.dts` (`DTS-L1`):** Properti `flash-leds = <&flash_rear>/<flash_front>` menyebabkan `v4l2-async` menunggu subdev `v4l2-flash` tanpa batas (karena `leds-sky81296` adalah driver `leds-class` murni), sehingga `/dev/media0` dan `/dev/v4l-subdev*` tidak terdaftar. `flash-leds` dihapus (`rotation`, `orientation`, dan `lens-focus` tetap dipertahankan) → `/dev/media0` dan `v4l-subdev0..11` pulih 100% dengan 0 pending `v4l2-async`.
2. **`rootfs-overlay/usr/local/bin/a007-status` (`U-M15`):** `find_iio` diperluas untuk mencocokkan `*adc@3100*` (VADC) dan `*adc@3600*` (IADC) sehingga `die_temp`, `vph_pwr`, `vbat_sns`, dan `usbin` tampil akurat (`die=47878mC`, `vph=3851748uV`, `vbat=3788229uV`, `usbin=4926680uV`).

### Ringkasan Hasil Uji Live pada `a007-wifi`
- **Boot, TWRP & Userspace:** `STAGE_UPDATE` sukses (payload & read-back boot SHA-256 `OK`, `/cache/pmos-boot-backup.img` 32 MiB, `/cache/zb501kl-pmos-dev.zip` dihapus ORS); `/proc/1/cmdline` = `/bin/sh /sbin/a007-init`; `/run` `0755`, `/run/wpa_supplicant` `0700`, `wlan0.conf` `0600`, `/run/debug-boot-snapshot.txt` `0600`; `BOOT_GUARD` disarmed setelah 25s; `/sys/fs/pstore/` kosong (log lama diarsip ke `/var/log/pstore/`); `gov=schedutil` (`300..1401.6 MHz`), `charge_control_limit=2500000uA`.
- **DTS & Hardware:** `pm8226_l3` aktif `1287500 uV` (`1287500..1337500`); `pm8226_l16` `3000000..3300000` (0 error `l16`); `pm8226_l24` `1300000..1350000`; `cpu1-thermal` = `<&tsens 1>`, `tsens2-thermal` ada, `pm8226-thermal` `cooling-maps/map0` ada; `mmc0` HS200 `200 MHz` `8-bit` `1.80 V`; `smbb-dcin` absen; `ttyMSM0` di `f991f000` (`blsp1_uart3`); `i2c@f9927000` `disabled`; `reserved_venus_old` absen; `GenPD` idle `camss_vfe=off-0 mdss=off-0 venus0=off-0`. (`l20: voltage operation not allowed` tetap pre-existing jinak sesuai audit `04`.)
- **Venus HW Codec (`new_bug_004`):** `640x480` (60/60 frame), `800x600`, `960x544`, `1024x768`, `1056x800`, `1280x736` encode bersih; 8× stress overlap `/dev/video4` + `kill -9`, recovery `640x480`, serta `rmmod venus_enc venus_dec venus_core && modprobe ...` + encode ulang `640x480` (30/30 frame) lulus dengan **0 baris baru di `dmesg`** (0 warning/underflow/reset failure/TLB SYNC timeout). Uji ulang `640x480` di `e379a59` juga `rc=0` (30/30 frame, 0 baris `dmesg`).
  - *Catatan userspace:* `ffmpeg 9.1` `h264_v4l2m2m` mengalami `SIGSEGV` apabila `height % 32 != 0` (`1056x784`, `1280x720`, `640x496`) karena MSM8226 Venus menyelaraskan tinggi NV12 ke kelipatan 32 (`v4l2-ctl` langsung di `1056x784` berhasil `rc=0`). Gunakan tinggi kelipatan 32 (mis. `640x480`, `1056x800`, `1280x736`) atau pipeline `v4l2` langsung.
- **Kamera & VCM (`e379a59`):** `pending_async_subdevices` kosong (0 pending); `/dev/media0` & `v4l-subdev0..11` aktif; `dw9714 1-000c` (`focus_absolute 0..1023`); `OV13850` `4224x3136` `tp=1` (4 frame, `66232320` B tepat, `bad_even=0`, `bad_odd=0`); `OV5695` `2592x1944` `tp=1` (4 frame, `25194240` B tepat, color bars `4.0 -> 244.2`); `camss_vfe` kembali `off-0` setelah kamera ditutup.
- **SKY81296 (`0014`):** `white:torch-front` & `white:torch-rear` aktif, clamp gabungan 250 mA terverifikasi (`ch0 clamped 8->2`); `fault=0x1` adalah status flag awal chip (muncul sejak `probe`).
- **CPU Hotplug (`0013`):** `cpu1`, `cpu2`, `cpu3` berhasil `off=0 on=1` melalui jalur `resuscitate` yang dirancang (0 warning/oops).
- **Jaringan & `dmesg`:** `wlan0` (`Arrasta_LT1`, `Power save: off`), Tailscale `Running` (`Health: []`), dan **0** oops/BUG/WARNING/panic/underflow/TLB timeout/`l16`/XPU di `dmesg`.
