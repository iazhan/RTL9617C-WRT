#!/bin/bash
# ================================================
# diy-6-wrtupdate.sh - 注入 wrtupdate 固件版本与默认配置
#
# 版本号来自 workflow 编译前生成的 BUILD_VERSION（北京时间 YYYYMMDDHHMMSS），
# 与 Release tag、资产时间戳保持同一来源；本地直接执行时回退为当前时间。
#
# 预配置优先级（高 -> 低）：
#   1. 环境变量 WRTUPDATE_*（可在 workflow 中覆盖）
#   2. configs/<配置名>.wrtupdate.conf（KEY=VALUE）
#   3. 本脚本内默认值
#
# 只写入 OpenWrt 树内 files/ 覆盖层，不删除或覆盖其他 files/ 内容。
# ================================================

set -euo pipefail

WORKSPACE_DIR="${GITHUB_WORKSPACE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CONFIG_NAME="${MATRIX_CONFIG:-${CONFIG_NAME:-default}}"
WRTUPDATE_CONF="${WRTUPDATE_PRECONF:-${WORKSPACE_DIR}/configs/${CONFIG_NAME}.wrtupdate.conf}"

# 读取 KEY=VALUE 预配置文件；只接受 WRTUPDATE_* 变量，已存在的环境变量优先。
load_wrtupdate_conf() {
  local file="$1" line key val lineno=0
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    line="${line%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -z "$line" ] && continue
    case "$line" in \#*) continue ;; esac
    if [[ "$line" != *=* ]]; then
      echo "❌ ${file}:${lineno} 格式错误（需要 KEY=VALUE）: $line" >&2
      exit 1
    fi
    key="${line%%=*}"
    val="${line#*=}"
    key="${key#"${key%%[![:space:]]*}"}"
    key="${key%"${key##*[![:space:]]}"}"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    if [[ ! "$key" =~ ^WRTUPDATE_[A-Z0-9_]+$ ]]; then
      echo "❌ ${file}:${lineno} 不支持的变量名: ${key}" >&2
      exit 1
    fi
    if [[ "$val" =~ ^\"(.*)\"$ ]]; then
      val="${BASH_REMATCH[1]}"
    elif [[ "$val" =~ ^\'(.*)\'$ ]]; then
      val="${BASH_REMATCH[1]}"
    fi
    if [ -z "${!key+x}" ]; then
      printf -v "$key" '%s' "$val"
    fi
  done < "$file"
}

normalize_bool() {
  local name="$1" value="$2"
  case "${value,,}" in
    1|true|yes|on) printf '1' ;;
    0|false|no|off) printf '0' ;;
    *)
      echo "❌ ${name} 必须为 0/1（true/false/yes/no/on/off 也接受）: ${value}" >&2
      return 1
      ;;
  esac
}

uci_quote() {
  local v="$1"
  v="${v//\'/\'\\\'\'}"
  printf '%s' "$v"
}

if [ -f "$WRTUPDATE_CONF" ]; then
  load_wrtupdate_conf "$WRTUPDATE_CONF"
  echo "✔ 已加载 wrtupdate 预配置: ${WRTUPDATE_CONF}"
fi

BUILD_VERSION="${BUILD_VERSION:-$(TZ=Asia/Shanghai date +"%Y%m%d%H%M%S")}"
if ! printf '%s' "$BUILD_VERSION" | grep -Eq '^[0-9]{14}$'; then
  echo "❌ BUILD_VERSION 格式不正确（需要 14 位 YYYYMMDDHHMMSS）: $BUILD_VERSION"
  exit 1
fi

# 仓库默认值（改动仓库名/设备时改这里或使用预配置文件）
WRTUPDATE_REPO="${WRTUPDATE_REPO-iazhan/RTL9617C-WRT}"
WRTUPDATE_DEVICE="${WRTUPDATE_DEVICE-youhua_pt1500_h01_2p5g}"
WRTUPDATE_CONFIG_NAME="${WRTUPDATE_CONFIG_NAME-PT1500-H01}"

WRTUPDATE_SCHEME="${WRTUPDATE_SCHEME:-auto}"
WRTUPDATE_ASSET_MATCH="${WRTUPDATE_ASSET_MATCH:-}"
WRTUPDATE_ASSET_REGEX="${WRTUPDATE_ASSET_REGEX:-}"
WRTUPDATE_MANIFEST_NAME="${WRTUPDATE_MANIFEST_NAME:-wrtupdate.json}"
WRTUPDATE_VERSION_REGEX="${WRTUPDATE_VERSION_REGEX:-}"
WRTUPDATE_CHECKSUM_FILES="${WRTUPDATE_CHECKSUM_FILES:-sha256sums_pretty.txt sha256sums.txt sha256sums SHA256SUMS}"
WRTUPDATE_REQUIRE_CHECKSUM="${WRTUPDATE_REQUIRE_CHECKSUM:-1}"
WRTUPDATE_INCLUDE_PRERELEASE="${WRTUPDATE_INCLUDE_PRERELEASE:-0}"
WRTUPDATE_AUTO_CHECK="${WRTUPDATE_AUTO_CHECK:-1}"
WRTUPDATE_AUTO_DOWNLOAD="${WRTUPDATE_AUTO_DOWNLOAD:-0}"
WRTUPDATE_AUTO_APPLY="${WRTUPDATE_AUTO_APPLY:-0}"
WRTUPDATE_KEEP_CONFIG="${WRTUPDATE_KEEP_CONFIG:-1}"
WRTUPDATE_ALLOW_DOWNGRADE="${WRTUPDATE_ALLOW_DOWNGRADE:-0}"
WRTUPDATE_MIRROR_MODE="${WRTUPDATE_MIRROR_MODE:-auto}"
WRTUPDATE_MIRROR_PRESET="${WRTUPDATE_MIRROR_PRESET:-}"
WRTUPDATE_MIRROR="${WRTUPDATE_MIRROR:-}"
WRTUPDATE_PROXY="${WRTUPDATE_PROXY:-}"
WRTUPDATE_API_URL="${WRTUPDATE_API_URL:-}"
WRTUPDATE_WEB_URL="${WRTUPDATE_WEB_URL:-}"
WRTUPDATE_TOKEN_FILE="${WRTUPDATE_TOKEN_FILE:-}"

# 校验配置
if [[ ! "$WRTUPDATE_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo "❌ WRTUPDATE_REPO 必须为 owner/repo 形式: ${WRTUPDATE_REPO}" >&2
  exit 1
fi
case "$WRTUPDATE_SCHEME" in
  auto|filename|manifest|regex) ;;
  *) echo "❌ WRTUPDATE_SCHEME 必须为 auto/filename/manifest/regex: ${WRTUPDATE_SCHEME}" >&2; exit 1 ;;
esac
case "$WRTUPDATE_MIRROR_MODE" in
  auto|direct|preset|custom) ;;
  *) echo "❌ WRTUPDATE_MIRROR_MODE 必须为 auto/direct/preset/custom: ${WRTUPDATE_MIRROR_MODE}" >&2; exit 1 ;;
