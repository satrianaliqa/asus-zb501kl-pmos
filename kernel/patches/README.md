# Kernel Patches (`kernel/patches/`)

Place `*.patch` files here (numbered `0001-...patch`, `0002-...patch`, etc.) to be applied cleanly on top of `kernel/linux` by `scripts/build-kernel.sh` before compilation.

Planned patches on `dev`:
- `qcom_smbb`: expose `charging_enabled` (`CTRL_EN`) for deterministic bypass charging.
- `msm_iommu` / `a3xx`: enable IOMMU for Adreno A305 `/dev/dri/renderD128`.
- `cpufreq` / `cpr`: safe MSM8928 OPP table > 787.2 MHz with voltage scaling.
