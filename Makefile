ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
    ARCHS = arm64e
    TARGET := iphone:clang:latest:15.0
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
    ARCHS = arm64 arm64e
    TARGET := iphone:clang:latest:15.0
else
    # Rootful: hỗ trợ rộng từ iOS 11.0 (arm64) đến iOS 18+ (arm64 / arm64e)
    ARCHS = arm64 arm64e
    TARGET := iphone:clang:latest:11.0
endif

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MiLockiOS

MiLockiOS_FILES = Tweak.x Source/MTZExtractor.m Source/MAMLExprEval.c Source/MAMLLockscreenView.m
MiLockiOS_CFLAGS = -fobjc-arc -ISource -ICompat -Wno-deprecated-declarations -Wno-unguarded-availability-new
MiLockiOS_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
MiLockiOS_LIBRARIES = z

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
