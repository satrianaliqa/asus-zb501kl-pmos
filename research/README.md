# Dev Research Playground (`dev` branch)

This directory exists only on the `dev` branch and is automatically stripped by `CI-Sync dev to main`.

Use this branch for:
- Hardware experiments (DTS tweaks, regulator/clock tests, future IOMMU/GPU/audio/CPR testing).
- Debug builds via **Actions -> CI-Build Dev** (`BUILD_PROFILE=dev`, `DEBUG_MODE=1`, `loglevel=7`, `a007-debug-dump`, auto `/run/debug-boot-snapshot.txt`).
- Collecting diagnostics and filing findings under `bug-report/`.

When verified, trigger **Actions -> CI-Sync dev to main**. That runs validation checks, strips `bug-report/` and `research/`, pushes `main`, and automatically launches **CI-Build Main**.
