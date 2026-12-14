#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#include <notify.h>
#import "roothide_compat.h"
#import "MTZExtractor.h"
#import "MAMLLockscreenView.h"

#pragma mark - Khai báo Header Riêng tư của SpringBoard (iOS 10 - iOS 18+)

// iOS 13 - iOS 18+
@interface CSCoverSheetViewController : UIViewController
@end

// iOS 10 - iOS 12
@interface SBDashBoardViewController : UIViewController
@end

// Đồng hồ gốc iOS 10 - iOS 15 (và đôi khi tồn tại song song trên iOS 16+)
@interface SBFLockScreenDateView : UIView
@end

// Đồng hồ gốc iOS 16 - iOS 18+
@interface CSProminentDisplayView : UIView
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstanceIfExists;
+ (instancetype)sharedInstance;
- (BOOL)isUILocked;
- (BOOL)isLockScreenVisible;
@end

#pragma mark - Trạng thái Tweak Toàn cục

static BOOL gEnabled = YES;
static BOOL gHideStockClock = YES;
static BOOL gUseThemeWallpaper = YES;
static BOOL gHideInNotificationCenter = YES;
static CGFloat gOverlayOpacity = 1.0;
static NSString *gSelectedThemeId = nil;

static BOOL gCoverSheetVisible = NO;
static BOOL gScreenBlanked = NO;
static BOOL gDeviceLockedFromNotify = YES;

static MAMLLockscreenView *gMAMLView = nil;
static __weak UIView *gStockDateViewLegacy = nil;
static __weak UIView *gStockProminentViewModern = nil;

static int gBlankNotifyToken = 0;
static int gLockNotifyToken = 0;

static BOOL MiLockIsDeviceLocked(void) {
    Class mgrClass = objc_getClass("SBLockScreenManager");
    if (mgrClass) {
        id mgr = nil;
        if ([mgrClass respondsToSelector:@selector(sharedInstanceIfExists)]) {
            mgr = [mgrClass sharedInstanceIfExists];
        } else if ([mgrClass respondsToSelector:@selector(sharedInstance)]) {
            mgr = [mgrClass sharedInstance];
        }
        if (mgr) {
            if ([mgr respondsToSelector:@selector(isUILocked)]) {
                return [mgr isUILocked];
            }
            if ([mgr respondsToSelector:@selector(isLockScreenVisible)]) {
                return [mgr isLockScreenVisible];
            }
        }
    }
    return gDeviceLockedFromNotify;
}

static BOOL MiLockShouldShowOverlay(void) {
    if (!gEnabled || !gMAMLView || !gMAMLView.currentTheme) return NO;
    if (gHideInNotificationCenter && !MiLockIsDeviceLocked()) return NO;
    return YES;
}

static BOOL MiLockShouldHideStockClock(void) {
    return MiLockShouldShowOverlay() && gHideStockClock;
}

static void MiLockSyncVisibilityAndTimer(void) {
    BOOL show = MiLockShouldShowOverlay();
    if (gMAMLView) {
        gMAMLView.hidden = !show;
        gMAMLView.alpha = gOverlayOpacity;
        gMAMLView.useThemeWallpaper = gUseThemeWallpaper;
        BOOL shouldTick = show && gCoverSheetVisible && !gScreenBlanked;
        [gMAMLView setRenderingActive:shouldTick];
        if (shouldTick) {
            [gMAMLView refreshNow];
        }
    }

    BOOL hideClock = MiLockShouldHideStockClock();
    if (gStockDateViewLegacy) {
        gStockDateViewLegacy.hidden = hideClock;
        gStockDateViewLegacy.alpha = hideClock ? 0.0 : 1.0;
    }
    if (gStockProminentViewModern) {
        gStockProminentViewModern.hidden = hideClock;
        gStockProminentViewModern.alpha = hideClock ? 0.0 : 1.0;
    }
}

