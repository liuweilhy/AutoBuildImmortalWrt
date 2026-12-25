#!/bin/bash
set -o pipefail

# 镜像信息
echo "Image name:     $IMAGENAME"
echo "luci version:   $LUCI_VERSION"
echo "Image size:     $PROFILE MB"
echo "Router IP:      $CUSTOM_ROUTER_IP"
echo "Enable iStore:  $ENABLE_STORE"
echo "Enable Docker:  $ENABLE_DOCKER"
echo "Enable PPPOE:   $ENABLE_PPPOE"
echo "PPPOE account:  $PPPOE_ACCOUNT"
echo "PPPOE password: ***"
echo "PPPOE password length: ${#PPPOE_PASSWORD}"

# 合并 imm 25.12 仓库外的第三方插件（与原作者 APK 机制一致）
CUSTOM_PACKAGES=""
source shell/apk-custom-packages.sh
if [ -f shell/switch_repository.sh ] && [ -f repositories.conf ]; then
  source shell/switch_repository.sh
fi
echo "custom packages: $CUSTOM_PACKAGES"

# PPPOE相关
echo "Create pppoe-settings"
mkdir -p /home/build/immortalwrt/files/etc/config
# 创建pppoe配置文件 yml传入环境变量ENABLE_PPPOE等 写入配置文件 供99-custom.sh读取
cat << EOF > /home/build/immortalwrt/files/etc/config/pppoe-settings
enable_pppoe=${ENABLE_PPPOE}
pppoe_account=${PPPOE_ACCOUNT}
pppoe_password=${PPPOE_PASSWORD}
EOF
echo "cat pppoe-settings"
cat /home/build/immortalwrt/files/etc/config/pppoe-settings

# 第三方插件（使用原作者 wukongdaily/apk 源；iStore 的 apk 也来自该仓库）
if [ -z "$CUSTOM_PACKAGES" ] && [ "$ENABLE_STORE" != "true" ]; then
  echo "⚪️ 未选择任何第三方软件包，且未启用 iStore"
