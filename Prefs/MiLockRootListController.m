#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import "roothide_compat.h"
#import "MTZExtractor.h"

#if __has_include(<Preferences/PSListController.h>)
    #import <Preferences/PSListController.h>
    #import <Preferences/PSSpecifier.h>
#else
    typedef NS_ENUM(NSInteger, PSCellType) {
        PSGroupCell = 0,
        PSLinkCell = 1,
        PSLinkListCell = 2,
        PSListItemCell = 3,
        PSTitleValueCell = 4,
        PSSliderCell = 5,
        PSSwitchCell = 6,
        PSStaticTextCell = 7,
        PSEditTextCell = 8,
        PSSegmentCell = 9,
        PSGiantIconCell = 10,
        PSGiantCell = 11,
        PSSecureEditTextCell = 12,
        PSButtonCell = 13,
        PSEditTextViewCell = 14,
    };

    @interface PSSpecifier : NSObject
    @property (nonatomic, retain) NSString *name;
    + (instancetype)preferenceSpecifierNamed:(NSString *)title
                                      target:(id)target
                                         set:(SEL)set
                                         get:(SEL)get
                                      detail:(Class)detail
                                        cell:(PSCellType)cell
                                        edit:(Class)edit;
    + (instancetype)groupSpecifierWithName:(NSString *)name;
    - (void)setProperty:(id)value forKey:(NSString *)key;
    - (id)propertyForKey:(NSString *)key;
    @property (nonatomic, assign) SEL buttonAction;
    @end

    @interface PSListController : UIViewController {
        NSArray *_specifiers;
    }
    - (NSArray *)loadSpecifiersFromPlistName:(NSString *)plistName target:(id)target;
    - (void)reloadSpecifiers;
    @end
#endif

@protocol MiLockModernDocPicker <NSObject>
- (instancetype)initForOpeningContentTypes:(NSArray *)contentTypes asCopy:(BOOL)asCopy;
@end

@interface MiLockRootListController : PSListController <UIDocumentPickerDelegate>
@end

@implementation MiLockRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *specs = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        if (!specs) specs = [NSMutableArray array];

        MiLockPrefsSync();
        NSArray<MTZThemeMetadata *> *themes = [MTZExtractor installedThemes];
        NSString *selectedId = MiLockPrefString(@"selectedThemeId");
        if (selectedId.length == 0 && themes.count > 0) {
            selectedId = themes.firstObject.themeId;
        }

        NSString *groupTitle = [NSString stringWithFormat:@"Danh sách Theme đã nạp (%lu)", (unsigned long)themes.count];
        PSSpecifier *themeGroup = [PSSpecifier groupSpecifierWithName:groupTitle];
        NSString *dropHint = [NSString stringWithFormat:@"iOS %@ — Bạn cũng có thể chép nhiều file .mtz qua Filza/SSH vào:\n%@",
                              [UIDevice currentDevice].systemVersion,
                              MiLockMTZDropDir()];
        [themeGroup setProperty:dropHint forKey:@"footerText"];
        [specs addObject:themeGroup];

        if (themes.count == 0) {
            PSSpecifier *emptySpec = [PSSpecifier preferenceSpecifierNamed:@"Chưa có theme nào (Hãy bấm Nạp file .mtz)"
                                                                    target:self
                                                                       set:NULL
                                                                       get:NULL
                                                                    detail:Nil
                                                                      cell:PSStaticTextCell
                                                                      edit:Nil];
            [specs addObject:emptySpec];
        } else {
            for (MTZThemeMetadata *meta in themes) {
                BOOL isCurrent = [meta.themeId isEqualToString:selectedId];
                NSString *checkPrefix = isCurrent ? @"✓ " : @"   ";
                NSString *kind = meta.manifestPath ? @"MAML" : @"Wallpaper";
                NSString *label = [NSString stringWithFormat:@"%@%@ (%@ - %@)", checkPrefix, meta.title, meta.author, kind];

                PSSpecifier *item = [PSSpecifier preferenceSpecifierNamed:label
                                                                   target:self
                                                                      set:NULL
                                                                      get:NULL
                                                                   detail:Nil
                                                                     cell:PSButtonCell
                                                                     edit:Nil];
                item.buttonAction = @selector(selectThemeSpecifier:);
                [item setProperty:meta.themeId forKey:@"milockThemeId"];
                [specs addObject:item];
            }
        }

        _specifiers = [specs copy];
    }
    return _specifiers;
}

- (void)notifySpringBoard {
    MiLockPrefsSync();
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR(MILOCK_RELOAD_NOTIFICATION),
        NULL,
        NULL,
        true
    );
}

- (void)showAlertTitle:(NSString *)title message:(NSString *)message {
    if (!self.view.window || self.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)selectThemeSpecifier:(PSSpecifier *)specifier {
    NSString *themeId = [specifier propertyForKey:@"milockThemeId"];
    if (themeId.length == 0) return;

    MiLockPrefSetObject(@"selectedThemeId", themeId);
    [self notifySpringBoard];
    [self reloadSpecifiers];
}

- (void)rescanThemesTapped:(PSSpecifier *)specifier {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [MTZExtractor syncDroppedMTZFiles];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self notifySpringBoard];
            [self reloadSpecifiers];
        });
    });
}

