THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:15.0

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = GPSSpeedHUD

GPSSpeedHUD_FILES = Tweak.x
GPSSpeedHUD_CFLAGS = -fobjc-arc
GPSSpeedHUD_FRAMEWORKS = UIKit CoreLocation Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
