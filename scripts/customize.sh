#!/bin/bash
# ================================================
# customize.sh - 修改 feeds 源（在 feeds update 之前执行）
# ================================================
#
# 说明：本仓库默认不提供 feeds.conf.default，构建沿用上游 crysister 主树的
#   feeds 列表（packages/luci/routing/telephony/video + rtl9617c + rtl9617c_toys）。
#   - 只想改 feeds 源：把 feeds.conf.default 放到仓库根目录，
#     prepare-openwrt.sh 会在 feeds update 前自动覆盖上游那份。
#   - 需要 git clone 之类的额外准备：写在本脚本里。

set -euo pipefail

# ---- 预留 feeds 自定义入口 ----
# 需要额外 feeds 时，在这里统一扩展。

echo "✅ customize.sh 执行完毕"
