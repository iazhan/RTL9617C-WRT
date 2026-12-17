#!/bin/bash
# ============================================================
# lib-feeds.sh - 选择性安装 feeds 包
#
# 根因：
#   `./scripts/feeds install -a` 会把所有 feed 的每个包都链进源码树，
#   从而把 video/qt5、fwknop、rtl9617c qos v1/v2、openwrt-fttr 等
#   与当前设备无关、且 Config.in 存在 Kconfig 递归依赖问题的包
#   一并纳入 defconfig 扫描，直接报错中断构建。
#
# 做法：只读目标 .config 中明确选中的 CONFIG_PACKAGE_*=y/m 包名，
#   调用 `./scripts/feeds install <包名...>`；feeds 脚本会按各包
#   Makefile 的 DEPENDS 递归补齐所需依赖，未在 feeds 中的包只告警。
# ============================================================

selected_config_packages() {
  local cfg="${1:-.config}"
  [ -f "$cfg" ] || return 0

  sed -n -E 's/^CONFIG_PACKAGE_([A-Za-z0-9_.+-]+)=[ym]$/\1/p' "$cfg" | sort -u
}

install_selected_feeds() {
  local openwrt_dir="${1:-.}"
  local cfg="${openwrt_dir}/.config"

  if [ ! -f "$cfg" ]; then
    echo "❌ 找不到 ${cfg}，请先执行 load-config"
    return 1
  fi

  if ! compgen -G "${openwrt_dir}/feeds/*.index" >/dev/null; then
    echo "❌ feeds 索引不存在，请先执行 ./scripts/feeds update -a"
    return 1
  fi

  local -a pkgs=()
  mapfile -t pkgs < <(selected_config_packages "$cfg")

  if [ "${#pkgs[@]}" -eq 0 ]; then
    echo "❌ .config 中没有任何 CONFIG_PACKAGE_*=y 选择"
    return 1
  fi

  echo "▶️ 选择性安装 feeds 包（共 ${#pkgs[@]} 个）"
  (
    cd "${openwrt_dir}"
    # 未在 feeds 中的包（源码树内建包、package/ 下本地第三方包）只会有
    # WARNING: No feed for package ... found，不算错误。
    ./scripts/feeds install "${pkgs[@]}"
  )
}
