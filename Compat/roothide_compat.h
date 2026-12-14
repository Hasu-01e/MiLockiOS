#ifndef MILOCK_ROOTHIDE_COMPAT_H
#define MILOCK_ROOTHIDE_COMPAT_H

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

/*
 * Tương thích 3 chuẩn Jailbreak (Rootful, Rootless, RootHide) & mọi iOS (10 - 18+):
 * - Nếu biên dịch với roothide/theos: dùng jbroot() chính thức.
 * - Nếu biên dịch bằng Theos gốc: fallback tự động nhận diện /var/jb (Rootless) hoặc / (Rootful).
 */
#if __has_include(<roothide.h>)
    #include <roothide.h>
    #define MILOCK_JBROOT_PATH(nsPath) jbroot(nsPath)
#else
    static inline NSString *MiLockFallbackJBRoot(NSString *path) {
        if (!path) return nil;
        if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"]) {
            if ([path hasPrefix:@"/var/jb"]) return path;
            return [@"/var/jb" stringByAppendingPathComponent:path];
        }
        return path;
    }
    #define MILOCK_JBROOT_PATH(nsPath) MiLockFallbackJBRoot(nsPath)
#endif

static inline NSString *MiLockThemesBaseDir(void) {
    return MILOCK_JBROOT_PATH(@"/var/mobile/Library/MiLockiOS");
}

static inline NSString *MiLockMTZDropDir(void) {
    return [MiLockThemesBaseDir() stringByAppendingPathComponent:@"MTZ"];
}

static inline NSString *MiLockExtractedThemesDir(void) {
    return [MiLockThemesBaseDir() stringByAppendingPathComponent:@"Extracted"];
}

#define MILOCK_PREFS_SUITE @"com.antigravity.milockios"
#define MILOCK_RELOAD_NOTIFICATION "com.antigravity.milockios/ReloadPrefs"

/// Kiểm tra phiên bản iOS ở runtime bằng Foundation (tránh dùng `@available` vì Linux clang-11 thiếu `___isOSVersionAtLeast`)
static inline BOOL MiLockSystemVersionAtLeast(NSInteger major, NSInteger minor) {
    NSOperatingSystemVersion v = { major, minor, 0 };
    return [[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:v];
}

#pragma mark - Đọc/Ghi Cài Đặt Đồng Bộ Tức Thì Qua CFPreferences (Không Bị Cache Cũ Giữa Settings & SpringBoard)

static inline void MiLockPrefsSync(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)MILOCK_PREFS_SUITE);
}

static inline id MiLockPrefObject(NSString *key) {
    if (!key) return nil;
    CFPropertyListRef val = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                      (__bridge CFStringRef)MILOCK_PREFS_SUITE);
    if (!val) return nil;
    return CFBridgingRelease(val);
}

static inline BOOL MiLockPrefBool(NSString *key, BOOL defaultValue) {
    id val = MiLockPrefObject(key);
    if ([val isKindOfClass:[NSNumber class]]) {
        return [val boolValue];
    }
    return defaultValue;
}

static inline double MiLockPrefDouble(NSString *key, double defaultValue) {
    id val = MiLockPrefObject(key);
    if ([val isKindOfClass:[NSNumber class]]) {
        return [val doubleValue];
    }
    return defaultValue;
}

static inline NSString *MiLockPrefString(NSString *key) {
    id val = MiLockPrefObject(key);
    if ([val isKindOfClass:[NSString class]]) {
        return (NSString *)val;
    }
    return nil;
}

static inline void MiLockPrefSetObject(NSString *key, id value) {
    if (!key) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)MILOCK_PREFS_SUITE);
    CFPreferencesAppSynchronize((__bridge CFStringRef)MILOCK_PREFS_SUITE);
}

#endif /* MILOCK_ROOTHIDE_COMPAT_H */