static void MiLockAttachOverlayToController(UIViewController *vc) {
    if (!vc || !vc.view) return;

    if (!gMAMLView) {
        gMAMLView = [[MAMLLockscreenView alloc] initWithFrame:vc.view.bounds];
        gMAMLView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    } else {
        gMAMLView.frame = vc.view.bounds;
    }

    if (gMAMLView.superview != vc.view) {
        [gMAMLView removeFromSuperview];
        [vc.view insertSubview:gMAMLView atIndex:0];
    } else {
        [vc.view sendSubviewToBack:gMAMLView];
    }
}

static void MiLockReloadPreferencesAndTheme(void) {
    MiLockPrefsSync();

    gEnabled = MiLockPrefBool(@"enabled", YES);
    gHideStockClock = MiLockPrefBool(@"hideStockClock", YES);
    gUseThemeWallpaper = MiLockPrefBool(@"useThemeWallpaper", YES);
    gHideInNotificationCenter = MiLockPrefBool(@"hideInNotificationCenter", YES);

    double rawOpacity = MiLockPrefDouble(@"opacity", 1.0);
    gOverlayOpacity = (CGFloat)fmin(fmax(rawOpacity, 0.1), 1.0);
    gSelectedThemeId = MiLockPrefString(@"selectedThemeId");

    BOOL enabledSnapshot = gEnabled;
    NSString *selectedIdSnapshot = [gSelectedThemeId copy];

    // Giải nén các file .mtz mới ở background để tránh khựng SpringBoard
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [MTZExtractor syncDroppedMTZFiles];

        MTZThemeMetadata *activeTheme = nil;
        if (enabledSnapshot) {
            if (selectedIdSnapshot.length > 0) {
                activeTheme = [MTZExtractor themeWithId:selectedIdSnapshot];
            }
            if (!activeTheme) {
                NSArray<MTZThemeMetadata *> *all = [MTZExtractor installedThemes];
                activeTheme = all.firstObject;
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (gMAMLView) {
                gMAMLView.useThemeWallpaper = gUseThemeWallpaper;
                if (gEnabled && activeTheme) {
                    [gMAMLView loadTheme:activeTheme];
                } else {
                    [gMAMLView loadTheme:nil];
                }
            }
            MiLockSyncVisibilityAndTimer();
        });
    });
}

static void MiLockDarwinPrefsCallback(CFNotificationCenterRef center,
                                      void *observer,
                                      CFStringRef name,
                                      const void *object,
                                      CFDictionaryRef userInfo) {
    MiLockReloadPreferencesAndTheme();
}

#pragma mark - Hook Màn hình khóa iOS 13 - iOS 18+ (CoverSheet)

%group CoverSheetGroup

%hook CSCoverSheetViewController

- (void)viewDidLoad {
    %orig;
    MiLockAttachOverlayToController(self);
    MiLockReloadPreferencesAndTheme();
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    gCoverSheetVisible = YES;
    MiLockAttachOverlayToController(self);
    MiLockSyncVisibilityAndTimer();
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    gCoverSheetVisible = NO;
    MiLockSyncVisibilityAndTimer();
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (gMAMLView && gMAMLView.superview == self.view) {
        if (!CGRectEqualToRect(gMAMLView.frame, self.view.bounds)) {
            gMAMLView.frame = self.view.bounds;
        }
        [self.view sendSubviewToBack:gMAMLView];
    }
}

%end

%end

#pragma mark - Hook Màn hình khóa iOS 10 - iOS 12 (DashBoard)

%group DashBoardLegacyGroup

%hook SBDashBoardViewController

