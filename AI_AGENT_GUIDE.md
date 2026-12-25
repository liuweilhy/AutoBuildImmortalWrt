# ImmortalWrt-ImageBuilder (Fork) — AI Agent 项目指导说明

## 📋 项目概述

本仓库 fork 自 [wukongdaily/ImmortalWrt-ImageBuilder](https://github.com/wukongdaily/ImmortalWrt-ImageBuilder)，使用 GitHub Actions 基于 ImmortalWrt ImageBuilder 构建 **x86-64** 路由器固件，支持 **24.10.x（IPK / opkg）** 和 **25.12.x（APK / apk）** 两条自定义构建线。

**主要自定义点：**
- 独立的手动触发工作流（`lhy-*`），保留 iStore、Docker、自定义管理 IP、PPPoE、发布标签等 UI 参数。
- 默认集成常用中文 LuCI 插件与工具；第三方插件只使用原作者第三方源（IPK 用 `wukongdaily/store`，APK 用 `wukongdaily/apk`），不引入自建插件仓库。
- 通过 `rc.local` 调整个别插件 WebUI 菜单位置，通过 `99-custom.sh` 完成首次开机网络/防火墙配置及关机页面 ACL 授权。
- 关机功能直接内置在“系统 → 重启”页面（覆盖 `reboot.js` + 补充 `/sbin/poweroff` ACL），不依赖 `luci-app-advanced-reboot`（已注释移除）。
- 网络唤醒使用 `luci-i18n-wol-zh-cn` 自动依赖的 `etherwake`，不预装 `wakeonlan`（避免 Perl 依赖）。
- 25.12 默认启用 PassWall、HomeProxy、Nikki、MosDNS、AdGuardHome、appfilter 等第三方插件（来自官方 25.12 APK 源与 `wukongdaily/apk`）；按定制需求不加入 OpenClash 和 EasyTier。

---

## 🏗️ 项目结构

```
├── .github/workflows/
│   ├── lhy-build-x86-64-24.10.x.yml   ← ⭐ 自定义工作流（24.10.x，IPK）
│   ├── lhy-build-x86-64-25.12.x.yml   ← ⭐ 自定义工作流（25.12.x，APK）
│   ├── build-x86-64-24.10.x.yml       ← 原作工作流（保留）
│   ├── build-x86-64-25.12.x.yml       ← 原作工作流（引用 x86-64/build25.sh 与 imm25.config）
│   └── build-*.yml                    ← 原作的其他架构工作流
│
├── files/                              ← 嵌入固件的自定义文件（24.10 与 25.12 共用）
│   ├── etc/
│   │   ├── rc.local                    ← ⭐ 自定义：开机调整个别插件 WebUI 菜单位置
│   │   └── uci-defaults/
│   │       ├── 99-custom.sh            ← ⭐ 自定义：首次开机网络/防火墙配置 + 关机 ACL 授权
│   │       └── 60-appfilter-feature-cfg ← appfilter 特征库配置软链接（如已安装 appfilter）
│   └── www/luci-static/resources/view/system/
│       └── reboot.js                   ← ⭐ 自定义：完整覆盖原版“系统 → 重启”页，增加关机按钮
│
├── shell/
│   ├── custom-packages.sh              ← IPK 插件清单（24.10 使用；本地有 10 行启用项）
│   ├── apk-custom-packages.sh          ← APK 插件清单（25.12 使用；本地有 10 行启用项）
│   ├── prepare-packages.sh             ← 解压 .run 并收集 IPK 到 packages/
│   ├── apk-prepare-packages.sh         ← 解压 .run 并收集 APK 到 packages/
│   └── switch_repository.sh            ← 查看/切换软件源配置脚本（当前仅 cat repositories.conf）
│
├── x86-64/
│   ├── lhy-build24.sh                  ← ⭐ 自定义构建脚本（24.10，Docker ImageBuilder 内执行）
│   ├── lhy-build25.sh                  ← ⭐ 自定义构建脚本（25.12，Docker ImageBuilder 内执行）
│   ├── build24.sh / build25.sh         ← 原作构建脚本（与上游同步）
│   ├── imm.config                      ← 24.10 ImageBuilder 配置（IPK / opkg，内核 5.15）
│   └── imm25.config                    ← 25.12 ImageBuilder 配置（APK / apk，内核 6.12，CONFIG_USE_APK=y）
│
└── info.md                             ← 24.10 工作流的发布说明模板（25.12 工作流不读取它）
```

---

## ⭐ 核心自定义文件详细说明

### 1️⃣ 自定义工作流入口

两个工作流均为 `workflow_dispatch` 手动触发，`permissions.contents: write`，产出通过 `softprops/action-gh-release@v3` 上传到 GitHub Release，固件文件匹配路径均为：

```yaml
files: |
  ${{ github.workspace }}/bin/targets/x86/64/*squashfs-combined-efi.img.gz
```

| 参数 | 类型 | 24.10 默认值 | 25.12 默认值 | 说明 |
|------|------|-------------|-------------|------|
| `luci_version` | choice | `24.10.6`（可选 .0~.6） | `25.12.2`（可选 25.12.0/.1/.2） | 对应镜像标签 `immortalwrt/imagebuilder:x86-64-openwrt-${luci_version}` |
| `release_version` | string | 空 | 空 | 自定义 Release 标签；留空时 24.10 用 `Autobuild-x86-64`，25.12 用 `Autobuild-x86-64-25.12` |
| `custom_router_ip` | string | `192.168.100.1` | `192.168.100.1` | 仅对多网口路由器生效；单网口仍为 DHCP |
| `profile` | choice | `'1G'` | `'1G'` | 可选 `1G/2G/3G/4G`，映射为 `ROOTFS_PARTSIZE=1024/2048/3072/4096`（MB） |
| `enable_store` | boolean | `true` | `true` | 是否集成 iStore 商店及 quickstart |
| `enable_docker` | boolean | `true` | `true` | 是否集成 Docker（`luci-i18n-dockerman-zh-cn`） |
| `enable_pppoe` | choice | `'no'` | `'no'` | `'yes'` / `'no'` |
| `pppoe_account` / `pppoe_password` | string | 空 | 空 | `enable_pppoe=yes` 时强制非空校验 |

**共同构建流程：**
1. `actions/checkout@v6` 检出代码，`chmod +x` 对应的 `lhy-build24.sh` / `lhy-build25.sh`。
2. 把 `custom_router_ip` 写入 `custom/custom_router_ip.txt`。
3. 校验 PPPoE 必填项；创建并清理 `packages/` 目录（避免残留旧包）。
4. 按 `profile` 换算 MB 并拼接 `IMAGENAME`（如 `store`、`docker`、`store-docker`，两者都不选则为空）。
5. `docker run` 挂载以下内容到容器内 `/home/build/immortalwrt/`：
   - `bin/`、`files/`、`packages/`、`shell/`
   - `custom/` → `files/etc/config`（因此 `custom_router_ip.txt` 与脚本写入的 `pppoe-settings` 最终位于固件 `/etc/config/` 下）
   - 对应的 `.config`（24.10 用 `imm.config`，25.12 用 `imm25.config`）
   - 对应的自定义脚本 → `build.sh`
6. 通过 `-e` 向容器传入 `LUCI_VERSION`、`CUSTOM_ROUTER_IP`、`PROFILE`、`ENABLE_STORE`、`ENABLE_DOCKER`、`IMAGENAME`、`ENABLE_PPPOE`、`PPPOE_ACCOUNT`、`PPPOE_PASSWORD`。
7. 生成 `router-info.md` 并上传 Release：
   - 24.10：复制 `info.md` 后用 `sed` 替换 IP、空间档位和 store/docker 说明行。
   - 25.12：直接用 heredoc 生成 Markdown（含固件版本、空间档位、store/docker 状态），不依赖 `info.md`。

**隔离设计：** 两者 concurrency 组不同（`lhy-build-x86-64-...` vs `lhy-build-x86-64-25.12-...`），默认 Release 标签也不同，互不取消或混入同一 Release。

---

### 2️⃣ `lhy-build24.sh` 与 `lhy-build25.sh` — 构建核心脚本

两个脚本都在 ImageBuilder 容器内执行，固定基础 `PACKAGES` 相同（均为未注释行）：

```
curl, luci-i18n-diskman-zh-cn, luci-i18n-firewall-zh-cn,
luci-theme-argon, luci-app-argon-config, luci-i18n-argon-config-zh-cn,
luci-i18n-package-manager-zh-cn, luci-i18n-ttyd-zh-cn, openssh-sftp-server,
luci-i18n-vlmcsd-zh-cn, luci-i18n-zerotier-zh-cn, luci-i18n-smartdns-zh-cn,
luci-i18n-ddns-go-zh-cn, luci-i18n-frps-zh-cn, luci-i18n-frpc-zh-cn,
luci-i18n-wol-zh-cn, luci-i18n-filemanager-zh-cn, luci-i18n-wechatpush-zh-cn,
luci-i18n-upnp-zh-cn, luci-i18n-cloudflared-zh-cn
```

25.12 额外显式写了 `luci` 和 `luci-i18n-base-zh-cn`（这两项在两份 `.config` 中本来就是 `=y`）。注意：**固定列表里不包含 openclash、homeproxy、passwall**（openclash/homeproxy 已由提交 `8cd6829` 从固定列表移除；passwall/nikki 等只能通过插件清单文件启用）。

固定列表中的 `luci-i18n-wol-zh-cn` 会自动依赖拉入 `luci-app-wol` 与 `etherwake`（网络唤醒直接用 `etherwake`，不预装 `wakeonlan`）。

**两版脚本关键差异：**

| 对比项 | `lhy-build24.sh`（24.10） | `lhy-build25.sh`（25.12） |
|--------|--------------------------|--------------------------|
| 包管理器 / 格式 | opkg / `.ipk` | apk / `.apk`（配置开启 `CONFIG_USE_APK=y`） |
| 插件清单来源 | `source shell/custom-packages.sh` | `source shell/apk-custom-packages.sh`（先初始化 `CUSTOM_PACKAGES=""`） |
| 第三方源仓库 | `https://github.com/wukongdaily/store.git`（`run/x86/*`） | `https://github.com/wukongdaily/apk.git`（`run/x86/*`） |
| 解包脚本 | `sh shell/prepare-packages.sh` | `sh shell/apk-prepare-packages.sh` |
| 触发第三方仓库 clone 条件 | `CUSTOM_PACKAGES` 非空 | `CUSTOM_PACKAGES` 非空 **或** `ENABLE_STORE=true`（iStore 的 APK 来自该第三方源） |
| iStore 追加包 | `luci-app-store` + `luci-i18n-quickstart-zh-cn`（`CUSTOM_PACKAGES` 合并后追加） | 同左 |
| Docker 追加包 | `luci-i18n-dockerman-zh-cn`（`ENABLE_DOCKER=true` 时） | 同左 |
| OpenClash 额外下载 | clash_meta + GeoIP/GeoSite + 最新 `.ipk` | clash_meta + GeoIP/GeoSite + 最新 `.apk`（匹配扩展名 `.apk"`） |
| SSR-Plus 额外下载 | 动态获取 mihomo 最新 tag（失败回退 `v1.19.24`），解压到 `files/usr/bin/mihomo` | 同左 |
| AdGuardHome 额外下载 | 下载最新 `AdGuardHome_linux_amd64.tar.gz` 解压到 `files/usr/bin/AdGuardHome` | 同左（官方 init 的 `PROG` 路径也是 `/usr/bin/AdGuardHome`） |
| 其他健壮性 | 无 `pipefail`；无条件 `source shell/switch_repository.sh` | `set -o pipefail`；`repositories.conf` 存在时才 source |

最终构建命令两版一致：

```bash
make image PROFILE="generic" EXTRA_IMAGE_NAME="$IMAGENAME" PACKAGES="$PACKAGES" FILES="/home/build/immortalwrt/files" ROOTFS_PARTSIZE=$PROFILE
```

---

### 3️⃣ 第三方插件清单与官方源核对结论

#### `shell/custom-packages.sh`（IPK，24.10 使用）

上游默认 **0 行启用**；本仓库本地当前有 **10 行启用（共 21 个包名 token）**：
- `luci-app-adguardhome`
- `geoview xray-core sing-box hysteria luci-i18n-passwall-zh-cn`
- `luci-i18n-nikki-zh-cn`
- `luci-app-watchdog luci-i18n-watchdog-zh-cn`
- `luci-app-mosdns luci-i18n-mosdns-zh-cn`
- `luci-app-appfilter luci-i18n-appfilter-zh-cn`
- `luci-app-taskplan luci-i18n-taskplan-zh-cn`
- `easytier luci-app-easytier`
- `luci-app-bandix luci-i18n-bandix-zh-cn`
- `luci-app-rtp2httpd luci-i18n-rtp2httpd-zh-cn`

#### `shell/apk-custom-packages.sh`（APK，25.12 使用）

上游默认 **0 行启用**；本仓库当前已启用 **10 行（24 个包名 token）**：
- `luci-app-adguardhome`
- `bandix luci-app-bandix luci-i18n-bandix-zh-cn`
- `luci-app-rtp2httpd luci-i18n-rtp2httpd-zh-cn`
- `luci-app-taskplan luci-i18n-taskplan-zh-cn`
- `luci-app-mosdns luci-i18n-mosdns-zh-cn`
- `nikki luci-app-nikki luci-i18n-nikki-zh-cn`
- `luci-app-homeproxy luci-i18n-homeproxy-zh-cn`
- `geoview xray-core sing-box hysteria luci-i18n-passwall-zh-cn`
- `v2ray-geoip v2ray-geosite`
- `luci-app-appfilter luci-i18n-appfilter-zh-cn`

以上包名已于 **2026-12-25** 对照 ImmortalWrt 官方 25.12.0 / 25.12.1 / 25.12.2 的 x86_64 APK 源（含 `targets/x86/64/kmods/`）及 `wukongdaily/apk`（含 `.run` 内部文件）核实：

- **已注释移除**：`luci-app-advanced-reboot`（含 24.10 的 `luci-i18n-advanced-reboot-zh-cn`）已关闭，改用内置在“系统 → 重启”页的关机按钮，避免额外插件与定制重叠。
- **来自官方源**：`luci-app-adguardhome`（依赖自动拉 `adguardhome`；无 zh-cn 独立语言包，切勿添加）、appfilter 主包与中文包（依赖自动拉 `appfilter` 和 `luci-compat`）、HomeProxy 主包与中文包（依赖 `sing-box`）、PassWall 相关包及核心、rtp2httpd、`v2ray-geoip`/`v2ray-geosite`。
- **来自 `wukongdaily/apk`（第三方源，官方源没有或不全）**：
  - Nikki 全套 `nikki`（mihomo 内核二进制包）+ `luci-app-nikki` + 中文包位于 `run/x86/nikki/`（显式写出三个包名确保内核被装入）。
  - MosDNS 的 `luci-app-mosdns` 与中文包在 `25-mosdns_*.run` 内（官方只有 `mosdns` 主程序）。
  - taskplan 与 bandix 的 LuCI 包在第三方源；taskplan 需要的 `taskd`、`luci-lib-taskd` 由第三方 `luci-app-store-*.run` 解压附带（构建脚本每次都会解压所有 `.run` 到本地 `packages/`，故依赖齐全）。
- **明确不加**：按用户要求，**OpenClash 及其专属依赖（`ruby`/`ruby-yaml`/`luci-compat` 等）不启用**（`luci-app-openclash` 示例行保持注释），**EasyTier 及其依赖不启用**。
- **源中无包未加**：Watchdog（`luci-app-watchdog` / `luci-i18n-watchdog-zh-cn`）在官方源和 `wukongdaily/apk` 均未找到，保持未添加以免缺包失败。
- `v2ray-geoip`/`v2ray-geosite` 单独显式添加，因为 `imm25.config` 未开启 `passwall_INCLUDE_V2ray_Geodata`。
- `clashoo` 与 `nikki` 冲突，保持 `clashoo` 注释关闭。多套代理插件同时装入固件默认不会同时运行，运行时按需启用一套即可。

**25.12 特别注意事项：**
- 包管理器变化：`imm.config` 默认 `opkg` + `luci-app-opkg`；`imm25.config` 默认 `apk-openssl` + `luci-app-package-manager` + `owut`，无 `opkg`。
- Lua 环境变化：`imm25.config` 中 `luci-compat`、`luci-lua-runtime` 默认为 `n`（`lua`、`liblua` 等也不默认开启）。安装 Lua 插件时必须靠包依赖或显式加入 `luci-compat`（appfilter 已自动依赖 `luci-compat`；OpenClash 示例行也已包含 `luci-compat`）。
- `.ipk` 与 `.apk` 不可混用；第三方 `kmod-*` 还受内核版本（5.15 vs 6.12）约束。

**⚠️ 通用冲突警告：**
- `clashoo` 与 `nikki` 不能同时集成。
- `luci-app-run` 与 `quickfile` 不能同时集成（nginx 配置冲突）。
- 启用 `advancedplus` 需排除 `argon-config`（且 25.12 APK 清单中无现成示例行，需先确认包存在）。

---

### 4️⃣ `files/etc/rc.local` 与 `60-appfilter-feature-cfg`

`rc.local` 在首次启动后执行，脚本均先检查目标文件是否存在再修改：

| 目标插件 | 原菜单位置 | 调整至 | 检查路径类型 |
|----------|-----------|--------|-------------|
| appfilter | services → | **control** | Lua controller (`appfilter.lua`) |
| nft-qos | services → | **network** | Lua controller (`nft-qos.lua`) |
| wol | services → | **control** | `menu.d` JSON |
| nlbwmon | services → | **network** | `menu.d` JSON |
| banip | services → | **network** | `menu.d` JSON |

插件未安装时这些替换自动跳过。`60-appfilter-feature-cfg` 只在 `/etc/appfilter` 目录存在且缺少 `feature.cfg` 时，将 `feature_cn.cfg`（优先）或 `feature_en.cfg` 链接为 `feature.cfg`。

**网络唤醒说明：** `luci-app-wol` 官方依赖为 `+luci-base +etherwake`，因此固定列表中的 `luci-i18n-wol-zh-cn` 会自动装入 `luci-app-wol` 和 `etherwake`（菜单原路径 `admin/services/wol` 被上表移至 `admin/control/wol`）。项目**刻意不预装 `wakeonlan`**（它会拉入 `perl` 与多个 `perlbase-*` 依赖），也不需要 `luci-app-timewol`。`etherwake` 直接发送二层以太网魔术帧即可唤醒局域网设备。

### 5️⃣ `files/etc/uci-defaults/99-custom.sh` 与内置关机页面

`99-custom.sh` 在上游基础上本地定制，首次启动自动执行（成功后以 `exit 0` 结束并由系统删除自身）：
1. WAN 入站防火墙默认 `ACCEPT`（方便调试，正式使用建议自行关闭）。
2. `time.android.com` 域名指向 `203.107.6.88`。
3. 读取 `/etc/config/pppoe-settings`（由构建脚本生成）。
4. 网口探测与配置：
   - 单物理网口（`eth*`/`en*`）→ LAN 改 DHCP。
   - 多网口 → 首网口（特殊开发板如 `radxa,e20c`、`friendlyarm,nanopi-r5c` 除外）为 WAN DHCP，其余加入 `br-lan`；LAN 静态 IP 取自 `/etc/config/custom_router_ip.txt`（默认 `192.168.100.1`）；启用 PPPoE 时 WAN 改 PPPoE。
5. ttyd 和 dropbear 放开网口限制；写入 `DISTRIB_DESCRIPTION='Packaged by wukongdaily'`。
6. 如安装 `advancedplus` 则清理 zsh 调用；如安装 `quickfile` 则修复 nginx 配置；如安装 `dockerd` 则配置 docker 防火墙 zone/forwarding（`172.16.0.0/12`）。
7. **关机 ACL 授权（本地新增）：** 在 `/usr/share/rpcd/acl.d/luci-mod-system.json` 中定位 `luci-mod-system-reboot` 权限组，向其中 `/sbin/reboot` 前插入 `"/sbin/poweroff": ["list", "exec"]`。用 `awk` 精确限定目标权限组（避免误改前面的 `luci-mod-system-flash` 块），写入前先 `grep -q '"/sbin/poweroff"'` 保证幂等，临时文件写完 `cat` 回原文件以保留原权限。

**为什么关机界面不用 `rc.local` / `99-custom.sh` 去 `sed` 修改 JS：** LuCI 打包默认开启 `LUCI_JSMIN`，路由器上的 `reboot.js` 已被压缩为单行，`sed` 匹配原版字符串非常脆弱。因此采用组合方案：
- `files/www/luci-static/resources/view/system/reboot.js`：通过 ImageBuilder `FILES` 机制在构建时**整文件覆盖**原版 `system/reboot.js`。保留原版重启逻辑（ubus `system.reboot` + `L.ui.awaitReconnect()`），新增“关机”区块、确认弹窗，并通过 `fs.exec('/sbin/poweroff')` 关机（先 `setTimeout` 500ms 让提示框渲染，避免 `poweroff` 立即中断连接导致回调无法执行）。
- `99-custom.sh`：只负责一次性给 ACL JSON 补权限，不修改任何前端 JS。

**重刷固件与升级行为：**
- 重刷本项目固件（无论是否保留配置）不会重叠：JS 是单文件覆盖，按钮只有一个；ACL 有 `grep` 幂等保护，且 `99-custom.sh` 只执行一次。
- 刷入非本项目构建的固件（如官方原版）会恢复原生重启页，属正常缺失而非冲突。
- 在已运行的系统上用 `apk`/`opkg` 升级 `luci-mod-system` 包，会覆盖 `reboot.js` 和 `luci-mod-system.json`，导致关机按钮消失（`99-custom.sh` 已自删不会重跑），需重新刷机或手动恢复两处文件。
- `/sbin/poweroff` 需要硬件/固件支持 ACPI 断电；不支持的设备可能表现为重启。

---

## 🔄 与上游的同步策略

本仓库通过 `git fetch upstream && git merge upstream/master` 同步原作。

| 文件 | 同步策略 |
|------|----------|
| `shell/custom-packages.sh` | **保留本地已启用的 10 行**（`advanced-reboot` 保持注释关闭），吸收上游新增/修改的注释选项（不要直接用上游全注释版覆盖） |
| `shell/apk-custom-packages.sh` | **保留本地已启用的 10 行**（AdGuardHome、PassWall、HomeProxy、Nikki、MosDNS、appfilter、taskplan、bandix、rtp2httpd、v2ray 规则库；`advanced-reboot` 保持注释关闭），吸收上游新增/修改的注释选项 |
| `x86-64/lhy-build24.sh` / `lhy-build25.sh` | 自定义独立维护；对照上游 `build24.sh` / `build25.sh` 选择性合并结构性更新（如 APK 依赖调整） |
| `x86-64/imm.config` / `imm25.config`、`x86-64/build24.sh` / `build25.sh` | 上游基础文件，正常保留并随上游更新；合并冲突解决时**不要误删**（历史上合并提交 `59d6615` 曾误删 `build25.sh` 和 `imm25.config`，现已恢复） |
| `lhy-build-x86-64-*.yml` | 自定义工作流，独立维护 |
| `files/etc/uci-defaults/99-custom.sh` | 跟随上游基础配置，但**必须保留末尾本地的关机 ACL 授权块**（合并时勿覆盖丢失） |
| `files/www/luci-static/resources/view/system/reboot.js` | 本地独立维护的内置关机页面；若上游 `reboot.js` 结构变化，对照同步重启部分并保留关机部分 |

---

## 🔧 AI Agent 操作指南

### 修改固件默认集成的基础插件
编辑 `x86-64/lhy-build24.sh` 和/或 `x86-64/lhy-build25.sh` 中“`imm 仓库内的插件`”注释下方的 `PACKAGES="$PACKAGES ..."` 行（直接用包名，不要加行号硬编码依赖）。

### 新增/移除第三方插件
- 24.10：编辑 `shell/custom-packages.sh`，包格式为 IPK，包源来自官方 IPK 源或 `wukongdaily/store`。
- 25.12：编辑 `shell/apk-custom-packages.sh`，包名必须是**官方 25.12 APK 源或 `wukongdaily/apk` 中真实存在的 `.apk` 包名**（注意 i18n 包是否存在，不能照抄 IPK 名字）。
  ```bash
  CUSTOM_PACKAGES="$CUSTOM_PACKAGES <包名1> <包名2>"
  ```
- 核对官方源包名：查看 `https://downloads.immortalwrt.org/releases/<版本>/packages/x86_64/{base,luci,packages,routing,telephony}/` 目录中的 `.apk` 文件；核对第三方源可查看 `wukongdaily/apk` 的 `run/x86/` 目录（必要时解压 `.run` 检查内部 `.apk`）。

### 本地校验建议
提交前至少执行：
```bash
bash -n x86-64/lhy-build24.sh x86-64/lhy-build25.sh
CUSTOM_PACKAGES="" bash -c 'source shell/apk-custom-packages.sh; echo "$CUSTOM_PACKAGES"'
```
注意工作流中的 `make image` 必须在 GitHub Actions 的 Docker ImageBuilder 环境（或本地 Docker）中运行验证。

### 调整菜单 / 首次开机行为
- 菜单位置：`files/etc/rc.local`
- 首次开机：`files/etc/uci-defaults/99-custom.sh`
- 重启/关机页面：`files/www/luci-static/resources/view/system/reboot.js`（完整覆盖文件，不要用 `sed` 补丁方式修改压缩后的线上 JS）

### 同步上游更新示例
```bash
git fetch upstream
git merge upstream/master
# 解决冲突时保留两个 *custom-packages.sh 的本地启用行，并确认 imm25.config / build25.sh 未被误删
```

### 数据流总结（以 25.12 为例，24.10 对应 IPK 分支同理）

```
GitHub Actions 手动输入参数
  ↓ (docker run -e ...)
lhy-build25.sh（挂载为容器内 build.sh）
  ├── source shell/apk-custom-packages.sh  → CUSTOM_PACKAGES（10 行启用项，不含 advanced-reboot / OpenClash / EasyTier）
  ├── clone wukongdaily/apk → apk-prepare-packages.sh → packages/（第三方 APK）
  ├── 固定 PACKAGES + CUSTOM_PACKAGES + 可选 iStore/Docker
  ├── 按命中项下载 openclash(.apk)/ssr-plus/adguardhome 内核
  └── make image PROFILE="generic" ROOTFS_PARTSIZE=$PROFILE ...
        ↓
  bin/targets/x86/64/*squashfs-combined-efi.img.gz
        ↓ (softprops/action-gh-release@v3)
  GitHub Release（默认标签 Autobuild-x86-64-25.12，可用 release_version 覆盖）
```

---

## 🧪 测试验证要点

1. **工作流可运行** — GitHub Actions 手动触发能成功构建并上传 `.img.gz` 到预期 Release。
2. **固件可启动** — 生成的 `squashfs-combined-efi.img.gz` 能在 x86 物理机或虚拟机启动。
3. **Web 界面可达** — 多网口为自定义 `custom_router_ip`（默认 `192.168.100.1`），单网口为 DHCP 自动获取 IP。
4. **PPPoE 拨号** — 如启用则应正常拨号。
5. **插件功能** — 内置插件和清单启用插件（25.12 默认含 PassWall、HomeProxy、Nikki、MosDNS、AdGuardHome、appfilter、iStore、Docker 等）在 WebUI 可见可用。
6. **菜单位置** — 已安装插件的菜单位置符合 `rc.local` 调整规则（网络唤醒在“控制”下）。
7. **关机与网络唤醒** — “系统 → 重启”页面显示一个关机按钮，确认后调用 `/sbin/poweroff` 且 rpcd 不报 ACL 拒绝；`luci-app-advanced-reboot` 未安装；网络唤醒页默认使用 `etherwake` 可用且无需提示安装工具。