esac
case "$WRTUPDATE_MIRROR_PRESET" in
  ''|ghproxy|ghfast|mirror-ghproxy|moeyy) ;;
  *) echo "❌ WRTUPDATE_MIRROR_PRESET 不是内置镜像: ${WRTUPDATE_MIRROR_PRESET}" >&2; exit 1 ;;
esac
if [ "$WRTUPDATE_MIRROR_MODE" = "preset" ] && [ -z "$WRTUPDATE_MIRROR_PRESET" ]; then
  echo "❌ preset 模式必须设置 WRTUPDATE_MIRROR_PRESET" >&2
  exit 1
fi
if [ -n "$WRTUPDATE_MIRROR" ] && [[ ! "$WRTUPDATE_MIRROR" =~ ^https://[^[:space:]]+$ ]]; then
  echo "❌ WRTUPDATE_MIRROR 必须为 https:// 开头的前缀或模板: ${WRTUPDATE_MIRROR}" >&2
  exit 1
fi
if [ "$WRTUPDATE_MIRROR_MODE" = "custom" ] && [ -z "$WRTUPDATE_MIRROR" ]; then
  echo "❌ custom 模式必须设置 WRTUPDATE_MIRROR" >&2
  exit 1
fi

WRTUPDATE_REQUIRE_CHECKSUM="$(normalize_bool WRTUPDATE_REQUIRE_CHECKSUM "$WRTUPDATE_REQUIRE_CHECKSUM")"
WRTUPDATE_INCLUDE_PRERELEASE="$(normalize_bool WRTUPDATE_INCLUDE_PRERELEASE "$WRTUPDATE_INCLUDE_PRERELEASE")"
WRTUPDATE_AUTO_CHECK="$(normalize_bool WRTUPDATE_AUTO_CHECK "$WRTUPDATE_AUTO_CHECK")"
WRTUPDATE_AUTO_DOWNLOAD="$(normalize_bool WRTUPDATE_AUTO_DOWNLOAD "$WRTUPDATE_AUTO_DOWNLOAD")"
WRTUPDATE_AUTO_APPLY="$(normalize_bool WRTUPDATE_AUTO_APPLY "$WRTUPDATE_AUTO_APPLY")"
WRTUPDATE_KEEP_CONFIG="$(normalize_bool WRTUPDATE_KEEP_CONFIG "$WRTUPDATE_KEEP_CONFIG")"
WRTUPDATE_ALLOW_DOWNGRADE="$(normalize_bool WRTUPDATE_ALLOW_DOWNGRADE "$WRTUPDATE_ALLOW_DOWNGRADE")"

for _var in WRTUPDATE_REPO WRTUPDATE_DEVICE WRTUPDATE_CONFIG_NAME WRTUPDATE_SCHEME \
  WRTUPDATE_ASSET_MATCH WRTUPDATE_ASSET_REGEX WRTUPDATE_MANIFEST_NAME WRTUPDATE_VERSION_REGEX \
  WRTUPDATE_CHECKSUM_FILES WRTUPDATE_MIRROR_PRESET WRTUPDATE_MIRROR WRTUPDATE_PROXY \
  WRTUPDATE_API_URL WRTUPDATE_WEB_URL WRTUPDATE_TOKEN_FILE; do
  if [[ "${!_var}" == *$'\n'* ]]; then
    echo "❌ ${_var} 不能包含换行" >&2
    exit 1
  fi
done

mkdir -p files/etc files/etc/config

printf '%s\n' "$BUILD_VERSION" > files/etc/wrtupdate-version
echo "✔ 已写入 files/etc/wrtupdate-version: ${BUILD_VERSION}"

cat > files/etc/config/wrtupdate <<WRTUPDATE_EOF
config wrtupdate 'main'
	option scheme '$(uci_quote "$WRTUPDATE_SCHEME")'
	option repo '$(uci_quote "$WRTUPDATE_REPO")'
	option device '$(uci_quote "$WRTUPDATE_DEVICE")'
	option config_name '$(uci_quote "$WRTUPDATE_CONFIG_NAME")'
	option asset_match '$(uci_quote "$WRTUPDATE_ASSET_MATCH")'
	option asset_regex '$(uci_quote "$WRTUPDATE_ASSET_REGEX")'
	option manifest_name '$(uci_quote "$WRTUPDATE_MANIFEST_NAME")'
	option version_regex '$(uci_quote "$WRTUPDATE_VERSION_REGEX")'
	option checksum_files '$(uci_quote "$WRTUPDATE_CHECKSUM_FILES")'
	option require_checksum '$(uci_quote "$WRTUPDATE_REQUIRE_CHECKSUM")'
	option include_prerelease '$(uci_quote "$WRTUPDATE_INCLUDE_PRERELEASE")'
	option auto_check '$(uci_quote "$WRTUPDATE_AUTO_CHECK")'
	option auto_download '$(uci_quote "$WRTUPDATE_AUTO_DOWNLOAD")'
	option auto_apply '$(uci_quote "$WRTUPDATE_AUTO_APPLY")'
	option keep_config '$(uci_quote "$WRTUPDATE_KEEP_CONFIG")'
	option allow_downgrade '$(uci_quote "$WRTUPDATE_ALLOW_DOWNGRADE")'
	option mirror_mode '$(uci_quote "$WRTUPDATE_MIRROR_MODE")'
	option mirror_preset '$(uci_quote "$WRTUPDATE_MIRROR_PRESET")'
	option mirror '$(uci_quote "$WRTUPDATE_MIRROR")'
	option proxy '$(uci_quote "$WRTUPDATE_PROXY")'
	option api_url '$(uci_quote "$WRTUPDATE_API_URL")'
	option web_url '$(uci_quote "$WRTUPDATE_WEB_URL")'
	option token_file '$(uci_quote "$WRTUPDATE_TOKEN_FILE")'
WRTUPDATE_EOF
echo "✔ 已写入 files/etc/config/wrtupdate（仓库 ${WRTUPDATE_REPO}，设备 ${WRTUPDATE_DEVICE}）"

echo "✅ diy-6-wrtupdate.sh 执行完毕"