- (void)viewDidLoad {
    %orig;
    MiLockAttachOverlayToController(self);
    MiLockReloadPreferencesAndTheme();
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    gCoverSheetVisible = YES;
    MiLockAttachOverlayToController(self);
    MiLockSyncVisibilityAndTimer();
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    gCoverSheetVisible = NO;
    MiLockSyncVisibilityAndTimer();
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (gMAMLView && gMAMLView.superview == self.view) {
        if (!CGRectEqualToRect(gMAMLView.frame, self.view.bounds)) {
            gMAMLView.frame = self.view.bounds;
        }
        [self.view sendSubviewToBack:gMAMLView];
    }
}

%end

%end

#pragma mark - Hook Đồng hồ mặc định iOS 10 - iOS 15 (SBFLockScreenDateView)

%group LegacyClockGroup

%hook SBFLockScreenDateView

- (void)didMoveToWindow {
    %orig;
    gStockDateViewLegacy = self;
    MiLockSyncVisibilityAndTimer();
}

- (void)layoutSubviews {
    %orig;
    gStockDateViewLegacy = self;
    if (MiLockShouldHideStockClock()) {
        self.hidden = YES;
        self.alpha = 0.0;
    }
}

- (void)setHidden:(BOOL)hidden {
    if (MiLockShouldHideStockClock()) {
        %orig(YES);
        return;
    }
    %orig(hidden);
}

- (void)setAlpha:(CGFloat)alpha {
    if (MiLockShouldHideStockClock()) {
        %orig(0.0);
        return;
    }
    %orig(alpha);
}

%end

%end

#pragma mark - Hook Đồng hồ mặc định iOS 16 - iOS 18+ (CSProminentDisplayView)

%group ModernClockGroup

%hook CSProminentDisplayView

- (void)didMoveToWindow {
    %orig;
    gStockProminentViewModern = self;
    MiLockSyncVisibilityAndTimer();
}

- (void)layoutSubviews {
    %orig;
    gStockProminentViewModern = self;
    if (MiLockShouldHideStockClock()) {
        self.hidden = YES;
        self.alpha = 0.0;
    }
}

- (void)setHidden:(BOOL)hidden {
    if (MiLockShouldHideStockClock()) {
        %orig(YES);
        return;
    }
    %orig(hidden);
}

- (void)setAlpha:(CGFloat)alpha {
    if (MiLockShouldHideStockClock()) {
        %orig(0.0);
        return;
    }
    %orig(alpha);
}

%end

%end

#pragma mark - Constructor Khởi tạo Tweak An Toàn Cho Mọi Phiên Bản iOS

%ctor {
    @autoreleasepool {
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MiLockDarwinPrefsCallback,
            CFSTR(MILOCK_RELOAD_NOTIFICATION),
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );

        // Theo dõi trạng thái tắt/mở màn hình để dừng timer tiết kiệm pin (hoạt động trên mọi iOS 10 - 18+)
        notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &gBlankNotifyToken, dispatch_get_main_queue(), ^(int token) {
            uint64_t blanked = 0;
            if (notify_get_state(token, &blanked) == NOTIFY_STATUS_OK) {
                gScreenBlanked = (blanked != 0);
                MiLockSyncVisibilityAndTimer();
            }
        });

        // Theo dõi trạng thái khóa máy để phân biệt Màn hình khóa với Trung tâm thông báo
        notify_register_dispatch("com.apple.springboard.lockstate", &gLockNotifyToken, dispatch_get_main_queue(), ^(int token) {
            uint64_t locked = 1;
            if (notify_get_state(token, &locked) == NOTIFY_STATUS_OK) {
                gDeviceLockedFromNotify = (locked != 0);
                MiLockSyncVisibilityAndTimer();
            }
        });

        if (objc_getClass("CSCoverSheetViewController")) {
            %init(CoverSheetGroup);
        } else if (objc_getClass("SBDashBoardViewController")) {
            %init(DashBoardLegacyGroup);
        }

        if (objc_getClass("SBFLockScreenDateView")) {
            %init(LegacyClockGroup);
        }
        if (objc_getClass("CSProminentDisplayView")) {
            %init(ModernClockGroup);
        }
    }
}
