#!/bin/sh
# Build mainline ARMv7 Linux kernel from open-source submodule (kernel/linux)
# Applies kernel/patches/*.patch and merges msm8226_defconfig + kernel/configs/zb501kl.fragment
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KSRC="${1:-$REPO_ROOT/kernel/linux}"
KOUT="${2:-$REPO_ROOT/build/local-kernel}"

if [ ! -f "$KSRC/Makefile" ]; then
	echo "ERROR: Kernel source not found at $KSRC." >&2
	echo "Run: git submodule update --init --depth 1 kernel/linux" >&2
	exit 1
fi

mkdir -p "$KOUT"
KSRC="$(cd "$KSRC" && pwd)"
KOUT="$(cd "$KOUT" && pwd)"
KBUILD="$REPO_ROOT/build/kbuild"
mkdir -p "$KBUILD"

JOBS="${JOBS:-$(nproc)}"
CROSS="${CROSS_COMPILE:-arm-linux-gnueabihf-}"

if ! command -v "${CROSS}gcc" >/dev/null 2>&1; then
	echo "ERROR: Cross-compiler ${CROSS}gcc not found in PATH." >&2
	echo "Install gcc-arm-linux-gnueabihf (Ubuntu/Debian) or arm-linux-gnueabihf-gcc." >&2
	exit 1
fi

