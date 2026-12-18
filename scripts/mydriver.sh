#!/usr/bin/env bash
set -euo pipefail

# Locate kernel source root (handles both repo root and direct common/ checkouts)
if [ -d "aosp/drivers/net/wireless/realtek" ]; then
    KERNEL_DIR="common"
elif [ -d "aosp/drivers/net/wireless/realtek" ]; then
    KERNEL_DIR="."
else
    echo "Error: Could not locate drivers/net/wireless/realtek directory."
    exit 1
fi

REALTEK_DIR="${KERNEL_DIR}aosp/drivers/net/wireless/realtek"
DRIVER_DIR="${REALTEK_DIR}/rtl8812au"

echo "[*] Cleaning any existing rtl8812au directory..."
rm -rf "${DRIVER_DIR}"

echo "[*] Cloning Aircrack-ng rtl8812au (v5.6.4.2)..."
git clone --depth=1 -b v5.6.4.2 https://github.com "${DRIVER_DIR}"
rm -rf "${DRIVER_DIR}/.git"

echo "[*] Patching rtl8812au Makefile for Android GKI ARM64 & Clang..."
MAKEFILE="${DRIVER_DIR}/Makefile"

# Disable x86 PC platform and enable ARM64
sed -i 's/^CONFIG_PLATFORM_I386_PC = y/CONFIG_PLATFORM_I386_PC = n/' "${MAKEFILE}"
sed -i 's/^CONFIG_PLATFORM_ARM64_RPI = n/CONFIG_PLATFORM_ARM64_RPI = y/' "${MAKEFILE}"

# Prevent Clang from failing the GKI build on non-fatal driver warnings
sed -i 's/-Werror//g' "${MAKEFILE}"
echo "ccflags-y += -Wno-error -Wno-unused-variable -Wno-sometimes-uninitialized -Wno-void-pointer-to-enum-cast" >> "${MAKEFILE}"

# Ensure Kbuild recognizes the built-in/module target cleanly
if ! grep -q "obj-\$(CONFIG_88XXAU)" "${MAKEFILE}"; then
    echo "obj-\$(CONFIG_88XXAU) += 88XXau.o" >> "${MAKEFILE}"
fi

echo "[*] Wiring rtl8812au into ${REALTEK_DIR}/Kconfig and Makefile..."
if ! grep -q "rtl8812au/Kconfig" "${REALTEK_DIR}/Kconfig"; then
    sed -i '/endif # WLAN_VENDOR_REALTEK/i source "drivers/net/wireless/realtek/rtl8812au/Kconfig"' "${REALTEK_DIR}/Kconfig"
fi

if ! grep -q "rtl8812au/" "${REALTEK_DIR}/Makefile"; then
    echo 'obj-$(CONFIG_88XXAU) += rtl8812au/' >> "${REALTEK_DIR}/Makefile"
fi

# Ensure Kconfig exposes CONFIG_88XXAU cleanly
cat << 'EOF' > "${DRIVER_DIR}/Kconfig"
config 88XXAU
	tristate "Realtek 8812AU/8821AU USB WiFi (Aircrack-ng)"
	depends on USB && CFG80211
	help
	  Help message of RTL8812AU/8821AU with monitor mode and packet injection.
EOF

echo "[*] Enabling CONFIG_88XXAU=y in GKI defconfig..."
GKI_DEFCONFIG="${KERNEL_DIR}/arch/arm64/configs/gki_defconfig"
if [ -f "${GKI_DEFCONFIG}" ] && ! grep -q "CONFIG_88XXAU" "${GKI_DEFCONFIG}"; then
    cat << 'EOF' >> "${GKI_DEFCONFIG}"
CONFIG_CFG80211=y
CONFIG_MAC80211=y
CONFIG_88XXAU=y
EOF
fi

echo "[+] rtl8812au successfully integrated into ${DRIVER_DIR}"
