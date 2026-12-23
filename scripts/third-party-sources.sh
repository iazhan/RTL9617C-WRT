#!/bin/bash
# ================================================
# third-party-sources.sh - 第三方仓库固定版本
# ================================================
# 只保留本设备配置实际用到的第三方包，全部固定 commit 保证可复现。
#
# 注意：OpenClash 直接使用 immortalwrt/luci feed 内置的 luci-app-openclash，
# 不再从第三方仓库克隆同名包，避免重复包定义。

MAOFAN_REPO="https://github.com/huladabang/luci-theme-maofan"
MAOFAN_BRANCH="main"
MAOFAN_COMMIT="89b5af1e742555a44489b7154c128337ea28db13"

LUCKY_REPO="https://github.com/gdy666/luci-app-lucky"
LUCKY_BRANCH="main"
LUCKY_COMMIT="c1730565c6df4ab30d345cf73584f03f5cc7bc8f"

WRTUPDATE_REPO="https://github.com/iazhan/luci-app-wrtupdate"
WRTUPDATE_BRANCH="main"
WRTUPDATE_COMMIT="998cd96cbc4c79c0d3aec403042660f028173e55"

# OpenClash 的 Meta 内核（clash_meta）不在插件包里，单独放在 core 分支。
# 固定 commit + tar.gz 的 sha256，构建时直接打进镜像。
OPENCLASH_CORE_RAW="https://raw.githubusercontent.com/vernesong/OpenClash"
OPENCLASH_CORE_COMMIT="b39bb7f427773b2058e2458b05d2903165150a09"
OPENCLASH_CORE_PATH="master/meta"
OPENCLASH_CORE_SHA256_ARM64="aae510c46001b8784b1480be94c3c740db9b387e5419604abaafa4189cd99c6d"

git_sparse_clone_pinned() {
  local branch="$1"
  local repo="$2"
  local commit="$3"
  shift 3

  local repo_name="${repo##*/}"
  repo_name="${repo_name%.git}"
  local tmpdir
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/${repo_name}.XXXXXX")"

  git clone --depth=1 --branch "$branch" --single-branch --filter=blob:none --sparse "$repo" "$tmpdir"

  local current
  current="$(git -C "$tmpdir" rev-parse HEAD)"
  if [ "$current" != "$commit" ]; then
    git -C "$tmpdir" fetch --depth=1 origin "$commit"
    git -C "$tmpdir" checkout -q "$commit"
  fi

  git -C "$tmpdir" sparse-checkout set "$@"
  mkdir -p package
  local path
  for path in "$@"; do
    rm -rf "package/${path##*/}"
    mv -f "$tmpdir/$path" package/
  done
  rm -rf "$tmpdir"
}

emit_third_party_markdown() {
  cat <<EOF
## 🧩 第三方组件

随固件编译的第三方组件：

- \`luci-theme-maofan\`: [huladabang/luci-theme-maofan@${MAOFAN_COMMIT}](https://github.com/huladabang/luci-theme-maofan/commit/${MAOFAN_COMMIT})
- \`luci-app-maofan\`: [huladabang/luci-theme-maofan@${MAOFAN_COMMIT}](https://github.com/huladabang/luci-theme-maofan/commit/${MAOFAN_COMMIT})
- \`maofan-data\`: [huladabang/luci-theme-maofan@${MAOFAN_COMMIT}](https://github.com/huladabang/luci-theme-maofan/commit/${MAOFAN_COMMIT})
- \`maofan-stun\`: [huladabang/luci-theme-maofan@${MAOFAN_COMMIT}](https://github.com/huladabang/luci-theme-maofan/commit/${MAOFAN_COMMIT})
- \`luci-app-lucky\` / \`lucky\`: [gdy666/luci-app-lucky@${LUCKY_COMMIT}](https://github.com/gdy666/luci-app-lucky/commit/${LUCKY_COMMIT})
- \`wrtupdate\` / \`luci-app-wrtupdate\`: [iazhan/luci-app-wrtupdate@${WRTUPDATE_COMMIT}](https://github.com/iazhan/luci-app-wrtupdate/commit/${WRTUPDATE_COMMIT})
- \`clash_meta\`（OpenClash Meta 内核）: [vernesong/OpenClash@${OPENCLASH_CORE_COMMIT}](https://github.com/vernesong/OpenClash/commit/${OPENCLASH_CORE_COMMIT})
- \`luci-app-openclash\`: 使用上游 \`immortalwrt/luci\` feed 内置包
EOF
}
