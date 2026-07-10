#!/bin/bash
#
# OpenWrt 编译脚本 — Xiaomi CR6609 增强固件
# 基于 OpenWrt 24.10 稳定版
# 适用于 Debian 低配服务器 (2C4G)
#
set -e

# ============================================================
# 配置区
# ============================================================
OPENWRT_BRANCH="openwrt-24.10"
OPENWRT_REPO="https://github.com/openwrt/openwrt.git"
WORK_DIR="$HOME/openwrt-build"
JOBS=2                       # 低配服务器并行数
SWAP_SIZE="2G"               # swap 大小
LAN_IP="192.168.70.1"
ROOT_PASS="password"
WIFI_2G_SSID="Openwrt"
WIFI_5G_SSID="Openwrt-5G"
WIFI_PASS="password"

TARGET="ramips"
SUBTARGET="mt7621"
DEVICE="xiaomi_mi-router-cr6609"

echo "============================================================"
echo " OpenWrt Build Script for Xiaomi CR6609"
echo " Branch: ${OPENWRT_BRANCH} | Jobs: -j${JOBS}"
echo "============================================================"

# ============================================================
# Part 1: 环境准备
# ============================================================
echo ""
echo ">>> [Part 1/8] 安装编译依赖..."
sudo apt-get update -y
sudo apt-get install -y --no-install-recommends \
  build-essential clang flex bison g++ gawk \
  gcc-multilib g++-multilib gettext git \
  libncurses5-dev libssl-dev python3-setuptools \
  libelf-dev libdw-dev dwarves \
  rsync swig unzip zlib1g-dev file wget \
  qemu-utils ca-certificates

echo ""
echo ">>> [Part 1/8] 配置 swap (${SWAP_SIZE})..."
if [ ! -f /swapfile_openwrt ]; then
  sudo fallocate -l ${SWAP_SIZE} /swapfile_openwrt
  sudo chmod 600 /swapfile_openwrt
  sudo mkswap /swapfile_openwrt
  sudo swapon /swapfile_openwrt
  echo "Swap 已启用"
else
  echo "Swap 文件已存在，跳过"
fi
free -h

# ============================================================
# Part 2: 拉取 OpenWrt 源码
# ============================================================
echo ""
echo ">>> [Part 2/8] 拉取 OpenWrt 源码 (分支: ${OPENWRT_BRANCH})..."
mkdir -p "${WORK_DIR}"
cd "${WORK_DIR}"

if [ -d "openwrt/.git" ]; then
  echo "openwrt 源码已存在，执行 git pull..."
  cd openwrt
  git fetch --all
  git reset --hard origin/${OPENWRT_BRANCH}
else
  git clone -b ${OPENWRT_BRANCH} --single-branch ${OPENWRT_REPO} openwrt
  cd openwrt
fi
echo "当前 commit: $(git log --oneline -1)"

# ============================================================
# Part 3: 添加第三方 Feeds
# ============================================================
echo ""
echo ">>> [Part 3/8] 添加第三方 Feeds..."

# 追加第三方 feeds 到 feeds.conf.default
cat >> feeds.conf.default <<'FEEDS_EOF'
src-git passwall_packages https://github.com/xiaorouji/openwrt-passwall-packages.git;main
src-git passwall https://github.com/xiaorouji/openwrt-passwall.git;main
src-git helloworld https://github.com/sbwml/openwrt_helloworld.git;v5
src-git ddnsto https://github.com/linkease/ddnsto-openwrt-package.git;master
FEEDS_EOF

echo "--- 手动克隆插件到 package/ ---"

# OpenClash (dev 分支)
if [ ! -d "package/luci-app-openclash" ]; then
  git clone -b dev --single-branch https://github.com/vernesong/OpenClash.git /tmp/OpenClash
  cp -r /tmp/OpenClash/luci-app-openclash package/luci-app-openclash
  rm -rf /tmp/OpenClash
  echo "OpenClash (dev) 已添加"
else
  echo "OpenClash 已存在，跳过"
fi

# Argon 主题
if [ ! -d "package/luci-theme-argon" ]; then
  git clone --single-branch https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
  echo "Argon 主题已添加"
