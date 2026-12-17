#!/bin/bash
# ================================================
# diy-1-settings.sh - 系统设置
# 修改路由器的默认参数：IP、主机名、主题、镜像源、界面署名等
# 执行阶段：feeds update 之后、defconfig 之前（cwd 为 OpenWrt 源码根目录）
# ================================================

set -euo pipefail

source "$GITHUB_WORKSPACE/scripts/lib-builder-config.sh"

# ---- 读取 cfg 配置：优先读取与 config 同名的 .cfg，没有则读取 default.cfg ----
CFG_FILE="$(builder_cfg_path "${MATRIX_CONFIG}")"
load_builder_cfg "$CFG_FILE"

DEFAULT_IP_ESCAPED="$(escape_sed_replacement "$DEFAULT_IP")"
DEFAULT_THEME_ESCAPED="$(escape_sed_replacement "$DEFAULT_THEME")"
DEFAULT_HOSTNAME_ESCAPED="$(escape_sed_replacement "$DEFAULT_HOSTNAME")"
RELEASES_URL_ESCAPED="$(escape_sed_replacement "$RELEASES_URL")"
BUILDER_NAME_ESCAPED="$(escape_sed_replacement "$BUILDER_NAME")"
WIFI_SSID_ESCAPED="$(escape_sed_replacement "$WIFI_SSID")"
WIFI_PASSWORD_ESCAPED="$(escape_sed_replacement "$WIFI_PASSWORD")"

# ---- 对 find 结果批量执行 sed ----
# 不用 $(find ...)：目录被上游改名/删除时 find 无输出，sed 会以 "no input files"
# 退出 4；而 find 自己找不到目录时也会返回非 0。两者都会让 set -e 直接中断构建。
# 这里统一改成「找不到目标就告警跳过」。
patch_find() {
  local desc="$1" dir="$2" name="$3" expr="$4"
  local -a hits=()
  mapfile -t hits < <(find "$dir" -type f -name "$name" 2>/dev/null || true)
  if [ "${#hits[@]}" -eq 0 ]; then
    echo "⚠️ 未找到「${desc}」目标，跳过: ${dir} (-name ${name})"
    return 0
  fi
  local f
  for f in "${hits[@]}"; do
    sed -i "$expr" "$f"
  done
  echo "✔ ${desc}: 已处理 ${#hits[@]} 个文件"
}

# ---- 移除 luci-app-attendedsysupgrade（自编固件不适用在线升级）----
patch_find "移除 attendedsysupgrade" ./feeds/luci/collections "Makefile" "/attendedsysupgrade/d"

# ---- 修改默认 IP ----
if [ -f package/base-files/files/bin/config_generate ]; then
  sed -i "s/192\.168\.[0-9]*\.[0-9]*/${DEFAULT_IP_ESCAPED}/g" package/base-files/files/bin/config_generate
fi
patch_find "LuCI 页面 IP 引用" ./feeds/luci/modules/luci-mod-system "flash.js" \
  "s/192\.168\.[0-9]*\.[0-9]*/${DEFAULT_IP_ESCAPED}/g"

# ---- 修改默认主机名（兼容上游 ImmortalWrt / OpenWrt / LibWrt）----
if [ -f package/base-files/files/bin/config_generate ]; then
  sed -i -E "s/hostname='(ImmortalWrt|OpenWrt|LibWrt)'/hostname='${DEFAULT_HOSTNAME_ESCAPED}'/g" \
    package/base-files/files/bin/config_generate
fi

# ---- 默认时区与 NTP：编译期固化进 config_generate ----
# 注意：这里只改 config_generate 的生成模板，不静态写入 /etc/config/system；
# 否则首次开机 config_generate 会因 system 配置已存在而提前退出，
# 导致 board.d/01_leds 无法按 board_name 生成网口/WAN 灯 trigger。
CFG_GEN="package/base-files/files/bin/config_generate"
if [ -f "$CFG_GEN" ]; then
  sed -i "s/set system\.@system\[-1\]\.timezone='GMT0'/set system.@system[-1].timezone='CST-8'/" "$CFG_GEN"
  sed -i "s/set system\.@system\[-1\]\.zonename='UTC'/set system.@system[-1].zonename='Asia\/Shanghai'/" "$CFG_GEN"
  sed -i "s/add_list system\.ntp\.server='time\.apple\.com'/add_list system.ntp.server='ntp.aliyun.com'/" "$CFG_GEN"
  sed -i "s/add_list system\.ntp\.server='time1\.google\.com'/add_list system.ntp.server='time.google.com'/" "$CFG_GEN"
  sed -i "/add_list system\.ntp\.server='time\.cloudflare\.com'/d; /add_list system\.ntp\.server='pool\.ntp\.org'/d" "$CFG_GEN"
  grep -q "timezone='CST-8'" "$CFG_GEN" || {
    echo "❌ config_generate 时区固化失败"
    exit 1
  }
  grep -q "system.ntp.server='ntp.aliyun.com'" "$CFG_GEN" || {
    echo "❌ config_generate NTP 固化失败"
    exit 1
  }
  echo "✔ 时区 CST-8 / Asia/Shanghai 与 NTP（阿里 + 谷歌）已固化到 config_generate"
