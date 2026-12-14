ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
    ARCHS = arm64e
    TARGET := iphone:clang:latest:15.0
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
    ARCHS = arm64 arm64e
    TARGET := iphone:clang:latest:15.0
else
    ARCHS = arm64 arm64e
    TARGET := iphone:clang:latest:11.0
endif

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = MiLockPrefs

MiLockPrefs_FILES = MiLockRootListController.m ../Source/MTZExtractor.m
MiLockPrefs_INSTALL_PATH = /Library/PreferenceBundles
MiLockPrefs_CFLAGS = -fobjc-arc -I../Source -I../Compat -Wno-deprecated-declarations -Wno-unguarded-availability-new
MiLockPrefs_FRAMEWORKS = UIKit Foundation CoreGraphics
MiLockPrefs_PRIVATE_FRAMEWORKS = Preferences
MiLockPrefs_LIBRARIES = z

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences"$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist "$(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences/MiLockPrefs.plist"$(ECHO_END)
