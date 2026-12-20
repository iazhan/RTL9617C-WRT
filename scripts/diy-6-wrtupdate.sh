#!/bin/bash
# ================================================
# diy-6-wrtupdate.sh - 注入 wrtupdate 固件版本与默认配置
#
# 版本号来自 workflow 编译前生成的 BUILD_VERSION（北京时间 YYYYMMDDHHMMSS），
# 与 Release tag、资产时间戳保持同一来源；本地直接执行时回退为当前时间。
# 只写入 OpenWrt 树内 files/ 覆盖层，不删除或覆盖其他 files/ 内容。
# ================================================

set -euo pipefail

BUILD_VERSION="${BUILD_VERSION:-$(TZ=Asia/Shanghai date +"%Y%m%d%H%M%S")}"
if ! printf '%s' "$BUILD_VERSION" | grep -Eq '^[0-9]{14}$'; then
  echo "❌ BUILD_VERSION 格式不正确（需要 14 位 YYYYMMDDHHMMSS）: $BUILD_VERSION"
  exit 1
fi

mkdir -p files/etc files/etc/config

printf '%s\n' "$BUILD_VERSION" > files/etc/wrtupdate-version
echo "✔ 已写入 files/etc/wrtupdate-version: ${BUILD_VERSION}"

cat > files/etc/config/wrtupdate <<'WRTUPDATE_EOF'
config wrtupdate 'main'
	option scheme 'auto'
	option repo 'iazhan/RTL9617C-WRT'
	option device 'youhua_pt1500_h01_2p5g'
	option config_name 'PT1500-H01'
	option asset_match ''
	option asset_regex ''
	option manifest_name 'wrtupdate.json'
	option version_regex ''
	option checksum_files 'sha256sums_pretty.txt sha256sums.txt sha256sums SHA256SUMS'
	option require_checksum '1'
	option include_prerelease '0'
	option auto_check '1'
	option auto_download '0'
	option auto_apply '0'
	option keep_config '1'
	option allow_downgrade '0'
	option mirror ''
	option proxy ''
	option api_url ''
	option web_url ''
	option token_file ''
WRTUPDATE_EOF
echo "✔ 已写入 files/etc/config/wrtupdate（默认适配 iazhan/RTL9617C-WRT）"

echo "✅ diy-6-wrtupdate.sh 执行完毕"