else
  echo "⚠️ 未找到 config_generate，跳过时区/NTP 固化"
fi

# ---- 修改默认主题 ----
patch_find "默认主题替换" ./feeds/luci/collections "Makefile" \
  "s/luci-theme-bootstrap/${DEFAULT_THEME_ESCAPED}/g"

# ---- 首次启动激活默认主题 ----
# 部分主题只注册 luci.themes 而不主动切换，
# 这里统一在首次启动时把 luci.main.mediaurlbase 指向该主题目录。
THEME_DIR="/luci-static/${DEFAULT_THEME#luci-theme-}"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/60-set-default-theme << SCRIPT
#!/bin/sh
uci -q set luci.main.mediaurlbase='${THEME_DIR}'
uci -q commit luci
exit 0
SCRIPT
chmod +x files/etc/uci-defaults/60-set-default-theme

# ---- LuCI 状态页固件版本署名 ----
BUILD_TIME=$(TZ=Asia/Shanghai date "+%Y-%m-%d %H:%M:%S")
BUILD_TIME_ESCAPED="$(escape_sed_replacement "$BUILD_TIME")"
STATUS_JS="feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/10_system.js"
if [ -f "$STATUS_JS" ]; then
  sed -i "s#_('Firmware Version'), (L\.isObject(boardinfo\.release) ? boardinfo\.release\.description + ' / ' : '') + (luciversion || ''),# \
            _('Firmware Version'),\n \
            E('span', {}, [\n \
                (L.isObject(boardinfo.release)\n \
                ? boardinfo.release.description + ' / '\n \
                : '') + (luciversion || '') + ' / ',\n \
            E('a', {\n \
                href: '${RELEASES_URL_ESCAPED}',\n \
                target: '_blank',\n \
                rel: 'noopener noreferrer'\n \
                }, [ 'Built by ${BUILDER_NAME_ESCAPED} ${BUILD_TIME_ESCAPED}' ])\n \
            ]),#" "$STATUS_JS"
fi

# ---- WiFi 默认名称和密码（NOWIFI 时跳过）----
if [ "$NOWIFI" != "true" ]; then
  WIFI_SH=$(find ./target/linux/rtl9617c/base-files/etc/uci-defaults/ -type f -name "*set-wireless.sh" 2>/dev/null || true)
  WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
  if [ -n "$WIFI_SH" ] && [ -f "$WIFI_SH" ]; then
    [ -n "$WIFI_SSID" ] && sed -i "s/BASE_SSID='.*'/BASE_SSID='${WIFI_SSID_ESCAPED}'/g" "$WIFI_SH"
    [ -n "$WIFI_PASSWORD" ] && sed -i "s/BASE_WORD='.*'/BASE_WORD='${WIFI_PASSWORD_ESCAPED}'/g" "$WIFI_SH"
  elif [ -f "$WIFI_UC" ]; then
    [ -n "$WIFI_SSID" ] && sed -i "s/ssid='.*'/ssid='${WIFI_SSID_ESCAPED}'/g" "$WIFI_UC"
    [ -n "$WIFI_PASSWORD" ] && sed -i "s/key='.*'/key='${WIFI_PASSWORD_ESCAPED}'/g" "$WIFI_UC"
    sed -i "s/country='.*'/country='CN'/g" "$WIFI_UC"
    sed -i "s/encryption='.*'/encryption='psk2+ccmp'/g" "$WIFI_UC"
  fi
fi

# ---- 强制写入基础配置 ----
append_config_once "CONFIG_PACKAGE_luci=y"
append_config_once "CONFIG_LUCI_LANG_zh_Hans=y"
append_config_once "CONFIG_PACKAGE_${DEFAULT_THEME}=y"
if [ -n "$THEME_CONFIG_PACKAGE" ]; then
  append_config_once "CONFIG_PACKAGE_${THEME_CONFIG_PACKAGE}=y"
fi
# aarch64 上 ruby 默认开启 YJIT，会拉入 rust/host 工具链，
# 而 feeds 的 rust 下载预编译 LLVM 已 404，直接导致构建失败
append_config_once "# CONFIG_RUBY_ENABLE_YJIT is not set"

# ---- 替换 apk 软件源为南京大学镜像，并删除不存在的 nss_packages 源（首次启动时执行）----
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-fix-apk-mirrors << 'SCRIPT'
#!/bin/sh
DISTFEEDS="/etc/apk/repositories.d/distfeeds.list"
if [ -f "$DISTFEEDS" ]; then
    sed -i \
      -e 's,https://downloads.immortalwrt.org,https://mirror.nju.edu.cn/immortalwrt,g' \
      -e 's,https://mirrors.vsean.net/openwrt,https://mirror.nju.edu.cn/immortalwrt,g' \
      -e 's,https://mirrors.cernet.edu.cn/immortalwrt,https://mirror.nju.edu.cn/immortalwrt,g' \
      "$DISTFEEDS"
    sed -i '/nss_packages/d' "$DISTFEEDS"
fi
exit 0
SCRIPT
chmod +x files/etc/uci-defaults/99-fix-apk-mirrors

echo "✅ diy-1-settings.sh 执行完毕"
