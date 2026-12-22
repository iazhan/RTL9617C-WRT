# RTL9617C-WRT

友华 **PT1500-H01 2.5G**（Realtek RTL9617C / Taurus，四核 Cortex-A55，Linux 6.18）ImmortalWrt 云编译仓库。

基于 `crysister/rtl9617c-immortalwrt` 源码与 `crysister/rtl9617c-packages` 软件源，通过 GitHub Actions 在 Ubuntu 24.04 上自动构建并发布固件。仓库本身不存放 OpenWrt 源码，只保存编译配置、预处理脚本与工作流。

## 设备与上游

| 项目 | 内容 |
| --- | --- |
| 设备 | 友华 PT1500-H01 2.5G（纯有线，无 Wi-Fi、无 FXS 电话口） |
| Profile | `youhua_pt1500_h01_2p5g` |
| 平台 | `rtl9617c / generic`（RTL9617C / Taurus，ARM64） |
| 上游源码 | [`crysister/rtl9617c-immortalwrt`](https://github.com/crysister/rtl9617c-immortalwrt) (`master`) |
| 上游软件源 | [`crysister/rtl9617c-packages`](https://github.com/crysister/rtl9617c-packages)、`crysister/rtl9617c-toys` |
| 默认配置 | `configs/PT1500-H01.config` + `configs/PT1500-H01.cfg` |
| 产物 | `*-squashfs-sysupgrade.itb`（正式固件）、`*-initramfs-recovery.itb`（RAM 救援镜像） |

## 定位与内置清单

定位：**光猫 + 主路由一体机**，同时兼容切换为**纯桥接光猫**使用（默认 4 个 LAN 口为 `br-lan`，`pon0` 为 `wan`；纯有线，无 Wi-Fi、无 FXS 电话口）。

| 分类 | 已内置组件 | 说明 |
| --- | --- | --- |
| 底层优化 | `Linux 6.18`、`-O2 -pipe -mcpu=cortex-a55` | 针对 RTL9617C 真实四核 Cortex-A55 优化，保留 `aarch64_cortex-a53` 以兼容官方软件源 |
| 光猫核心 | `rtl9617c-pon-control` + `luci-app-rtl9617c-pon`（含中文包） | 10G-EPON（非对称）/ XG-PON 认证、LOID/SN、A2h 光功率 DDMI 遥测、CPU 动态调频 |
| 硬件加速 | `rtl9617c-pe-offload` + `kmod-rtl9617c-pe` + `luci-app-rtl9617c-pe`（含中文包） | 唤醒双核 800 MHz Taroko MIPS PE 协处理器，`pe-offload.bin` 全源码实时编译，空闲自动关钟省电 |
| 智能硬件流控 v2 | `luci-app-rtl9617c-qos-v2` + `kmod-rtl9617c-dpi`（含中文包） | 首包七层 DPI（TLS/QUIC SNI、OpenAppFilter、反 BT）、8-VoQ / WRED / POL2 硬件流控、VPN 硬件加速、流量镜像、防火墙 |
| 硬件加密 | 内核内建 `CONFIG_CRYPTO_DEV_REALTEK_TAURUS`、`CONFIG_CRYPTO_AES_ARM64`、`CONFIG_CRYPTO_AES_ARM64_CE` | 编译期与编译后双重校验，AES 硬件加密不占主核 |
| 界面与主题 | `luci` + `luci-ssl`、`luci-theme-maofan`、`luci-app-maofan` / `maofan-data` / `maofan-stun`、`luci-theme-bootstrap`、`default-settings`、`zoneinfo-asia` | 简体中文，默认 MaoFan（固定 commit，首次启动自动激活），Bootstrap 备用；状态页显示构建署名 |
| 时区 / 面板灯 | `config_generate` 固化 `CST-8` / `Asia/Shanghai`、`ntp.aliyun.com` + `time.google.com`；`board.d/01_leds` | 不静态写入 `/etc/config/system`，由 `board_name` 自动生成 WAN + LAN2/3/4 网口灯 trigger（2.5G LAN1 灯由 RTL8221B 硬件驱动） |
| 透明代理 / 内网穿透 | `luci-app-openclash`（上游 feed 内置）+ `clash_meta` 内核、`lucky` + `luci-app-lucky` | OpenClash 开箱可用，Meta 内核打包进镜像（下载失败仅告警）；Lucky 固定 commit |
| 常用工具 | `ttyd` / `luci-app-ttyd`、`luci-app-upnp`、`watchcat` / `luci-app-watchcat`、`luci-app-autoreboot`、`luci-app-wol`、`curl`、`iperf3`、`ethtool-full`、`htop`、`tcpdump-mini`、`openssh-sftp-server` | 中文语言包、UPnP、断网守护、定时重启、网络唤醒、2.5G 测速与 SFTP 支持 |
| 纯有线（NOWIFI） | `NOWIFI=true`、`diy-4-nowifi.sh`、`post-defconfig` | defconfig 前后两阶段剔除无线包与残留，清理 `/etc/config/wireless` 与 LuCI 无线菜单 |
| 第三方组件 | MaoFan、Lucky、wrtupdate、OpenClash Meta 内核 | 仓库地址、分支与固定 commit 统一维护在 `scripts/third-party-sources.sh`；固定 commit 保证可复现，支持自动升级 PR（OpenClash Meta 内核需同步 sha256，保持人工升级） |
| 在线固件升级 | `luci-app-wrtupdate` + `wrtupdate`（固定 commit） | 通用插件，默认 `scheme=auto` 适配本仓库 Release；菜单 **系统 → 固件在线升级**，默认仅检查/下载/校验，不自动刷写 |

## 两个关键构建约束

1. **只用 `make defconfig`**：OpenWrt 构建系统没有 `olddefconfig` 目标。`make olddefconfig` 会命中万能规则并进入交互式 `menuconfig`，在无 TTY 的 CI 环境中直接以 `Error opening terminal: unknown.` 失败。本仓库所有 workflow 均使用 `make defconfig`。
2. **不要执行 `./scripts/feeds install -a`**：全量安装会把所有 feed 的全部包都链入源码树，其中与本设备无关的 `video/qt5`、`fwknop`、`rtl9617c qos v1/v2`、`openwrt-fttr` 等包的 Config.in 存在 Kconfig 递归依赖问题，`defconfig` 阶段会直接报错。本仓库的处理方式：
   - `./scripts/feeds update -a` 只拉取 feed 源码并生成索引；
   - `scripts/lib-feeds.sh` 从当前 `.config` 提取选中的 `CONFIG_PACKAGE_*=y/m`，仅对这些包执行 `./scripts/feeds install <pkg...>`，依赖由 feeds 脚本按 `DEPENDS` 递归补齐；
   - `validate-configs.yml` 设有回归检查，阻止 `feeds install -a` / `make olddefconfig` 再次进入脚本或工作流。

## 其他已固化的修复

- aarch64 上 `# CONFIG_RUBY_ENABLE_YJIT is not set`，避免拉入 `rust/host` 因预编译 LLVM 404 导致失败（配置与 `diy-1-settings.sh` 双重保证）
- `ttyd 1.7.7 + libwebsockets 5.1` 的 `lws_service` 立即返回问题（`diy-2-packages.sh` 自动加补丁，带版本守卫）
- `mbedtls` 在 GCC14 + musl fortify 下的 `memset` 内联失败（`diy-3-fix_mbedtls.sh`，文件不存在时告警跳过）
- 编译后 `scripts/verify-build.sh` 校验：
  - `*-squashfs-sysupgrade.itb`、`*-initramfs-recovery.itb`、manifest 存在
  - manifest 包含核心包与配置启用的可选包
  - 内核 `.config` 包含 AES 硬件加密符号
  - `build_dir` 中存在源码编译的 `pe-offload.bin` 且不超过 32 KiB

## 在线固件升级（wrtupdate）

本仓库通过固定 commit 的通用插件 [`iazhan/luci-app-wrtupdate`](https://github.com/iazhan/luci-app-wrtupdate) 提供 **系统 → 固件在线升级** 页面（需要先把该插件仓库推送到 GitHub，CI 按 `scripts/third-party-sources.sh` 中固定的 commit 稀疏克隆 `wrtupdate` 与 `luci-app-wrtupdate` 到 `package/`）。

- 默认配置由 `scripts/diy-6-wrtupdate.sh` 写入 OpenWrt 树 `files/` 覆盖层：
  - `/etc/wrtupdate-version`：编译前统一生成的 `BUILD_VERSION`（北京时间 `YYYYMMDDHHMMSS`）
  - `/etc/config/wrtupdate`：默认 `scheme=auto`、`repo=iazhan/RTL9617C-WRT`、`device=youhua_pt1500_h01_2p5g`、`config_name=PT1500-H01`、`mirror_mode=auto`、`auto_check=1`、`auto_download=0`、`auto_apply=0`
- 编译期预配置：可编辑 `configs/PT1500-H01.wrtupdate.conf`（或通过环境变量 `WRTUPDATE_*` 覆盖，优先级：环境变量 > 配置文件 > 脚本默认值）预置仓库地址、设备标识、配置名称、镜像模式、自动检查等；`diy-6-wrtupdate.sh` 会校验后写入 `/etc/config/wrtupdate`，用户仍可在页面“升级设置”修改
- 版本来源统一：编译前只生成一次 `BUILD_VERSION`，同时用于 `/etc/wrtupdate-version`、Release tag（`PT1500-H01-YYYY.MM.DD-HH-MM`）和资产时间戳（`YYYYMMDD_HHMMSS`）。
- Release 仍保留 `sha256sums_pretty.txt`；并额外生成可选的 `wrtupdate.json` 清单（指向正式 `sysupgrade` 资产，不是硬依赖，缺失时插件自动回退 filename 方案）。
- OTA 资产只认正式 `*-squashfs-sysupgrade.itb`；`*-initramfs-recovery.itb` 会被插件按 `initramfs`/`recovery` 关键词拒绝。
- 默认禁止自动刷写与降级；`auto_apply` 如需开启必须显式配置，且仍完整执行设备匹配、SHA-256 校验与 `sysupgrade -T`；不会修改 `/lib/upgrade/keep.d/*`，也不依赖 eMMC 分区或 `/mnt/fwstore`。
- 页面提供 10 列响应式布局、下载/升级进度与倒计时、操作期间按钮锁定与失败恢复、记住上次固件名与多关键词模糊搜索、系统备份下载（`sysupgrade --create-backup`）、中英文切换以及逐项配置说明。

详细配置、manifest 格式与故障排查见插件仓库 `README.md`。

## 工作流说明

| 工作流 | 文件 | 作用 |
| --- | --- | --- |
| 自动编译 | `.github/workflows/build-openwrt.yml` | 代码变更后自动构建，支持矩阵遍历 `configs/*.config`；PR 只编译不出 Release |
| 手动编译 | `.github/workflows/manual-build.yml` | 在 Actions 页面手动指定配置名称进行构建 |
| 上游更新检查 | `.github/workflows/check-update.yml` | 检查 `crysister/rtl9617c-immortalwrt` 是否有新提交 |
| 定时触发 | `.github/workflows/schedule-build.yml` | 配合仓库变量按计划触发构建 |
| 配置校验 | `.github/workflows/validate-configs.yml` | 校验 `.config`、`.cfg`、脚本命名 / 语法与禁用命令 |
| 第三方组件升级 | `.github/workflows/update-third-party.yml` | 定时检查 `scripts/third-party-sources.sh` 对应上游分支，有更新时创建 PR 并启用 auto-merge |
| 合并后触发编译 | `.github/workflows/trigger-build-after-merge.yml` | `auto/third-party-*` PR 合并后显式触发 `build-openwrt.yml` |

### 第三方组件自动升级配置

`update-third-party.yml` 启动 auto-merge 前需要仓库完成以下设置：

1. 在 **Settings → Secrets and variables → Actions** 新增 Secret：`THIRD_PARTY_UPDATE_TOKEN`。使用 Fine-grained PAT，至少授予本仓库 **Contents** 与 **Pull requests** 的读写权限。
2. 在 **Settings → General** 勾选 **Allow auto-merge**。
3. 为 `main` 配置 Ruleset，要求 `validate-configs` 与 PR 编译检查通过后再合并；未配置 required checks 时 auto-merge 会不等校验直接合并。
4. auto-merge 合并后由 `trigger-build-after-merge.yml` 通过 `workflow_dispatch` 显式触发 `build-openwrt.yml`，不依赖 `GITHUB_TOKEN` 产生的 push 事件。

自动升级只处理同时定义了 `*_REPO` / `*_BRANCH` / `*_COMMIT` 的组件（MaoFan、Lucky、wrtupdate）。`OPENCLASH_CORE_COMMIT` 因为还绑定了 `OPENCLASH_CORE_SHA256_ARM64`，不在自动升级范围内，需要人工同步 commit 与 sha256。

### 分支保护与 PR 流程

`main` 分支建议配置 Ruleset 保护，要求以下两个 required checks：

- `validate`（`Validate Configs & Scripts`）
- `编译 PT1500-H01`（`Build ImmortalWrt` 中的实际编译任务）

注意：

- **不能直接 push 到 `main`**：Bypass list 为空时，直接推送会被 GitHub 拒绝（`GH013: required status checks are expected`），管理员也一样。
- 正确流程：从 `main` 新建分支 → 提交并 push 分支 → 开 PR → 等待 `validate` 与 PR 编译通过 → 合并。PR 上的 `build-openwrt.yml` 只编译校验，不会发布 Release；合并到 `main` 后才走正常构建/发布流程。
- 合并后如果 push 事件没有触发编译（例如使用 `GITHUB_TOKEN` 合并），或走的是 `auto/third-party-*` 自动升级 PR，则通过 `trigger-build-after-merge.yml` 或手动执行 `gh workflow run build-openwrt.yml --ref main` 显式触发。
- 只有管理员在 Ruleset 的 **Bypass list** 中显式加入账号或角色后，才允许绕过检查直接推送 `main`。

## 目录结构

```text
.
├─ .github/workflows/
│  ├─ build-openwrt.yml      # push/PR/手动：矩阵编译、硬性校验、发布 Release
│  ├─ manual-build.yml       # 手动指定 config_name 编译（含可选 tmate 调试）
│  ├─ check-update.yml       # 每 6 小时检查上游新提交并触发编译（状态存 Actions Cache）
│  ├─ schedule-build.yml     # 定时触发（需仓库变量 ENABLE_SCHEDULE=true）
│  ├─ trigger-build-after-merge.yml # auto/third-party-* PR 合并后显式触发编译
│  ├─ update-third-party.yml # 定时检查第三方固定 commit，创建升级 PR 并启用 auto-merge
│  └─ validate-configs.yml   # 配置/cfg/脚本命名/语法/禁用命令检查
├─ configs/
│  ├─ PT1500-H01.config      # PT1500-H01 设备配置
│  ├─ PT1500-H01.cfg         # 固件默认参数（IP/主机名/主题/署名/无 WiFi）
│  ├─ default.config         # 模板/回退
│  └─ default.cfg
├─ scripts/
│  ├─ prepare-openwrt.sh     # 预处理入口：pre-feeds/load-config/run-diy-scripts/install-feeds/post-defconfig/clean-downloads
│  ├─ lib-feeds.sh           # 按 .config 选择性安装 feeds 包
│  ├─ lib-nowifi.sh          # 无线剔除共享逻辑
│  ├─ lib-builder-config.sh  # cfg 解析与默认值
│  ├─ third-party-sources.sh # 第三方依赖固定 commit
│  ├─ customize.sh           # feeds update 前自定义入口
│  ├─ diy-1-settings.sh      # IP/主机名/主题/状态页署名/apk 镜像
│  ├─ diy-2-packages.sh      # 克隆 MaoFan/Lucky + 上游包修复
│  ├─ diy-3-fix_mbedtls.sh   # mbedtls GCC14 修复
│  ├─ diy-4-nowifi.sh        # NOWIFI 预处理
│  ├─ diy-5-openclash.sh     # OpenClash keep.d 与 Meta 内核打包
│  ├─ diy-6-wrtupdate.sh     # 写入 /etc/wrtupdate-version 与默认 /etc/config/wrtupdate
│  └─ verify-build.sh        # 编译后硬性校验
└─ README.md / AGENTS.md / LICENSE
```

## 编译流程（GitHub Actions）

1. 合并 PR 到 `main`（或在管理员配置了 Ruleset bypass 后直接推送 `main`），或手动触发 `Build ImmortalWrt` / `手动触发编译`（也可由上游更新检查或定时任务触发）。
2. 工作流执行顺序：
   0. 生成统一构建版本号（`BUILD_VERSION` / `BUILD_TS` / `RELEASE_TAG`）
   1. 克隆 `crysister/rtl9617c-immortalwrt`
   2. `prepare-openwrt.sh pre-feeds`（`customize.sh`）
   3. `./scripts/feeds update -a`
   4. `prepare-openwrt.sh load-config`（复制 `configs/PT1500-H01.config` 为 `.config`）
   5. `prepare-openwrt.sh run-diy-scripts`（按编号执行 `diy-*.sh`，其中 `diy-6-wrtupdate.sh` 注入 wrtupdate 版本与默认配置）
   6. `prepare-openwrt.sh install-feeds`（选择性安装 feed 包）
   7. `make defconfig` + 严格校验目标/设备/所有选中包/核心包/AES 内核符号 + `post-defconfig`
   8. `make download` → `make -j$(nproc)`（失败回退 `make -j1 V=s`）
   9. `verify-build.sh` 硬性校验（配置启用 wrtupdate 时额外校验 manifest 包含 `wrtupdate` / `luci-app-wrtupdate`）
   10. 整理固件、上传 Artifacts、生成 Release（含 `sha256sums_pretty.txt` 与可选 `wrtupdate.json`；PR 只编译不出 Release）

CI 环境要点：

- Runner：`ubuntu-24.04`
- 编译依赖：ImmortalWrt 常规依赖 + `clang-18` / `lld-18` / `llvm-18`（编译 `pe-offload.bin`）
- Rust：`rustup` + `aarch64-unknown-linux-musl` target（编译 `rtl9617c-pon-control` 的 OMCI 静态库）

## 如何定制

- 修改默认 IP / 主机名 / 主题 / 署名：编辑 `configs/PT1500-H01.cfg`。
- 增删软件包：编辑 `configs/PT1500-H01.config`，只写 `CONFIG_PACKAGE_<包名>=y`；选择性安装会自动把 feed 中存在的包链入源码树。不要改成 `feeds install -a`。
- 第三方包：在 `scripts/third-party-sources.sh` 固定仓库/branch/commit，在 `scripts/diy-2-packages.sh` 里用 `git_sparse_clone_pinned` 克隆到 `package/`。
- 额外 feeds 源：把 `feeds.conf.default` 放到仓库根目录即可覆盖上游。
- 新增 `diy-<数字>-<名称>.sh` 会自动被 `prepare-openwrt.sh` 发现并按文件名排序执行。
- 其余设备相关扩展包（如 `luci-app-rtl9617c-multiwan`、`luci-app-rtl9617c-iptv-v2`）默认未启用：首次构建通过后，按需在配置中增加对应 `CONFIG_PACKAGE_*` 即可；不要同时启用 qos v1 与 v2。

本地轻量检查（不需要完整 Linux 编译环境，也不做本机编译）：

```bash
bash -n scripts/*.sh
git grep -nE 'feeds[[:space:]]+install[[:space:]]+-a|make[[:space:]]+olddefconfig'
```

## 刷机提示

- 仅适用于 **友华 PT1500-H01 2.5G**（`board_name` 为 `youhua,pt1500-h01-2p5g`），不要与 PT1500-H10 或其他机型混刷。
- 首次从原厂迁移前务必使用 `lyq1996/rtl9617c-migration-tools` 完整备份原厂分区（MAC / SN / BOSA 光学校准 / factory 卷）。
- 进入 U-Boot 恢复页（`192.168.0.1`）时，网线必须插在普通千兆 LAN 口。
- 已刷入开源固件后升级前建议校验：

```sh
cat /tmp/sysinfo/board_name
sysupgrade -T /tmp/*youhua_pt1500_h01_2p5g*sysupgrade.itb
```

- 原厂/第三方固件存在变砖风险，操作前请确认已备份并了解救砖方式（`rtl9617c-uboot` / `rtl9617c-factory`）。
