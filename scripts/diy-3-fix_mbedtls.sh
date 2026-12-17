#!/bin/bash
# ============================================================
# diy-3-fix_mbedtls.sh
# 修复 OpenWrt 编译 mbedtls 时 memset 内联失败的问题
#
# 根本原因：
#   1. 工具链将 -D_FORTIFY_SOURCE=1 硬编码注入，绕过 Kconfig
#   2. fortify/string.h 将 memset 标记为 always_inline
#   3. mbedtls CMakeLists.txt 开启 -Werror，内联警告变为错误
#
# 修复策略：
#   A. CMAKE_OPTIONS 传入 -Wno-error，阻止警告升级为错误
#   B. TARGET_CFLAGS 追加 -U_FORTIFY_SOURCE，覆盖工具链注入
#
# 若上游目录/文件不存在则告警跳过，不中断构建。
# ============================================================

set -euo pipefail

OPENWRT_DIR="${OPENWRT_DIR:-$(pwd)}"

fixed=0
for MBEDTLS_MK in \
  "${OPENWRT_DIR}/package/libs/mbedtls/Makefile" \
  "${OPENWRT_DIR}/feeds/packages/libs/mbedtls/Makefile"; do
  [ -f "${MBEDTLS_MK}" ] || continue

  if grep -q "FIX-GCC14" "${MBEDTLS_MK}"; then
    echo "ℹ️ mbedtls 修复已存在: ${MBEDTLS_MK}"
    fixed=1
    continue
  fi

  echo "[INFO] 目标文件: ${MBEDTLS_MK}"
  BAK="$(mktemp "${TMPDIR:-/tmp}/mbedtls-Makefile.XXXXXX")"
  cp "${MBEDTLS_MK}" "${BAK}"

  awk '
  /include \$\(INCLUDE_DIR\)\/cmake\.mk/ {
      print "# FIX-GCC14: fix memset always_inline error with GCC14 + musl fortify"
      print "CMAKE_OPTIONS += -DCMAKE_C_FLAGS_INIT=\"-Wno-error\""
      print "TARGET_CFLAGS += -Wno-error -U_FORTIFY_SOURCE"
      print ""
  }
  { print }
  ' "${BAK}" > "${MBEDTLS_MK}"
  rm -f "${BAK}"

  if ! grep -q "FIX-GCC14" "${MBEDTLS_MK}"; then
    cat >> "${MBEDTLS_MK}" << 'EOF'

# FIX-GCC14: fix memset always_inline error with GCC14 + musl fortify
CMAKE_OPTIONS += -DCMAKE_C_FLAGS_INIT="-Wno-error"
TARGET_CFLAGS += -Wno-error -U_FORTIFY_SOURCE
EOF
  fi
  echo "✔ 已修复 mbedtls Makefile: ${MBEDTLS_MK}"
  fixed=1
done

if [ "${fixed}" -eq 0 ]; then
  echo "⚠️ 未找到 mbedtls Makefile，跳过 GCC14 fortify 修复"
fi

echo "✅ diy-3-fix_mbedtls.sh 执行完毕"