# 1. Apply optional patches from kernel/patches/*.patch (idempotent, fail on conflict)
for p in "$REPO_ROOT"/kernel/patches/*.patch; do
	[ -f "$p" ] || continue
	echo "Checking patch: $(basename "$p")"
	if patch -d "$KSRC" -p1 --forward --fuzz=0 --dry-run < "$p" >/dev/null 2>&1; then
		patch -d "$KSRC" -p1 --forward --fuzz=0 < "$p"
	elif patch -d "$KSRC" -p1 -R --fuzz=0 --dry-run < "$p" >/dev/null 2>&1; then
		echo "  (already applied)"
	else
		echo "ERROR: patch $(basename "$p") failed to apply cleanly (fuzz=0)!" >&2
		patch -d "$KSRC" -p1 --forward --fuzz=0 --dry-run < "$p" >&2 || true
		exit 1
	fi
done
# Verify critical patches applied cleanly
grep -qE "SPMI_VOLTAGE_RANGE\(1,[[:space:]]*0,[[:space:]]*700000,[[:space:]]*2040000,[[:space:]]*2040000,[[:space:]]*10000\)" "$KSRC/drivers/regulator/qcom_spmi-regulator.c" \
	|| { echo "ERROR: 0001-spmi-regulator-s2-range1-fix.patch range1 failed!" >&2; exit 1; }
grep -q "set_points->range\[i\] == range" "$KSRC/drivers/regulator/qcom_spmi-regulator.c" \
	&& grep -q "range->set_point_min_uV" "$KSRC/drivers/regulator/qcom_spmi-regulator.c" \
	|| { echo "ERROR: 0001-spmi-regulator-s2-range1-fix.patch same_range/clamp failed!" >&2; exit 1; }
grep -q "POWER_SUPPLY_PROP_CHARGE_BEHAVIOUR" "$KSRC/drivers/power/supply/qcom_smbb.c" \
	&& grep -q "POWER_SUPPLY_CHARGE_TYPE_NONE" "$KSRC/drivers/power/supply/qcom_smbb.c" \
	|| { echo "ERROR: 0002-smbb-charge-behaviour.patch failed!" >&2; exit 1; }
grep -q "VADC_CHAN_VOLT(VBAT_SNS, 1, SCALE_DEFAULT)" "$KSRC/drivers/iio/adc/qcom-spmi-vadc.c" \
	|| { echo "ERROR: 0003-vadc-zb501kl-scaling.patch failed!" >&2; exit 1; }
grep -q "ARCH_QCOM && (ARM || ARM64)" "$KSRC/drivers/media/platform/qcom/venus/Kconfig" \
	|| { echo "ERROR: 0004-enable-venus-arm32.patch (venus) failed!" >&2; exit 1; }
grep -q "IOMMU_DMA || IOMMU_API" "$KSRC/drivers/media/platform/qcom/camss/Kconfig" \
	|| { echo "ERROR: 0004-enable-venus-arm32.patch (camss) failed!" >&2; exit 1; }
grep -q "qcom,msm8226-venus" "$KSRC/drivers/media/platform/qcom/venus/core.c" \
	&& grep -q "IS_V1(inst->core)" "$KSRC/drivers/media/platform/qcom/venus/venc_ctrls.c" \
	&& grep -q "retrying after SMMU reset" "$KSRC/drivers/media/platform/qcom/venus/core.c" \
	&& grep -q "pm_active" "$KSRC/drivers/media/platform/qcom/venus/core.c" \
	&& grep -q "venus_helper_intbufs_free_local" "$KSRC/drivers/media/platform/qcom/venus/vdec.c" \
	&& grep -q "if (!pm_ret)" "$KSRC/drivers/media/platform/qcom/venus/venc.c" \
	|| { echo "ERROR: 0005-venus-msm8226-support.patch failed!" >&2; exit 1; }
grep -q "msm8226_gate_unused_mdss" "$KSRC/drivers/clk/qcom/mmcc-msm8974.c" \
	&& grep -q "CLK_OFF timeout" "$KSRC/drivers/clk/qcom/mmcc-msm8974.c" \
	|| { echo "ERROR: 0006-mmcc-msm8226-headless-mdss-gate.patch failed!" >&2; exit 1; }
grep -q "Failed to power on iommu before ctx populate" "$KSRC/drivers/iommu/arm/arm-smmu/qcom_iommu.c" \
	&& grep -q "block_was_reset" "$KSRC/drivers/iommu/arm/arm-smmu/qcom_iommu.c" \
	&& grep -q "usleep_range(50, 100)" "$KSRC/drivers/iommu/arm/arm-smmu/qcom_iommu.c" \
	&& grep -q "if (!ctx->secured_ctx)" "$KSRC/drivers/iommu/arm/arm-smmu/qcom_iommu.c" \
	&& grep -q "saved_valid = false" "$KSRC/drivers/iommu/arm/arm-smmu/qcom_iommu.c" \
	|| { echo "ERROR: 0007-qcom-iommu-pm-runtime-before-populate.patch failed!" >&2; exit 1; }
grep -q "qcom,msm8226-camss" "$KSRC/drivers/media/platform/qcom/camss/camss.c" \
	|| { echo "ERROR: 0008-camss-msm8226-support.patch failed!" >&2; exit 1; }
grep -q "vfe_ops_4_0" "$KSRC/drivers/media/platform/qcom/camss/camss-vfe-4-1.c" \
	&& grep -q "vfe_wm_set_ub_cfg_4_0" "$KSRC/drivers/media/platform/qcom/camss/camss-vfe-4-1.c" \
	&& grep -q "UB exhausted" "$KSRC/drivers/media/platform/qcom/camss/camss-vfe-4-1.c" \
	|| { echo "ERROR: 0008-camss-msm8226-support.patch (vfe_ops_4_0) failed!" >&2; exit 1; }
grep -q "\.cmd_rcgr = 0x3360," "$KSRC/drivers/clk/qcom/mmcc-msm8974.c" \
	&& grep -A2 "\.cmd_rcgr = 0x3360," "$KSRC/drivers/clk/qcom/mmcc-msm8974.c" | grep -q "\.mnd_width = 8," \
	|| { echo "ERROR: 0009-mmcc-msm8974-mclk-mnd-width.patch failed!" >&2; exit 1; }
grep -q "OV5695_MIPI_1_LANE_VAL" "$KSRC/drivers/media/i2c/ov5695.c" \
	&& grep -q "OV5695_SRB_1_LANE_VAL" "$KSRC/drivers/media/i2c/ov5695.c" \
	|| { echo "ERROR: 0009-mmcc-msm8974-mclk-mnd-width.patch (ov5695 1-lane) failed!" >&2; exit 1; }
grep -q "qcom,slim-ngd-v1.3.0" "$KSRC/drivers/slimbus/qcom-ngd-ctrl.c" \
	|| { echo "ERROR: 0010-audio-msm8226-wcd9306.patch (slim-ngd PIO) failed!" >&2; exit 1; }
grep -q "SND_SOC_WCD9306" "$KSRC/sound/soc/codecs/Kconfig" \
	|| { echo "ERROR: 0010-audio-msm8226-wcd9306.patch (wcd9306) failed!" >&2; exit 1; }
grep -q "wcd9306_tx1" "$KSRC/sound/soc/codecs/wcd9306.c" \
	&& grep -q "HPHL Volume" "$KSRC/sound/soc/codecs/wcd9306.c" \
	&& grep -q "slim_ch_lock" "$KSRC/sound/soc/codecs/wcd9306.c" \
	&& grep -q "slim_stream_free" "$KSRC/sound/soc/codecs/wcd9306.c" \
	|| { echo "ERROR: 0010-audio-msm8226-wcd9306.patch (wcd9306 HPH/TX1/safety) failed!" >&2; exit 1; }
grep -q "qcom,msm8226-sndcard" "$KSRC/sound/soc/qcom/msm8226.c" \
	&& grep -q "msm8226_put_links" "$KSRC/sound/soc/qcom/msm8226.c" \
	|| { echo "ERROR: 0010-audio-msm8226-wcd9306.patch (msm8226 sndcard) failed!" >&2; exit 1; }
grep -q "&slimbus->dev" "$KSRC/drivers/base/regmap/regmap-slimbus.c" \
	|| { echo "ERROR: 0010-audio-msm8226-wcd9306.patch (regmap-slimbus fix) failed!" >&2; exit 1; }
grep -q "OV13850_MIPI_4_LANE_VAL" "$KSRC/drivers/media/i2c/ov13850.c" \
	&& grep -q "{0x4601, 0x20}" "$KSRC/drivers/media/i2c/ov13850.c" \
	&& grep -q "dev_err_probe(dev, PTR_ERR(ov13850->xvclk)" "$KSRC/drivers/media/i2c/ov13850.c" \
	&& grep -q "__v4l2_ctrl_handler_setup" "$KSRC/drivers/media/i2c/ov13850.c" \
	|| { echo "ERROR: 0011-ov13850-camera-driver.patch failed!" >&2; exit 1; }
grep -q "adreno_mdss_disabled" "$KSRC/drivers/gpu/drm/msm/adreno/adreno_device.c" \
	&& grep -q "adreno_unregister_headless" "$KSRC/drivers/gpu/drm/msm/adreno/adreno_device.c" \
	|| { echo "ERROR: 0012-drm-msm-headless-adreno.patch failed!" >&2; exit 1; }
grep -q "qcom_cpu_wake" "$KSRC/arch/arm/mach-qcom/platsmp.c" \
	&& grep -q "smp_store_release" "$KSRC/arch/arm/mach-qcom/platsmp.c" \
	|| { echo "ERROR: 0013-arm-qcom-platsmp-cortex-a7-hotplug.patch failed!" >&2; exit 1; }
grep -q "skyworks,sky81296" "$KSRC/drivers/leds/leds-sky81296.c" \
	&& grep -q "LED_CORE_SUSPENDRESUME" "$KSRC/drivers/leds/leds-sky81296.c" \
	&& grep -q "SKY81296_MAX_COMBINED_STEPS" "$KSRC/drivers/leds/leds-sky81296.c" \
	|| { echo "ERROR: 0014-leds-sky81296.patch failed!" >&2; exit 1; }

# 2. Configure kernel: msm8226_defconfig + zb501kl.fragment
echo "=== Configuring kernel (msm8226_defconfig + zb501kl.fragment) ==="
make -C "$KSRC" O="$KBUILD" ARCH=arm CROSS_COMPILE="$CROSS" msm8226_defconfig
if [ -f "$REPO_ROOT/kernel/configs/zb501kl.fragment" ]; then
	ARCH=arm CROSS_COMPILE="$CROSS" \
		"$KSRC/scripts/kconfig/merge_config.sh" -m -O "$KBUILD" \
		"$KBUILD/.config" "$REPO_ROOT/kernel/configs/zb501kl.fragment"
	make -C "$KSRC" O="$KBUILD" ARCH=arm CROSS_COMPILE="$CROSS" olddefconfig
	# Guard against silent Kconfig dependency drops for critical headless & multimedia features
	for sym in CONFIG_IPV6 CONFIG_NETFILTER CONFIG_NF_TABLES CONFIG_NFT_NAT CONFIG_NFT_MASQ CONFIG_NFT_CT CONFIG_NFT_COMPAT CONFIG_NFT_REJECT_IPV6 CONFIG_NFT_FIB_IPV6 CONFIG_TUN CONFIG_VLAN_8021Q CONFIG_ZRAM CONFIG_WCN36XX CONFIG_LEDS_QCOM_LPG CONFIG_LEDS_SKY81296 CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL CONFIG_SND_USB_AUDIO CONFIG_VIDEO_QCOM_VENUS CONFIG_I2C_QCOM_CCI CONFIG_VIDEO_QCOM_CAMSS CONFIG_VIDEO_OV5695 CONFIG_VIDEO_OV13850 CONFIG_VIDEO_DW9714 CONFIG_SLIM_QCOM_NGD_CTRL CONFIG_QCOM_IOMMU CONFIG_SND_SOC_WCD9306 CONFIG_SND_SOC_MSM8226; do
		if ! grep -qE "^${sym}=[ym]$" "$KBUILD/.config"; then
			echo "WARN: Requested kernel symbol ${sym} not enabled after olddefconfig:" >&2
			grep "^# ${sym} is not set" "$KBUILD/.config" >&2 || true
		fi
	done
	# Hard-fail on any critical headless, networking, multimedia, or hardening symbol
	for sym in CONFIG_IPV6 CONFIG_NETFILTER CONFIG_NF_TABLES CONFIG_NFT_NAT CONFIG_NFT_MASQ CONFIG_NFT_CT CONFIG_NFT_COMPAT CONFIG_NETFILTER_XT_MARK CONFIG_TUN CONFIG_ZRAM CONFIG_WCN36XX CONFIG_LEDS_QCOM_LPG CONFIG_LEDS_SKY81296 CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL CONFIG_QCOM_IOMMU CONFIG_VIDEO_QCOM_VENUS CONFIG_VIDEO_QCOM_CAMSS CONFIG_VIDEO_OV5695 CONFIG_VIDEO_OV13850 CONFIG_VIDEO_DW9714 CONFIG_SLIM_QCOM_NGD_CTRL CONFIG_SND_SOC_WCD9306 CONFIG_SND_SOC_MSM8226 CONFIG_FORTIFY_SOURCE CONFIG_HARDENED_USERCOPY; do
		if ! grep -qE "^${sym}=[ym]$" "$KBUILD/.config"; then
			echo "ERROR: Required kernel symbol ${sym} was dropped by olddefconfig!" >&2
			exit 1
		fi
	done
fi

# 3. Compile zImage and modules
echo "=== Compiling ARMv7 kernel from source (CROSS_COMPILE=$CROSS, -j$JOBS) ==="
make -C "$KSRC" O="$KBUILD" ARCH=arm CROSS_COMPILE="$CROSS" -j"$JOBS" zImage modules

# 4. Stage boot/vmlinuz and stripped modules
rm -rf "$KOUT/boot" "$KOUT/lib" "$KOUT/usr"
mkdir -p "$KOUT/boot"
cp -f "$KBUILD/arch/arm/boot/zImage" "$KOUT/boot/vmlinuz"
cp -f "$KBUILD/.config" "$KOUT/boot/config"
make -C "$KSRC" O="$KBUILD" ARCH=arm CROSS_COMPILE="$CROSS" \
	INSTALL_MOD_PATH="$KOUT" INSTALL_MOD_STRIP=1 modules_install

KVER="$(ls "$KOUT/lib/modules" | head -n 1)"
echo "OK: Source-built kernel $KVER ready at $KOUT"
