TARGET = iphone:clang:17.5:16.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SwapTheIsland

SwapTheIsland_FILES = Tweak.xm
SwapTheIsland_FRAMEWORKS = UIKit
SwapTheIsland_CFLAGS = -fobjc-arc

# make STI_DEBUG=1 (or build.sh debug) logs to the system log with the "[SwapTheIsland]" prefix and to jbroot's /var/mobile/Library/Caches/SwapTheIsland.log
ifeq ($(STI_DEBUG),1)
SwapTheIsland_CFLAGS += -DSTI_DEBUG=1
endif

include $(THEOS_MAKE_PATH)/tweak.mk
