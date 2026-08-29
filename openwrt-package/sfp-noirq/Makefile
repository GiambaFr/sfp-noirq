# OpenWrt package Makefile for the sfp-noirq out-of-tree kernel module.
#
# Drop this directory into an OpenWrt SDK/buildroot under package/sfp-noirq/
# (the module sources go in ./src/, copied by scripts/build.sh), then:
#   make defconfig
#   make package/sfp-noirq/compile
#
include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=sfp-noirq
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define KernelPackage/sfp-noirq
  SECTION:=kernel
  CATEGORY:=Kernel modules
  SUBMENU:=Other modules
  TITLE:=Disable a noisy SFP presence (mod-def0) IRQ
  FILES:=$(PKG_BUILD_DIR)/sfp-noirq.ko
  AUTOLOAD:=
endef

define KernelPackage/sfp-noirq/description
  Tiny module that calls disable_irq() on a given IRQ number to suppress the
  electrical chatter of an SFP presence line (mod-def0). Load it with the IRQ
  number as a parameter: modprobe/insmod sfp-noirq irq=N.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./src/* $(PKG_BUILD_DIR)/
endef

define Build/Compile
	$(KERNEL_MAKE) M="$(PKG_BUILD_DIR)" modules
endef

$(eval $(call KernelPackage,sfp-noirq))