else
  echo "Argon 主题已存在，跳过"
fi

# UU 加速器
if [ ! -d "package/luci-app-uugamebooster" ]; then
  git clone --single-branch https://github.com/BCYDTZ/luci-app-UUGameAcc.git /tmp/UUGameAcc
  cp -r /tmp/UUGameAcc package/luci-app-uugamebooster
  rm -rf /tmp/UUGameAcc
  echo "UU 加速器已添加"
else
  echo "UU 加速器已存在，跳过"
fi

# ============================================================
# Part 4: 更新 Feeds 并安装
# ============================================================
echo ""
echo ">>> [Part 4/8] 更新并安装 Feeds..."
./scripts/feeds update -a
./scripts/feeds install -a

# ============================================================
# Part 5: 生成 .config 配置
# ============================================================
echo ""
echo ">>> [Part 5/8] 生成 .config..."

cat > .config <<'CONFIG_EOF'
# ---- 目标设备 ----
CONFIG_TARGET_ramips=y
CONFIG_TARGET_ramips_mt7621=y
CONFIG_TARGET_ramips_mt7621_DEVICE_xiaomi_mi-router-cr6609=y

# ---- LuCI 基础 ----
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_luci-app-firewall=y
CONFIG_PACKAGE_luci-app-opkg=y

# ---- 中文语言包 ----
CONFIG_PACKAGE_luci-i18n-base-zh-cn=y
CONFIG_PACKAGE_luci-i18n-firewall-zh-cn=y
CONFIG_PACKAGE_luci-i18n-opkg-zh-cn=y

# ---- 代理工具: PassWall + Xray ----
CONFIG_PACKAGE_luci-app-passwall=y
CONFIG_PACKAGE_xray-core=y

# ---- 代理工具: OpenClash ----
CONFIG_PACKAGE_luci-app-openclash=y

# ---- 代理工具: SSR Plus (ShadowRocket Plus) ----
CONFIG_PACKAGE_luci-app-ssr-plus=y
CONFIG_PACKAGE_luci-app-ssr-plus_INCLUDE_Xray=y

# ---- DDNSTO 远程控制 ----
CONFIG_PACKAGE_luci-app-ddnsto=y

# ---- ZeroTier 内网穿透 ----
CONFIG_PACKAGE_zerotier=y
CONFIG_PACKAGE_luci-app-zerotier=y

# ---- UU 加速器 ----
CONFIG_PACKAGE_luci-app-uugamebooster=y

# ---- TTYD 终端 ----
CONFIG_PACKAGE_ttyd=y
CONFIG_PACKAGE_luci-app-ttyd=y

# ---- Argon 主题 ----
CONFIG_PACKAGE_luci-theme-argon=y

# ---- WiFi 驱动 (MT7915) ----
CONFIG_PACKAGE_kmod-mt7915e=y
CONFIG_PACKAGE_kmod-mt7915-firmware=y
CONFIG_PACKAGE_wpad-basic-mbedtls=y
CONFIG_PACKAGE_hostapd-common=y

# ---- 常用工具 ----
CONFIG_PACKAGE_curl=y
CONFIG_PACKAGE_htop=y
CONFIG_PACKAGE_iperf3=y
CONFIG_PACKAGE_usbutils=y
CONFIG_PACKAGE_ipv6helper=y

# ---- FullCone NAT ----
CONFIG_PACKAGE_iptables-mod-fullconenat=y
CONFIG_PACKAGE_kmod-ipt-fullconenat=y
CONFIG_EOF

# ============================================================
# Part 6: 自定义 UCI 默认配置脚本
# ============================================================
echo ""
echo ">>> [Part 6/8] 写入 UCI 默认配置脚本..."

# 确保目标目录存在
mkdir -p package/base-files/files/etc/uci-defaults

cat > package/base-files/files/etc/uci-defaults/99-custom <<UCI_EOF
#!/bin/sh
#
# OpenWrt 首次启动初始化脚本
# 由 build-openwrt.sh 自动生成
#

# ---- 修改 LAN IP ----
uci set network.lan.ipaddr='${LAN_IP}'
uci set network.lan.netmask='255.255.255.0'
uci commit network

