THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = GPSSpeedHUDPrefs

GPSSpeedHUDPrefs_FILES = GPSRootListController.m
GPSSpeedHUDPrefs_FRAMEWORKS = UIKit CoreFoundation
GPSSpeedHUDPrefs_PRIVATE_FRAMEWORKS = Preferences
GPSSpeedHUDPrefs_INSTALL_PATH = /Library/PreferenceBundles
GPSSpeedHUDPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences/GPSSpeedHUDPrefs.plist$(ECHO_END)
