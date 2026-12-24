#!/bin/bash
# ================================================
# third-party-sources.sh - 第三方仓库固定版本
# ================================================
# 注意：Nikki 三件套（luci-app-nikki / nikki / mihomo-meta）统一来自
# nikkinikki-org/OpenWrt-nikki，不再使用 OpenClash。

MAOFAN_REPO="https://github.com/huladabang/luci-theme-maofan"
MAOFAN_BRANCH="main"
MAOFAN_COMMIT="89b5af1e742555a44489b7154c128337ea28db13"

LUCKY_REPO="https://github.com/gdy666/luci-app-lucky"
LUCKY_BRANCH="main"
LUCKY_COMMIT="c1730565c6df4ab30d345cf73584f03f5cc7bc8f"

WRTUPDATE_REPO="https://github.com/iazhan/luci-app-wrtupdate"
WRTUPDATE_BRANCH="main"
WRTUPDATE_COMMIT="91b9c08290991365590d4fa2043526ceaa1065cc"

LAN_WAKE_REPO="https://github.com/adminchenyu/LAN-Wake"
LAN_WAKE_BRANCH="main"
LAN_WAKE_COMMIT="893805ee2f57b4490cc38e0abfd1aa45f362a958"

NIKKI_REPO="https://github.com/nikkinikki-org/OpenWrt-nikki"
NIKKI_BRANCH="main"
NIKKI_COMMIT="2f47af550bc2562f103b4966f494e456b0e0b931"

clone_pinned_repo() {
  local repo="$1"
  local branch="$2"
  local commit="$3"
  local dest="$4"

  rm -rf "$dest"
  git clone --depth=1 --branch "$branch" --single-branch "$repo" "$dest"

  local current
  current="$(git -C "$dest" rev-parse HEAD)"
  if [ "$current" != "$commit" ]; then
    git -C "$dest" fetch --depth=1 origin "$commit"
    git -C "$dest" checkout -q "$commit"
  fi
}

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
- \`luci-app-lan-wake\`: [adminchenyu/LAN-Wake@${LAN_WAKE_COMMIT}](https://github.com/adminchenyu/LAN-Wake/commit/${LAN_WAKE_COMMIT})
- \`nikki\` / \`luci-app-nikki\` / \`mihomo-meta\`: [nikkinikki-org/OpenWrt-nikki@${NIKKI_COMMIT}](https://github.com/nikkinikki-org/OpenWrt-nikki/commit/${NIKKI_COMMIT})
- \`mihomo\`（Nikki 使用的 Meta 内核，源码编译，版本由固定 commit 内 \`mihomo-meta/Makefile\` 决定）: [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo)
EOF
}