# ---- 设置 root 密码 ----
echo "root:${ROOT_PASS}" | chpasswd

# ---- WiFi 2.4G 配置 ----
uci set wireless.radio0.disabled='0'
uci set wireless.radio0.channel='auto'
uci set wireless.default_radio0.ssid='${WIFI_2G_SSID}'
uci set wireless.default_radio0.encryption='psk2'
uci set wireless.default_radio0.key='${WIFI_PASS}'
uci set wireless.default_radio0.disabled='0'

# ---- WiFi 5G 配置 ----
uci set wireless.radio1.disabled='0'
uci set wireless.radio1.channel='auto'
uci set wireless.default_radio1.ssid='${WIFI_5G_SSID}'
uci set wireless.default_radio1.encryption='psk2'
uci set wireless.default_radio1.key='${WIFI_PASS}'
uci set wireless.default_radio1.disabled='0'

uci commit wireless

# ---- 设置 Argon 为默认主题 ----
uci set luci.main.mediaurlbase='/luci-static/argon'
uci commit luci

# ---- 启用并重启 WiFi ----
/etc/init.d/network restart

# 删除自身 (仅首次启动执行)
rm -f /etc/uci-defaults/99-custom
UCI_EOF

chmod +x package/base-files/files/etc/uci-defaults/99-custom
echo "UCI 默认脚本已写入"

# ============================================================
# Part 7: 编译
# ============================================================
echo ""
echo ">>> [Part 7/8] 开始编译 (预计 3-5 小时)..."
echo "时间: $(date '+%Y-%m-%d %H:%M:%S')"

echo "--- 展开配置 ---"
make defconfig

echo "--- 最终 .config 关键项确认 ---"
grep -E "CONFIG_TARGET.*cr6609|CONFIG_PACKAGE.*(passwall|openclash|ssr-plus|ddnsto|zerotier|uugame|ttyd|argon|mt7915)" .config | grep "=y" || true

echo "--- 下载源码包 ---"
make download -j${JOBS}

echo "--- 编译工具链 ---"
make tools/install -j${JOBS}
make toolchain/install -j${JOBS}

echo "--- 编译固件 ---"
make -j${JOBS} V=s 2>&1 | tee "${WORK_DIR}/build.log"

echo ""
echo "编译完成时间: $(date '+%Y-%m-%d %H:%M:%S')"

# ============================================================
# Part 8: 验证与输出
# ============================================================
echo ""
echo "============================================================"
echo ">>> [Part 8/8] 编译结果验证"
echo "============================================================"

FW_DIR="bin/targets/${TARGET}/${SUBTARGET}"

if [ -d "${FW_DIR}" ]; then
  echo ""
  echo "=== 固件文件列表 ==="
  ls -lh "${FW_DIR}/"
  echo ""
  echo "=== sysupgrade 固件 ==="
  find "${FW_DIR}" -name "*sysupgrade*" -exec ls -lh {} \;
  echo ""
  echo "=== factory 固件 ==="
  find "${FW_DIR}" -name "*factory*" -exec ls -lh {} \;
  echo ""

  # 检查固件大小
  echo "=== 固件大小检查 ==="
  for f in $(find "${FW_DIR}" -name "*.bin"); do
    SIZE=$(stat -c%s "$f")
    SIZE_MB=$((SIZE / 1024 / 1024))
    if [ ${SIZE_MB} -gt 120 ]; then
      echo "WARNING: $(basename $f) = ${SIZE_MB}MB (接近 128MB 上限!)"
    else
      echo "OK: $(basename $f) = ${SIZE_MB}MB"
    fi
  done
else
  echo "ERROR: 固件目录不存在，编译可能失败"
  echo "请检查日志: ${WORK_DIR}/build.log"
  echo "最后 50 行日志:"
  tail -50 "${WORK_DIR}/build.log"
fi

echo ""
echo "============================================================"
echo " 编译结束!"
echo " 固件位置: ${WORK_DIR}/openwrt/${FW_DIR}/"
echo " 编译日志: ${WORK_DIR}/build.log"
echo "============================================================"
