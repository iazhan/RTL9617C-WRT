#!/bin/bash
# ================================================
# verify-build.sh - 编译后硬性校验
#
# 用法：verify-build.sh <openwrt源码目录> <设备config路径>
#
# 校验内容：
#   1. 固件镜像：*-squashfs-sysupgrade.itb 与 *-initramfs-recovery.itb 存在
#   2. manifest 中包含关键包（RTL9617C 核心 + 当前配置启用的扩展包）
#   3. 编译出的内核 .config 内建 AES 硬件加密符号
#   4. 源码编译产出的 pe-offload.bin 存在且不超过 32 KiB IMEM
# ================================================

set -euo pipefail

SRC="${1:?usage: verify-build.sh <openwrt-dir> <config-file>}"
CFG_SRC="${2:-}"

SRC="$(cd "$SRC" && pwd)"
FW_DIR="${SRC}/bin/targets/rtl9617c/generic"

echo "===== [verify] firmware images ====="
ls -lh "${FW_DIR}"/*.itb
compgen -G "${FW_DIR}/*squashfs-sysupgrade.itb" >/dev/null || {
  echo "FAIL: sysupgrade.itb missing"
  exit 1
}
compgen -G "${FW_DIR}/*initramfs-recovery.itb" >/dev/null || {
  echo "FAIL: initramfs-recovery.itb missing"
  exit 1
}

MANIFEST="$(ls "${FW_DIR}"/*.manifest 2>/dev/null | head -n1 || true)"
if [ -z "${MANIFEST}" ] || [ ! -s "${MANIFEST}" ]; then
  echo "FAIL: manifest missing"
  exit 1
fi
echo "manifest: ${MANIFEST}"

echo "===== [verify] required packages in manifest ====="
REQUIRED_PKGS=(
  rtl9617c-pe-offload
  kmod-rtl9617c-pe
  rtl9617c-pon-control
  luci-app-rtl9617c-pon
  luci-app-rtl9617c-pe
  luci-app-rtl9617c-qos-v2
  luci
  luci-theme-maofan
)
# QoS v2 开启 DPI 时，内核模块必须同时出现在 manifest
if [ -n "${CFG_SRC}" ] && [ -f "${CFG_SRC}" ] && \
   grep -q '^CONFIG_PACKAGE_luci-app-rtl9617c-qos-v2_WITH_DPI=y' "${CFG_SRC}"; then
  REQUIRED_PKGS+=(kmod-rtl9617c-dpi)
fi
# 配置里启用的可选包，同样必须出现在 manifest
for opt in luci-app-nikki nikki mihomo-meta lucky luci-app-lucky; do
  if [ -n "${CFG_SRC}" ] && [ -f "${CFG_SRC}" ] && \
     grep -q "^CONFIG_PACKAGE_${opt}=y" "${CFG_SRC}"; then
    REQUIRED_PKGS+=("${opt}")
  fi
done
if [ -n "${CFG_SRC}" ] && [ -f "${CFG_SRC}" ] && \
   grep -q '^CONFIG_PACKAGE_luci-app-wrtupdate=y' "${CFG_SRC}"; then
  REQUIRED_PKGS+=(luci-app-wrtupdate wrtupdate)
fi

for pkg in "${REQUIRED_PKGS[@]}"; do
  if grep -qE "^${pkg}([[:space:]]|$)" "${MANIFEST}"; then
    echo "OK: ${pkg}"
  else
    echo "FAIL: package missing from manifest: ${pkg}"
    exit 1
  fi
done

echo "===== [verify] AES hardware crypto compiled into kernel ====="
KCFG="$(find "${SRC}/build_dir" -path '*/linux-rtl9617c_generic/linux-*/.config' -print -quit 2>/dev/null || true)"
if [ -z "${KCFG}" ]; then
  KCFG="$(find "${SRC}/build_dir" -path '*linux-rtl9617c_generic*' -name .config -print -quit 2>/dev/null || true)"
fi
if [ -z "${KCFG}" ]; then
  echo "FAIL: compiled kernel .config not found"
  exit 1
fi
echo "kernel config: ${KCFG}"
for sym in \
  CONFIG_CRYPTO_DEV_REALTEK_TAURUS \
  CONFIG_CRYPTO_AES_ARM64 \
  CONFIG_CRYPTO_AES_ARM64_CE; do
  grep -qx "${sym}=y" "${KCFG}" || {
    echo "FAIL: ${sym}=y not present in compiled kernel config"
    exit 1
  }
  echo "OK: ${sym}=y"
done

echo "===== [verify] PE bare-metal firmware built from source ====="
PEBIN="$(find "${SRC}/build_dir" -name 'pe-offload.bin' -print -quit 2>/dev/null || true)"
if [ -z "${PEBIN}" ] || [ ! -s "${PEBIN}" ]; then
  echo "FAIL: pe-offload.bin not found in build_dir"
  exit 1
fi
PE_SIZE="$(stat -c%s "${PEBIN}")"
ls -lh "${PEBIN}"
if [ "${PE_SIZE}" -gt 32768 ]; then
  echo "FAIL: pe-offload.bin (${PE_SIZE} bytes) exceeds 32 KiB IMEM"
  exit 1
fi
echo "OK: pe-offload.bin size ${PE_SIZE} bytes (<= 32768)"

echo "===== all post-build verifications passed ====="