- (void)deleteSelectedThemeTapped:(PSSpecifier *)specifier {
    MiLockPrefsSync();
    NSArray<MTZThemeMetadata *> *themes = [MTZExtractor installedThemes];
    NSString *selectedId = MiLockPrefString(@"selectedThemeId");
    if (selectedId.length == 0 && themes.count > 0) {
        selectedId = themes.firstObject.themeId;
    }

    MTZThemeMetadata *targetMeta = selectedId.length > 0 ? [MTZExtractor themeWithId:selectedId] : nil;
    if (!targetMeta) {
        [self showAlertTitle:@"Thông báo" message:@"Hiện không có theme nào để xóa."];
        return;
    }

    NSString *msg = [NSString stringWithFormat:@"Bạn có chắc muốn xóa theme \"%@\" khỏi máy?", targetMeta.title];
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Xóa Theme"
                                                                     message:msg
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [MTZExtractor deleteThemeWithId:targetMeta.themeId];
        NSArray<MTZThemeMetadata *> *remaining = [MTZExtractor installedThemes];
        MiLockPrefSetObject(@"selectedThemeId", remaining.firstObject.themeId ?: @"");
        [self notifySpringBoard];
        [self reloadSpecifiers];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)importMTZTapped:(PSSpecifier *)specifier {
    UIDocumentPickerViewController *picker = nil;

    // Trên iOS 14–18+: dùng API hiện đại với UTTypeItem (an toàn ARC 100%, không cần link cứng UniformTypeIdentifiers)
    if (MiLockSystemVersionAtLeast(14, 0)) {
        Class utTypeClass = NSClassFromString(@"UTType");
        SEL typeWithIdSel = NSSelectorFromString(@"typeWithIdentifier:");
        if (utTypeClass && [utTypeClass respondsToSelector:typeWithIdSel] &&
            [UIDocumentPickerViewController instancesRespondToSelector:@selector(initForOpeningContentTypes:asCopy:)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id itemType = [utTypeClass performSelector:typeWithIdSel withObject:@"public.item"];
#pragma clang diagnostic pop
            if (itemType) {
               picker = (UIDocumentPickerViewController *)[(id<MiLockModernDocPicker>)[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[itemType] asCopy:YES];
            }
        }
    }

    // Fallback chuẩn cho iOS 10–13 (và phòng hờ nếu runtime lookup không khả dụng)
    if (!picker) {
        picker = [[UIDocumentPickerViewController alloc]
            initWithDocumentTypes:@[@"public.item", @"public.data", @"public.archive"]
                           inMode:UIDocumentPickerModeImport];
    }

    picker.delegate = self;
    if ([picker respondsToSelector:@selector(setAllowsMultipleSelection:)]) {
        picker.allowsMultipleSelection = NO;
    }
    [self presentViewController:picker animated:YES completion:nil];
}

// iOS 11 - iOS 18+
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self handlePickedMTZURL:urls.firstObject];
}

// iOS 10
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    [self handlePickedMTZURL:url];
}

- (void)handlePickedMTZURL:(NSURL *)pickedURL {
    if (!pickedURL) return;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL accessing = [pickedURL startAccessingSecurityScopedResource];

        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:MiLockMTZDropDir() withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *fileName = pickedURL.lastPathComponent ?: @"imported_theme.mtz";
        NSString *destPath = [MiLockMTZDropDir() stringByAppendingPathComponent:fileName];
        [fm removeItemAtPath:destPath error:nil];

        NSError *copyErr = nil;
        NSString *sourcePath = pickedURL.path;
        BOOL copied = sourcePath ? [fm copyItemAtPath:sourcePath toPath:destPath error:&copyErr] : NO;

        // Giải nén TRONG phạm vi SecurityScopedResource để không bị lỗi mất quyền đọc khi fallback
        NSError *importErr = nil;
        MTZThemeMetadata *meta = [MTZExtractor importMTZAtPath:(copied ? destPath : sourcePath) error:&importErr];

        if (accessing) {
            [pickedURL stopAccessingSecurityScopedResource];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (meta) {
                MiLockPrefSetObject(@"selectedThemeId", meta.themeId);
                MiLockPrefSetObject(@"enabled", @YES);

                [self notifySpringBoard];
                [self reloadSpecifiers];

                NSString *msg = [NSString stringWithFormat:@"Đã nạp thành công theme \"%@\"!\nKhóa màn hình để xem ngay.", meta.title];
                [self showAlertTitle:@"Thành công" message:msg];
            } else {
                NSString *errMsg = importErr.localizedDescription ?: @"Không thể giải nén file .mtz này.";
                [self showAlertTitle:@"Lỗi nạp file .mtz" message:errMsg];
            }
        });
    });
}

@end
