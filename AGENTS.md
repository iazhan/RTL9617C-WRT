# Repository Guidelines

## Project Structure & Module Organization
This repository is a GitHub Actions build wrapper for `crysister/rtl9617c-immortalwrt` (branch `master`, Linux 6.18), targeting Youhua **PT1500-H01 2.5G** (`youhua_pt1500_h01_2p5g`, target `rtl9617c/generic`). It is not the ImmortalWrt source tree itself.

- `configs/`: paired build inputs `*.config` + `*.cfg`
- `scripts/`: pre-build helpers (`prepare-openwrt.sh`, shared `lib-*.sh`, numbered `diy-*.sh`) and post-build `verify-build.sh`
- `.github/workflows/`: build, manual build, upstream update check, scheduled trigger, and validation

Keep new device support in matching `configs/<name>.config` and `configs/<name>.cfg` files, and custom build steps in numbered `scripts/diy-<n>-<name>.sh` files.

## Build, Test, and Development Commands
The real build runs on GitHub Actions (`ubuntu-24.04`) with LLVM/Clang + Rust `aarch64-unknown-linux-musl` toolchains. Local checks stay lightweight:

- `bash -n scripts/*.sh` — syntax-check shell scripts
- `bash scripts/prepare-openwrt.sh <stage>` — stages: `pre-feeds`, `load-config`, `run-diy-scripts`, `install-feeds`, `post-defconfig`, `clean-downloads`
- `git grep -nE 'feeds[[:space:]]+install[[:space:]]+-a|make[[:space:]]+olddefconfig'` — ensure forbidden commands did not reappear

Do not compile on the Windows workstation; rely on GitHub CI.

## Mandatory Build Invariants
1. **Never use `make olddefconfig`.** OpenWrt has no such target; it falls into the catch-all rule and launches interactive `menuconfig` (fails headless with `Error opening terminal: unknown.`). Always use `make defconfig`.
2. **Never use `./scripts/feeds install -a`.** It links every package from all feeds (video/qt5, fwknop, rtl9617c qos v1/v2, openwrt-fttr, ...) and triggers Kconfig recursive-dependency errors. Use `prepare-openwrt.sh install-feeds` (`scripts/lib-feeds.sh`), which installs only packages selected in `.config`; feed dependencies are resolved recursively by `scripts/feeds install`.
3. **Do not duplicate feed packages.** `luci-app-openclash` comes from `immortalwrt/luci` feed; do not clone a same-named package from a third-party repo.
4. **Keep `# CONFIG_RUBY_ENABLE_YJIT is not set`** in configs and in `diy-1-settings.sh` on aarch64.
5. **NOWIFI must be enforced at Makefile level** before defconfig (`diy-4-nowifi.sh`) and re-pruned after defconfig (`post-defconfig`).

## Naming & Style
- POSIX-friendly bash with `set -euo pipefail`; LF line endings only (enforced by `.gitattributes`).
- `diy-<number>-<description>.sh` naming is required by `prepare-openwrt.sh`.
- Keep `configs/*.config` symbols aligned with upstream Kconfig; every selected `CONFIG_PACKAGE_*` is verified to survive `make defconfig`.

## Verification
- Run `bash -n scripts/*.sh` and the grep guard before committing.
- CI performs strict defconfig verification, post-build manifest/kernel/PE-firmware checks, and fails with artifact logs on error.