else
  EXTRA_PACKAGES="/home/build/immortalwrt/extra-packages/"
  mkdir -p "$EXTRA_PACKAGES"

  echo "🔄 正在同步第三方 APK 仓库 Cloning apk file repo..."
  git clone --depth=1 https://github.com/wukongdaily/apk.git /tmp/store-apk-repo || { echo "❌ git clone apk 仓库失败"; exit 1; }

  cp -r /tmp/store-apk-repo/run/x86/* "$EXTRA_PACKAGES" || { echo "❌ 拷贝第三方 APK 文件失败"; exit 1; }

  echo "✅ Run files copied to extra-packages:"
  ls -lh "${EXTRA_PACKAGES}"*.run 2>/dev/null || true
  # 解压并拷贝 apk 到 packages 目录
  sh shell/apk-prepare-packages.sh
  ls -lah /home/build/immortalwrt/packages/
fi

echo "$(date '+%Y-%m-%d %H:%M:%S') - 开始构建固件..."

# ============= imm 仓库内的插件（与 lhy-build24.sh 默认列表保持一致）=============
PACKAGES=""
PACKAGES="$PACKAGES luci luci-i18n-base-zh-cn"
PACKAGES="$PACKAGES curl"
PACKAGES="$PACKAGES luci-i18n-diskman-zh-cn"
PACKAGES="$PACKAGES luci-i18n-firewall-zh-cn"
PACKAGES="$PACKAGES luci-theme-argon"
PACKAGES="$PACKAGES luci-app-argon-config"
PACKAGES="$PACKAGES luci-i18n-argon-config-zh-cn"
PACKAGES="$PACKAGES luci-i18n-package-manager-zh-cn"
PACKAGES="$PACKAGES luci-i18n-ttyd-zh-cn"
PACKAGES="$PACKAGES openssh-sftp-server"

PACKAGES="$PACKAGES luci-i18n-vlmcsd-zh-cn"
PACKAGES="$PACKAGES luci-i18n-zerotier-zh-cn"
PACKAGES="$PACKAGES luci-i18n-smartdns-zh-cn"
PACKAGES="$PACKAGES luci-i18n-ddns-go-zh-cn"
PACKAGES="$PACKAGES luci-i18n-frps-zh-cn"
PACKAGES="$PACKAGES luci-i18n-frpc-zh-cn"
# 网络唤醒（luci-app-wol 自动依赖 etherwake）
PACKAGES="$PACKAGES luci-i18n-wol-zh-cn"
PACKAGES="$PACKAGES luci-i18n-filemanager-zh-cn"
PACKAGES="$PACKAGES luci-i18n-wechatpush-zh-cn"
PACKAGES="$PACKAGES luci-i18n-upnp-zh-cn"
PACKAGES="$PACKAGES luci-i18n-cloudflared-zh-cn"

# ======== shell/apk-custom-packages.sh =======
PACKAGES="$PACKAGES $CUSTOM_PACKAGES"

# 判断是否需要编译 iStore 插件
if [ "$ENABLE_STORE" = "true" ]; then
    PACKAGES="$PACKAGES luci-app-store"
    echo "Adding package: luci-app-store"
    PACKAGES="$PACKAGES luci-i18n-quickstart-zh-cn"
    echo "Adding package: luci-i18n-quickstart-zh-cn"
fi

# 判断是否需要编译 Docker 插件
if [ "$ENABLE_DOCKER" = "true" ]; then
    PACKAGES="$PACKAGES luci-i18n-dockerman-zh-cn"
    echo "Adding package: luci-i18n-dockerman-zh-cn"
fi

# 若构建 openclash 则添加内核（25.12 使用 apk）
if echo "$PACKAGES" | grep -q "luci-app-openclash"; then
    echo "✅ 已选择 luci-app-openclash，添加 openclash core"
    mkdir -p files/etc/openclash/core
    META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz"
    wget -qO- "$META_URL" | tar xOvz > files/etc/openclash/core/clash_meta || { echo "❌ 下载 clash_meta 失败"; exit 1; }
    chmod +x files/etc/openclash/core/clash_meta
    wget -q https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat -O files/etc/openclash/GeoIP.dat || { echo "❌ 下载 GeoIP.dat 失败"; exit 1; }
    wget -q https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat -O files/etc/openclash/GeoSite.dat || { echo "❌ 下载 GeoSite.dat 失败"; exit 1; }
    URL=$(curl -s https://api.github.com/repos/vernesong/OpenClash/releases/latest \
      | grep "browser_download_url.*\.apk\"" \
      | head -n1 \
      | cut -d '"' -f 4)
    echo "OpenClash latest apk: $URL"
    if [ -n "$URL" ]; then
      mkdir -p /home/build/immortalwrt/packages
      wget "$URL" -P /home/build/immortalwrt/packages/ || { echo "❌ 下载 openclash apk 失败"; exit 1; }
    else
      echo "⚠️ 未取到 OpenClash apk 地址，跳过下载"
    fi
else
    echo "⚪️ 未选择 luci-app-openclash"
fi

# 若构建 SSR-Plus 则添加 mihomo core
if echo "$PACKAGES" | grep -q "luci-app-ssr-plus"; then
    echo "✅ 已选择 luci-app-ssr-plus，添加 mihomo core"
    mkdir -p files/usr/bin
    MIHOMO_TAG=$(curl -s https://api.github.com/repos/MetaCubeX/mihomo/releases/latest \
      | grep '"tag_name"' | head -n1 | cut -d '"' -f 4)
    if [ -z "$MIHOMO_TAG" ]; then
      echo "⚠️ 未获取到 mihomo 最新版本，回退到固定版本 v1.19.24"
      MIHOMO_TAG="v1.19.24"
    fi
    echo "mihomo 版本: $MIHOMO_TAG"
    MIHOMO_URL="https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_TAG}/mihomo-linux-amd64-compatible-${MIHOMO_TAG}.gz"
    wget -qO- "$MIHOMO_URL" | gzip -dc > files/usr/bin/mihomo || { echo "❌ 下载 mihomo core 失败"; exit 1; }
    chmod +x files/usr/bin/mihomo
    echo "✅ 已下载 mihomo core"
else
    echo "⚪️ 未选择 luci-app-ssr-plus"
fi

# 若构建 AdGuardHome 则添加内核
if echo "$PACKAGES" | grep -q "luci-app-adguardhome"; then
    echo "✅ 已选择 luci-app-adguardhome，添加 AdGuardHome 内核"
    mkdir -p files/usr/bin
    META_URL="https://github.com/AdguardTeam/AdGuardHome/releases/latest/download/AdGuardHome_linux_amd64.tar.gz"
    wget -qO- "$META_URL" | tar xOvz > files/usr/bin/AdGuardHome || { echo "❌ 下载 AdGuardHome 内核失败"; exit 1; }
    chmod +x files/usr/bin/AdGuardHome
else
    echo "⚪️ 未选择 luci-app-adguardhome"
fi

# 构建镜像
echo "$(date '+%Y-%m-%d %H:%M:%S') - Building image with the following packages:"
echo "$PACKAGES"
make image PROFILE="generic" EXTRA_IMAGE_NAME="$IMAGENAME" PACKAGES="$PACKAGES" FILES="/home/build/immortalwrt/files" ROOTFS_PARTSIZE=$PROFILE
if [ $? -ne 0 ]; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: Build failed!"
    exit 1
fi
echo "$(date '+%Y-%m-%d %H:%M:%S') - Build completed successfully."
