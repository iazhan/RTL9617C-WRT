#!/bin/bash
# ================================================
# diy-2-packages.sh - 准备第三方软件包与上游包修复
#
# 注意：不再在脚本结尾执行 `./scripts/feeds install -a`。
#   选择性 feeds 安装统一由 prepare-openwrt.sh install-feeds 完成，
#   避免把 rtl9617c feed 的 qos v1/v2、fttr 及 video/qt5 等无关包
#   链入源码树，触发 Kconfig 递归依赖错误。
# ================================================

set -euo pipefail

source "$GITHUB_WORKSPACE/scripts/third-party-sources.sh"

echo "▶️ 拉取固定 commit 的第三方包到 package/"

# ---- 默认主题 MaoFan 套件（固定 commit 稀疏克隆）----
git_sparse_clone_pinned "$MAOFAN_BRANCH" "$MAOFAN_REPO" "$MAOFAN_COMMIT" \
  packages/luci-theme-maofan packages/luci-app-maofan packages/maofan-data packages/maofan-stun

# ---- Lucky（固定 commit 稀疏克隆）----
git_sparse_clone_pinned "$LUCKY_BRANCH" "$LUCKY_REPO" "$LUCKY_COMMIT" \
  luci-app-lucky lucky

# ---- wrtupdate 在线升级插件（固定 commit 稀疏克隆）----
git_sparse_clone_pinned "$WRTUPDATE_BRANCH" "$WRTUPDATE_REPO" "$WRTUPDATE_COMMIT" \
  wrtupdate luci-app-wrtupdate

# ---- 局域网设备唤醒（LAN-Wake，固定 commit）----
mkdir -p package
clone_pinned_repo "$LAN_WAKE_REPO" "$LAN_WAKE_BRANCH" "$LAN_WAKE_COMMIT" package/luci-app-lan-wake
# 上游 po 目录仍为 zh-cn，新版 LuCI 只识别 po/zh_Hans（包名仍映射为 luci-i18n-lan-wake-zh-cn）
if [ -d package/luci-app-lan-wake/po/zh-cn ] && [ ! -d package/luci-app-lan-wake/po/zh_Hans ]; then
  mv package/luci-app-lan-wake/po/zh-cn package/luci-app-lan-wake/po/zh_Hans
fi

# ---- Nikki（mihomo 透明代理，固定 commit 稀疏克隆）----
# luci-app-nikki/po 会自动生成 luci-i18n-nikki-zh-cn；mihomo-meta 从源码编译内核。
git_sparse_clone_pinned "$NIKKI_BRANCH" "$NIKKI_REPO" "$NIKKI_COMMIT" \
  nikki luci-app-nikki mihomo-meta
# 默认 GeoIP/GeoSite 下载走 jsDelivr 镜像，避免首次启动直连 GitHub 超时（国内网络）
if ! grep -q "geosite_url" package/nikki/files/nikki.conf; then
  GEOX_BASE="https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release"
  sed -i "s|^\(.*option 'dns_listen' '[^']*'\)\$|\1\n  option 'geosite_url' '${GEOX_BASE}/geosite.dat'\n  option 'geoip_mmdb_url' '${GEOX_BASE}/country.mmdb'\n  option 'geoip_dat_url' '${GEOX_BASE}/geoip.metadb'\n  option 'geoip_asn_url' '${GEOX_BASE}/GeoLite2-ASN.mmdb'|" package/nikki/files/nikki.conf
fi

# ---- 已知上游包修复（全部带版本/存在性守卫，上游已修复则不改）----

# 1) ttyd 1.7.7 + libwebsockets 5.1.0：server.c 中 lws_service(context, 0)
#    在 5.1 下立即返回导致 ttyd 启动后马上退出。
TTYD_DIR="feeds/packages/utils/ttyd"
if [ -f "${TTYD_DIR}/Makefile" ] && grep -Eq '^PKG_VERSION:=1\.7\.7[[:space:]]*$' "${TTYD_DIR}/Makefile"; then
  if [ ! -f "${TTYD_DIR}/patches/999-fix-libwebsockets-5.1-uv-loop.patch" ]; then
    mkdir -p "${TTYD_DIR}/patches"
    cat > "${TTYD_DIR}/patches/999-fix-libwebsockets-5.1-uv-loop.patch" << 'EOF'
--- a/src/server.c
+++ b/src/server.c
@@ -610,7 +610,7 @@ int main(int argc, char **argv) {
     uv_signal_start(&signals[i], signal_cb, sig_nums[i]);
   }
 
-  lws_service(context, 0);
+  uv_run(server->loop, UV_RUN_DEFAULT);
 
   for (int i = 0; i < sig_count; i++) {
     uv_signal_stop(&signals[i]);
EOF
    echo "✔ 已添加 ttyd 1.7.7 libwebsockets 5.1 兼容补丁"
  else
    echo "ℹ️ ttyd 兼容补丁已存在，跳过"
  fi
fi

# 2) gnutls 关闭 TPM2 自动探测，避免引入未声明的 TSS2 依赖（上游已加则不重复）
GNUTLS_MK="feeds/packages/libs/gnutls/Makefile"
if [ -f "${GNUTLS_MK}" ] && ! grep -q -- '--without-tpm2' "${GNUTLS_MK}"; then
  sed -i '/include \$(INCLUDE_DIR)\/package\.mk/a CONFIGURE_ARGS += --without-tpm2' "${GNUTLS_MK}"
  echo "✔ 已为 gnutls 添加 --without-tpm2"
fi

echo "✅ diy-2-packages.sh 执行完毕"
