#!/bin/bash
# ================================================
# diy-5-openclash.sh - OpenClash 升级保留清单 + 内核打包
#
# 1) 写入 /lib/upgrade/keep.d/openclash，让 sysupgrade 备份
#    /etc/openclash 下需要跨升级保留的自定义目录。
# 2) 把 Meta 内核直接打进镜像（/etc/openclash/core/clash_meta），
#    刷机后开箱可用，不再依赖路由器直连 GitHub 下载。
#    内核下载失败只告警不中断（固件仍可正常编译）。
# ================================================

set -euo pipefail

if ! grep -q '^CONFIG_PACKAGE_luci-app-openclash=y' .config 2>/dev/null; then
  echo "ℹ️ 当前配置未启用 luci-app-openclash，跳过"
  exit 0
fi

source "$GITHUB_WORKSPACE/scripts/third-party-sources.sh"

# ---- 1. 跨升级保留清单 ----
mkdir -p files/lib/upgrade/keep.d
cat > files/lib/upgrade/keep.d/openclash <<'EOF'
/etc/openclash/custom/
/etc/openclash/config/
/etc/openclash/overwrite/
/etc/openclash/rule_provider/
EOF
echo "✔ 已写入 files/lib/upgrade/keep.d/openclash"

# ---- 2. 打包 OpenClash Meta 内核 ----
CORE_ARCH="${OPENCLASH_CORE_ARCH:-arm64}"
case "$CORE_ARCH" in
  arm64) CORE_SHA256="$OPENCLASH_CORE_SHA256_ARM64" ;;
  *)     CORE_SHA256="" ;;
esac

CORE_URL="${OPENCLASH_CORE_RAW}/${OPENCLASH_CORE_COMMIT}/${OPENCLASH_CORE_PATH}/clash-linux-${CORE_ARCH}.tar.gz"
CORE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/openclash-core.XXXXXX")"
trap 'rm -rf "$CORE_TMP"' EXIT

echo "▶️ 下载 OpenClash 内核: ${CORE_URL}"
if ! curl -fsSL --retry 3 --retry-delay 3 "$CORE_URL" -o "${CORE_TMP}/core.tar.gz"; then
  echo "::warning::OpenClash 内核下载失败，跳过打包（固件仍会编译）"
  exit 0
fi

if [ -n "$CORE_SHA256" ]; then
  actual="$(sha256sum < "${CORE_TMP}/core.tar.gz" | awk '{print $1}')"
  if [ "$actual" != "$CORE_SHA256" ]; then
    echo "::warning::OpenClash 内核校验失败（期望 ${CORE_SHA256}，实际 ${actual}），跳过打包"
    exit 0
  fi
  echo "✔ 内核 sha256 校验通过"
fi

( cd "$CORE_TMP" && tar -xzf core.tar.gz )
if [ ! -s "${CORE_TMP}/clash" ]; then
  echo "::warning::内核压缩包里没有 clash 可执行文件，跳过打包"
  exit 0
fi

mkdir -p files/etc/openclash/core
install -m 0755 "${CORE_TMP}/clash" files/etc/openclash/core/clash_meta
echo "✔ 已写入 files/etc/openclash/core/clash_meta（$(stat -c%s files/etc/openclash/core/clash_meta) 字节）"

echo "✅ diy-5-openclash.sh 执行完毕"
