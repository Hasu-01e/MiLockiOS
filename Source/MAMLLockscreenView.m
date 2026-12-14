#import "MAMLLockscreenView.h"
#import "MAMLExprEval.h"
#import "roothide_compat.h"
#include <math.h>
#include <ctype.h>

#pragma mark - Weak Proxy tránh Retain Cycle cho NSTimer

@interface MAMLWeakTimerTarget : NSObject
@property (nonatomic, weak) id target;
@property (nonatomic, assign) SEL selector;
@end

@implementation MAMLWeakTimerTarget
- (void)fire:(NSTimer *)timer {
    id strongTarget = self.target;
    if (strongTarget && [strongTarget respondsToSelector:self.selector]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [strongTarget performSelector:self.selector];
#pragma clang diagnostic pop
    } else {
        [timer invalidate];
    }
}
@end

#pragma mark - Mô hình Node XML của MAML

@interface MAMLNode : NSObject
@property (nonatomic, copy) NSString *tag;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *attrs;
@property (nonatomic, strong) NSMutableArray<MAMLNode *> *children;
@property (nonatomic, weak) UIView *renderedView;
@property (nonatomic, strong) NSMutableArray<UIImageView *> *digitViews;
@end

@implementation MAMLNode
- (instancetype)initWithTag:(NSString *)tag attributes:(NSDictionary *)attrs {
    if ((self = [super init])) {
        _tag = [tag copy];
        _attrs = [attrs copy] ?: @{};
        _children = [NSMutableArray array];
    }
    return self;
}
@end

#pragma mark - XML Parser cho advance/manifest.xml

@interface MAMLManifestParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) MAMLNode *rootNode;
@property (nonatomic, strong) NSMutableArray<MAMLNode *> *stack;
@end

@implementation MAMLManifestParser

- (instancetype)init {
    if ((self = [super init])) {
        _stack = [NSMutableArray array];
    }
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
    attributes:(NSDictionary<NSString *,NSString *> *)attributeDict {
    MAMLNode *node = [[MAMLNode alloc] initWithTag:elementName attributes:attributeDict];
    if (!self.rootNode) {
        self.rootNode = node;
    } else {
        [self.stack.lastObject.children addObject:node];
    }
    [self.stack addObject:node];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    if (self.stack.count > 0) {
        [self.stack removeLastObject];
    }
}

@end

#pragma mark - MAMLLockscreenView Implementation

@interface MAMLLockscreenView ()
@property (nonatomic, strong, readwrite, nullable) MTZThemeMetadata *currentTheme;
@property (nonatomic, strong) MAMLNode *manifestRoot;
@property (nonatomic, copy) NSString *advanceDir;
@property (nonatomic, assign) CGFloat designWidth;
@property (nonatomic, strong) UIImageView *wallpaperView;
@property (nonatomic, strong) UIView *canvasView;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *numVars;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *strVars;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIImage *> *imageCache;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *caseInsensitiveFileMap;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDateFormatter *> *dateFormatterCache;
@property (nonatomic, strong) NSMutableArray<MAMLNode *> *varNodes;
@property (nonatomic, strong) NSTimer *tickTimer;
@end

@implementation MAMLLockscreenView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        // Không chặn thao tác vuốt mở khóa, nhập mật khẩu hoặc cuộn thông báo của iOS
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor clearColor];

        _designWidth = 1080.0;
        _useThemeWallpaper = YES;
        _numVars = [NSMutableDictionary dictionary];
        _strVars = [NSMutableDictionary dictionary];
        _imageCache = [NSMutableDictionary dictionary];
        _caseInsensitiveFileMap = [NSMutableDictionary dictionary];
        _dateFormatterCache = [NSMutableDictionary dictionary];
        _varNodes = [NSMutableArray array];

        _wallpaperView = [[UIImageView alloc] initWithFrame:self.bounds];
        _wallpaperView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
        _wallpaperView.clipsToBounds = YES;
        [self addSubview:_wallpaperView];

        _canvasView = [[UIView alloc] initWithFrame:self.bounds];
        _canvasView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _canvasView.backgroundColor = [UIColor clearColor];
        [self addSubview:_canvasView];

        [[UIDevice currentDevice] setBatteryMonitoringEnabled:YES];
    }
    return self;
}

- (void)dealloc {
    [_tickTimer invalidate];
    _tickTimer = nil;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        [self setRenderingActive:NO];
    }
}

- (void)setUseThemeWallpaper:(BOOL)useThemeWallpaper {
    _useThemeWallpaper = useThemeWallpaper;
    self.wallpaperView.hidden = !useThemeWallpaper;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateVariablesAndViews];
}

#pragma mark - Lập chỉ mục không phân biệt hoa/thường cho tài nguyên ảnh Android trên iOS APFS

- (void)indexAssetsInAdvanceDir:(NSString *)dir {
    [self.caseInsensitiveFileMap removeAllObjects];
    if (dir.length == 0) return;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:dir];
    NSString *rel = nil;
    while ((rel = [en nextObject])) {
        NSString *normalized = [[rel stringByReplacingOccurrencesOfString:@"\\" withString:@"/"] lowercaseString];
        NSString *full = [dir stringByAppendingPathComponent:rel];
        self.caseInsensitiveFileMap[normalized] = full;
    }
}

#pragma mark - Tải Theme & Dựng Cây Giao Diện

- (void)loadTheme:(nullable MTZThemeMetadata *)theme {
    self.currentTheme = theme;
    [self.imageCache removeAllObjects];
    [self.caseInsensitiveFileMap removeAllObjects];
    [self.varNodes removeAllObjects];
    [self.numVars removeAllObjects];
    [self.strVars removeAllObjects];
    self.manifestRoot = nil;
    self.advanceDir = nil;

    for (UIView *sub in self.canvasView.subviews) {
        [sub removeFromSuperview];
    }
    self.wallpaperView.image = nil;

    if (!theme) {
        [self setRenderingActive:NO];
        return;
    }

    // 1. Nạp hình nền từ gói .mtz (nếu có)
    if (theme.wallpaperPath) {
        self.wallpaperView.image = [UIImage imageWithContentsOfFile:theme.wallpaperPath];
    }
    self.wallpaperView.hidden = !self.useThemeWallpaper;

    // 2. Nạp manifest.xml của MAML
    if (theme.manifestPath) {
        self.advanceDir = [theme.manifestPath stringByDeletingLastPathComponent];
        [self indexAssetsInAdvanceDir:self.advanceDir];

        NSData *xmlData = [NSData dataWithContentsOfFile:theme.manifestPath];
        if (xmlData) {
            MAMLManifestParser *parserDelegate = [[MAMLManifestParser alloc] init];
            NSXMLParser *parser = [[NSXMLParser alloc] initWithData:xmlData];
            parser.delegate = parserDelegate;
            if ([parser parse] && parserDelegate.rootNode) {
                self.manifestRoot = parserDelegate.rootNode;
                NSString *sw = self.manifestRoot.attrs[@"screenWidth"];
                CGFloat parsedW = sw.doubleValue;
                self.designWidth = (parsedW > 100.0) ? parsedW : 1080.0;

                [self buildViewsForChildren:self.manifestRoot.children inContainer:self.canvasView];
            }
        }
    }

    [self refreshNow];
}

- (nullable UIImage *)cachedImageNamed:(NSString *)relName {
    if (relName.length == 0 || !self.advanceDir) return nil;

    NSString *cleanRel = [relName stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    while ([cleanRel hasPrefix:@"/"]) cleanRel = [cleanRel substringFromIndex:1];

    UIImage *cached = self.imageCache[cleanRel];
    if (cached) return cached;

    NSString *fullPath = [self.advanceDir stringByAppendingPathComponent:cleanRel];
    UIImage *img = [UIImage imageWithContentsOfFile:fullPath];

    // Fallback tìm không phân biệt hoa/thường trên APFS (fix lỗi vặt mất ảnh từ theme Android)
    if (!img) {
        NSString *mappedPath = self.caseInsensitiveFileMap[cleanRel.lowercaseString];
        if (mappedPath) {
            img = [UIImage imageWithContentsOfFile:mappedPath];
        }
    }
    if (!img && self.currentTheme.wallpaperPath && [cleanRel.lowercaseString containsString:@"wallpaper"]) {
        img = [UIImage imageWithContentsOfFile:self.currentTheme.wallpaperPath];
    }

    if (img) {
        self.imageCache[cleanRel] = img;
    }
    return img;
}

- (CGSize)pixelSizeOfImage:(nullable UIImage *)img {
    if (!img) return CGSizeZero;
    CGImageRef cg = img.CGImage;
    if (cg) {
        return CGSizeMake((CGFloat)CGImageGetWidth(cg), (CGFloat)CGImageGetHeight(cg));
    }
    return CGSizeMake(img.size.width * img.scale, img.size.height * img.scale);
}

- (void)buildViewsForChildren:(NSArray<MAMLNode *> *)nodes inContainer:(UIView *)container {
    for (MAMLNode *node in nodes) {
        NSString *tag = node.tag;

        if ([tag isEqualToString:@"Var"]) {
            [self.varNodes addObject:node];
            continue;
        }

        if ([tag isEqualToString:@"Wallpaper"]) {
            continue;
        }

        if ([tag isEqualToString:@"Group"] ||
            [tag isEqualToString:@"Unlocker"] ||
            [tag isEqualToString:@"NormalState"] ||
            [tag isEqualToString:@"StartPoint"]) {
            UIView *groupView = [[UIView alloc] initWithFrame:container.bounds];
            groupView.backgroundColor = [UIColor clearColor];
            [container addSubview:groupView];
            node.renderedView = groupView;
            [self buildViewsForChildren:node.children inContainer:groupView];
            continue;
        }

        if ([tag isEqualToString:@"Rectangle"] || [tag isEqualToString:@"Circle"]) {
            UIView *shapeView = [[UIView alloc] initWithFrame:CGRectZero];
            shapeView.clipsToBounds = YES;
            [container addSubview:shapeView];
            node.renderedView = shapeView;
            continue;
        }

        if ([tag isEqualToString:@"Image"]) {
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
            iv.contentMode = UIViewContentModeScaleToFill;
            [container addSubview:iv];
            node.renderedView = iv;
            continue;
        }

        if ([tag isEqualToString:@"Time"]) {
            NSString *src = node.attrs[@"src"];
            if (src.length > 0) {
                UIView *clockContainer = [[UIView alloc] initWithFrame:CGRectZero];
                clockContainer.backgroundColor = [UIColor clearColor];
                node.digitViews = [NSMutableArray arrayWithCapacity:5];
                for (int i = 0; i < 5; i++) {
                    UIImageView *dv = [[UIImageView alloc] initWithFrame:CGRectZero];
                    dv.contentMode = UIViewContentModeScaleAspectFit;
                    [clockContainer addSubview:dv];
                    [node.digitViews addObject:dv];
                }
                [container addSubview:clockContainer];
                node.renderedView = clockContainer;
            } else {
                UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
                lbl.backgroundColor = [UIColor clearColor];
                [container addSubview:lbl];
                node.renderedView = lbl;
            }
            continue;
        }

        if ([tag isEqualToString:@"DateTime"] || [tag isEqualToString:@"Text"]) {
            UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
            lbl.backgroundColor = [UIColor clearColor];
            lbl.numberOfLines = [node.attrs[@"multiLine"] isEqualToString:@"true"] ? 0 : 1;
            [container addSubview:lbl];
            node.renderedView = lbl;
            continue;
        }
    }
}

#pragma mark - Cập nhật Biến Động & Dựng Tọa Độ

- (void)setRenderingActive:(BOOL)active {
    if (active && self.currentTheme) {
        if (self.tickTimer && self.tickTimer.isValid) return;
        [self updateVariablesAndViews];

        MAMLWeakTimerTarget *proxy = [[MAMLWeakTimerTarget alloc] init];
        proxy.target = self;
        proxy.selector = @selector(updateVariablesAndViews);

        self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                          target:proxy
                                                        selector:@selector(fire:)
                                                        userInfo:nil
                                                         repeats:YES];
        // Cho phép hệ thống gom lịch 0.1s để tối ưu pin tối đa trên iOS
        if ([self.tickTimer respondsToSelector:@selector(setTolerance:)]) {
            self.tickTimer.tolerance = 0.1;
        }
    } else {
        [self.tickTimer invalidate];
        self.tickTimer = nil;
    }
}

- (void)refreshNow {
    [self updateVariablesAndViews];
}

- (double)evalNumber:(nullable NSString *)expr defaultValue:(double)defVal {
    if (!expr || expr.length == 0) return defVal;

    NSMutableString *expanded = [expr mutableCopy];
    // Thay biến #varName theo độ dài tên giảm dần để tránh trùng tiền tố (#hour24 vs #hour)
    NSArray<NSString *> *sortedKeys = [self.numVars.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        if (a.length > b.length) return NSOrderedAscending;
        if (a.length < b.length) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    for (NSString *key in sortedKeys) {
        NSString *token = [@"#" stringByAppendingString:key];
        if ([expanded containsString:token]) {
            NSString *valStr = [NSString stringWithFormat:@"%.6g", self.numVars[key].doubleValue];
            [expanded replaceOccurrencesOfString:token withString:valStr options:0 range:NSMakeRange(0, expanded.length)];
        }
    }

    return maml_eval_expr(expanded.UTF8String, defVal);
}

- (UIColor *)colorFromMAMLHex:(nullable NSString *)hexStr alphaOverride:(CGFloat)alphaMul {
    if (!hexStr || hexStr.length == 0) return [UIColor colorWithWhite:1.0 alpha:alphaMul];
    NSString *clean = [hexStr stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"#"]) clean = [clean substringFromIndex:1];

    unsigned int val = 0;
    [[NSScanner scannerWithString:clean] scanHexInt:&val];

    CGFloat a = 1.0, r = 1.0, g = 1.0, b = 1.0;
    if (clean.length == 8) {
        a = ((val >> 24) & 0xFF) / 255.0;
        r = ((val >> 16) & 0xFF) / 255.0;
        g = ((val >> 8)  & 0xFF) / 255.0;
        b = (val & 0xFF) / 255.0;
    } else if (clean.length == 6) {
        r = ((val >> 16) & 0xFF) / 255.0;
        g = ((val >> 8)  & 0xFF) / 255.0;
        b = (val & 0xFF) / 255.0;
    } else if (clean.length == 3) {
        r = (((val >> 8) & 0xF) * 17) / 255.0;
        g = (((val >> 4) & 0xF) * 17) / 255.0;
        b = ((val & 0xF) * 17) / 255.0;
    }
    return [UIColor colorWithRed:r green:g blue:b alpha:(a * alphaMul)];
}

- (void)updateSystemVariablesWithScale:(CGFloat)scale {
    CGSize boundsSize = self.bounds.size;
    CGFloat designH = (scale > 0.0001) ? (boundsSize.height / scale) : 2340.0;

    self.numVars[@"screen_width"]  = @(self.designWidth);
    self.numVars[@"screen_height"] = @(designH);
    self.numVars[@"view_width"]    = @(self.designWidth);
    self.numVars[@"view_height"]   = @(designH);

    NSDate *now = [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *comp = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay |
                                              NSCalendarUnitWeekday | NSCalendarUnitHour | NSCalendarUnitMinute |
                                              NSCalendarUnitSecond)
                                    fromDate:now];

    NSInteger h24 = comp.hour;
    NSInteger h12 = h24 % 12;
    if (h12 == 0) h12 = 12;

    self.numVars[@"time_sys"]    = @(floor(now.timeIntervalSince1970 * 1000.0));
    self.numVars[@"year"]        = @(comp.year);
    self.numVars[@"month"]       = @(comp.month - 1);
    self.numVars[@"month1"]      = @(comp.month);
    self.numVars[@"date"]        = @(comp.day);
    self.numVars[@"day_of_week"] = @(comp.weekday);
    self.numVars[@"hour"]        = @(h24);
    self.numVars[@"hour24"]      = @(h24);
    self.numVars[@"hour12"]      = @(h12);
    self.numVars[@"minute"]      = @(comp.minute);
    self.numVars[@"second"]      = @(comp.second);
    self.numVars[@"ampm"]        = @(h24 >= 12 ? 1 : 0);
    self.numVars[@"time_format"] = @(1);

    float batt = [UIDevice currentDevice].batteryLevel;
    int battPct = (batt < 0.0f) ? 100 : (int)roundf(batt * 100.0f);
    UIDeviceBatteryState bState = [UIDevice currentDevice].batteryState;
    int mamlBattState = (bState == UIDeviceBatteryStateCharging) ? 1 : ((bState == UIDeviceBatteryStateFull) ? 3 : 0);

    self.numVars[@"battery_level"] = @(battPct);
    self.numVars[@"battery_state"] = @(mamlBattState);
    self.numVars[@"charge_wire"]   = @(mamlBattState == 1 || mamlBattState == 3 ? 1 : 0);
    self.strVars[@"battery_level"] = [NSString stringWithFormat:@"%d%%", battPct];

    BOOL isDark = NO;
    if (MiLockSystemVersionAtLeast(13, 0) &&
        [self.traitCollection respondsToSelector:@selector(userInterfaceStyle)]) {
        isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    }
    self.numVars[@"darkmode"] = @(isDark ? 1 : 0);

    // Tính các thẻ <Var> tuỳ chỉnh trong manifest.xml
    for (MAMLNode *vNode in self.varNodes) {
        NSString *name = vNode.attrs[@"name"];
        NSString *expr = vNode.attrs[@"expression"];
        NSString *type = vNode.attrs[@"type"];
        if (name.length == 0 || expr.length == 0) continue;

        if ([type isEqualToString:@"string"]) {
            NSString *cleaned = [expr stringByReplacingOccurrencesOfString:@"'" withString:@""];
            self.strVars[name] = cleaned;
        } else {
            self.numVars[name] = @([self evalNumber:expr defaultValue:0.0]);
        }
    }
}

- (CGRect)alignedFrameAtX:(CGFloat)x y:(CGFloat)y width:(CGFloat)w height:(CGFloat)h
                    align:(nullable NSString *)align alignV:(nullable NSString *)alignV {
    if ([align isEqualToString:@"center"]) {
        x -= w * 0.5;
    } else if ([align isEqualToString:@"right"]) {
        x -= w;
    }
    if ([alignV isEqualToString:@"center"]) {
        y -= h * 0.5;
    } else if ([alignV isEqualToString:@"bottom"]) {
        y -= h;
    }
    return CGRectMake(x, y, w, h);
}

- (NSString *)resolveSpriteFileWithBase:(NSString *)src suffix:(NSString *)suffix {
    NSString *ext = [src pathExtension];
    NSString *stem = [src stringByDeletingPathExtension];
    if (ext.length == 0) ext = @"png";
    return [NSString stringWithFormat:@"%@_%@.%@", stem, suffix, ext];
}

- (NSString *)formattedDateString:(NSString *)mamlFormat {
    NSString *fmt = mamlFormat.length > 0 ? mamlFormat : @"EEEE, dd/MM";
    fmt = [fmt stringByReplacingOccurrencesOfString:@"NNNN" withString:@"EEEE"];
    fmt = [fmt stringByReplacingOccurrencesOfString:@"nnn" withString:@"EEE"];

    NSDateFormatter *df = self.dateFormatterCache[fmt];
    if (!df) {
        df = [[NSDateFormatter alloc] init];
        df.locale = [NSLocale currentLocale];
        df.dateFormat = fmt;
        self.dateFormatterCache[fmt] = df;
    }
    return [df stringFromDate:[NSDate date]] ?: @"";
}

/// Tách danh sách tham số `paras="#a, ifelse(#b,1,2), @c"` tôn trọng dấu ngoặc đơn
- (NSArray<NSString *> *)splitParas:(NSString *)paras {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSMutableString *cur = [NSMutableString string];
    int depth = 0;

    for (NSUInteger i = 0; i < paras.length; i++) {
        unichar c = [paras characterAtIndex:i];
        if (c == '(') depth++;
        else if (c == ')' && depth > 0) depth--;

        if (c == ',' && depth == 0) {
            [parts addObject:[cur stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
            [cur setString:@""];
        } else {
            [cur appendFormat:@"%C", c];
        }
    }
    if (cur.length > 0) {
        [parts addObject:[cur stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
    }
    return parts;
}

/// Format chuỗi MAML hỗ trợ nhiều tham số `%d`, `%02d`, `%.1f`, `%s` và escape `%%` -> `%`
- (NSString *)formatMAMLString:(NSString *)fmt paras:(nullable NSString *)paras {
    if (!fmt) return @"";
    NSArray<NSString *> *args = paras.length > 0 ? [self splitParas:paras] : @[];
    NSUInteger argIdx = 0;

    NSMutableString *out = [NSMutableString stringWithCapacity:fmt.length + 16];
    NSUInteger i = 0;
    while (i < fmt.length) {
        unichar c = [fmt characterAtIndex:i];
        if (c == '%' && i + 1 < fmt.length) {
            unichar next = [fmt characterAtIndex:i + 1];
            if (next == '%') {
                [out appendString:@"%"];
                i += 2;
                continue;
            }
            // Quét định dạng printf cơ bản: %[0-9.]*[dfs]
            NSUInteger j = i + 1;
            while (j < fmt.length) {
                unichar spec = [fmt characterAtIndex:j];
                if (spec == 'd' || spec == 'i' || spec == 'f' || spec == 's') {
                    NSString *argExpr = (argIdx < args.count) ? args[argIdx++] : nil;
                    NSString *subFmt = [fmt substringWithRange:NSMakeRange(i, j - i + 1)];
                    if (spec == 's') {
                        NSString *strVal = @"";
                        if (argExpr.length > 0) {
                            if ([argExpr hasPrefix:@"@"]) {
                                strVal = self.strVars[[argExpr substringFromIndex:1]] ?: @"";
                            } else {
                                strVal = [NSString stringWithFormat:@"%g", [self evalNumber:argExpr defaultValue:0.0]];
                            }
                        }
                        [out appendString:strVal];
                    } else if (spec == 'f') {
                        double dv = [self evalNumber:argExpr defaultValue:0.0];
                        [out appendFormat:@"%g", dv];
                    } else {
                        int iv = (int)llround([self evalNumber:argExpr defaultValue:0.0]);
                        // Hỗ trợ %02d bằng zero-padding đơn giản
                        if ([subFmt containsString:@"02"]) {
                            [out appendFormat:@"%02d", iv];
                        } else {
                            [out appendFormat:@"%d", iv];
                        }
                    }
                    i = j + 1;
                    goto nextChar;
                }
                if (!((spec >= '0' && spec <= '9') || spec == '.' || spec == '-' || spec == '+')) {
                    break;
                }
                j++;
            }
        }
        [out appendFormat:@"%C", c];
        i++;
    nextChar:;
    }
    return out;
}

- (void)updateVariablesAndViews {
    if (!self.currentTheme || self.bounds.size.width <= 0.5) return;

    CGFloat scale = self.bounds.size.width / MAX(self.designWidth, 1.0);
    [self updateSystemVariablesWithScale:scale];

    if (self.manifestRoot) {
        [self updateNodes:self.manifestRoot.children scale:scale];
    }
}

- (void)updateNodes:(NSArray<MAMLNode *> *)nodes scale:(CGFloat)scale {
    for (MAMLNode *node in nodes) {
        UIView *v = node.renderedView;
        if (!v) continue;

        // Kiểm tra visibility & alpha (MAML dùng alpha từ 0..255)
        NSString *visExpr = node.attrs[@"visibility"];
        if (visExpr.length > 0) {
            BOOL isVisible = [visExpr isEqualToString:@"true"] || ([self evalNumber:visExpr defaultValue:1.0] > 0.0);
            if ([visExpr isEqualToString:@"false"]) isVisible = NO;
            v.hidden = !isVisible;
            if (v.hidden) continue;
        } else {
            v.hidden = NO;
        }

        double rawAlpha = [self evalNumber:node.attrs[@"alpha"] defaultValue:255.0];
        CGFloat alpha = (CGFloat)fmin(fmax(rawAlpha / 255.0, 0.0), 1.0);
        v.alpha = alpha;

        CGFloat x = (CGFloat)[self evalNumber:node.attrs[@"x"] defaultValue:0.0] * scale;
        CGFloat y = (CGFloat)[self evalNumber:node.attrs[@"y"] defaultValue:0.0] * scale;
        NSString *align  = node.attrs[@"align"];
        NSString *alignV = node.attrs[@"alignV"];
        NSString *tag    = node.tag;

        if ([tag isEqualToString:@"Group"] ||
            [tag isEqualToString:@"Unlocker"] ||
            [tag isEqualToString:@"NormalState"] ||
            [tag isEqualToString:@"StartPoint"]) {
            v.frame = CGRectMake(x, y, self.bounds.size.width, self.bounds.size.height);
            [self updateNodes:node.children scale:scale];
            continue;
        }

        if ([tag isEqualToString:@"Rectangle"] || [tag isEqualToString:@"Circle"]) {
            CGFloat w = 0.0, h = 0.0, radius = 0.0;
            if ([tag isEqualToString:@"Circle"]) {
                CGFloat r = (CGFloat)[self evalNumber:node.attrs[@"r"] defaultValue:50.0] * scale;
                w = r * 2.0;
                h = r * 2.0;
                radius = r;
                if (!align) align = @"center";
                if (!alignV) alignV = @"center";
            } else {
                w = (CGFloat)[self evalNumber:node.attrs[@"w"] defaultValue:100.0] * scale;
                h = (CGFloat)[self evalNumber:node.attrs[@"h"] defaultValue:100.0] * scale;
                NSString *crStr = node.attrs[@"cornerRadius"];
                if (crStr.length > 0) {
                    NSString *firstPart = [crStr componentsSeparatedByString:@","].firstObject;
                    radius = (CGFloat)[self evalNumber:firstPart defaultValue:0.0] * scale;
                }
            }
            v.frame = [self alignedFrameAtX:x y:y width:w height:h align:align alignV:alignV];
            v.layer.cornerRadius = radius;

            NSString *fillHex = node.attrs[@"fillColor"];
            v.backgroundColor = fillHex.length > 0 ? [self colorFromMAMLHex:fillHex alphaOverride:1.0] : [UIColor clearColor];

            NSString *strokeHex = node.attrs[@"strokeColor"];
            if (strokeHex.length > 0) {
                v.layer.borderColor = [self colorFromMAMLHex:strokeHex alphaOverride:1.0].CGColor;
                v.layer.borderWidth = (CGFloat)[self evalNumber:node.attrs[@"weight"] defaultValue:2.0] * scale;
            } else {
                v.layer.borderWidth = 0.0;
            }
            continue;
        }

        if ([tag isEqualToString:@"Image"]) {
            UIImageView *iv = (UIImageView *)v;
            NSString *src = node.attrs[@"src"];
            NSString *srcidExpr = node.attrs[@"srcid"];
            NSString *resolvedName = src;
            if (src.length > 0 && srcidExpr.length > 0) {
                int idx = (int)floor([self evalNumber:srcidExpr defaultValue:0.0]);
                resolvedName = [self resolveSpriteFileWithBase:src suffix:[NSString stringWithFormat:@"%d", MAX(idx, 0)]];
            }

            UIImage *img = [self cachedImageNamed:resolvedName];
            if (!img && resolvedName != src) {
                img = [self cachedImageNamed:src];
            }
            iv.image = img;

            CGSize pxSize = [self pixelSizeOfImage:img];
            BOOL hasW = (node.attrs[@"w"].length > 0);
            BOOL hasH = (node.attrs[@"h"].length > 0);
            CGFloat w = hasW ? ((CGFloat)[self evalNumber:node.attrs[@"w"] defaultValue:pxSize.width] * scale) : (pxSize.width * scale);
            CGFloat h = hasH ? ((CGFloat)[self evalNumber:node.attrs[@"h"] defaultValue:pxSize.height] * scale) : (pxSize.height * scale);

            // Giữ đúng tỉ lệ ảnh khi manifest chỉ khai báo 1 chiều w hoặc h
            if (hasW && !hasH && pxSize.width > 0.5) {
                h = w * (pxSize.height / pxSize.width);
            } else if (!hasW && hasH && pxSize.height > 0.5) {
                w = h * (pxSize.width / pxSize.height);
            }

            iv.transform = CGAffineTransformIdentity;
            iv.frame = [self alignedFrameAtX:x y:y width:w height:h align:align alignV:alignV];

            NSString *angleExpr = node.attrs[@"angle"] ?: node.attrs[@"rotation"];
            if (angleExpr.length > 0) {
                CGFloat deg = (CGFloat)[self evalNumber:angleExpr defaultValue:0.0];
                iv.transform = CGAffineTransformMakeRotation(deg * (CGFloat)M_PI / 180.0f);
            }
            continue;
        }

        if ([tag isEqualToString:@"Time"] && node.digitViews.count == 5) {
            NSString *src = node.attrs[@"src"];
            CGFloat space = (CGFloat)[self evalNumber:node.attrs[@"space"] defaultValue:4.0] * scale;
            int h24 = self.numVars[@"hour24"].intValue;
            int min = self.numVars[@"minute"].intValue;

            NSArray<NSString *> *suffixes = @[
                [NSString stringWithFormat:@"%d", (h24 / 10) % 10],
                [NSString stringWithFormat:@"%d", h24 % 10],
                @"dot",
                [NSString stringWithFormat:@"%d", (min / 10) % 10],
                [NSString stringWithFormat:@"%d", min % 10]
            ];

            CGFloat cursorX = 0.0;
            CGFloat maxH = 0.0;
            for (NSUInteger i = 0; i < 5; i++) {
                UIImageView *dv = node.digitViews[i];
                NSString *imgName = [self resolveSpriteFileWithBase:src suffix:suffixes[i]];
                UIImage *dImg = [self cachedImageNamed:imgName];
                if (!dImg && i == 2) {
                    dImg = [self cachedImageNamed:[self resolveSpriteFileWithBase:src suffix:@"colon"]];
                }
                dv.image = dImg;
                CGSize pxSz = [self pixelSizeOfImage:dImg];
                CGFloat dw = (pxSz.width > 0 ? pxSz.width : 24.0) * scale;
                CGFloat dh = (pxSz.height > 0 ? pxSz.height : 48.0) * scale;
                dv.frame = CGRectMake(cursorX, 0, dw, dh);
                cursorX += dw + (i < 4 ? space : 0.0);
                if (dh > maxH) maxH = dh;
            }

            v.frame = [self alignedFrameAtX:x y:y width:cursorX height:maxH align:align alignV:alignV];
            continue;
        }

        if ([v isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)v;
            CGFloat fontSize = (CGFloat)[self evalNumber:node.attrs[@"size"] defaultValue:36.0] * scale;
            BOOL isBold = [node.attrs[@"bold"] isEqualToString:@"true"];
            if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
                lbl.font = isBold ? [UIFont systemFontOfSize:MAX(fontSize, 8.0) weight:UIFontWeightBold]
                                  : [UIFont systemFontOfSize:MAX(fontSize, 8.0) weight:UIFontWeightLight];
            } else {
                lbl.font = isBold ? [UIFont boldSystemFontOfSize:MAX(fontSize, 8.0)]
                                  : [UIFont systemFontOfSize:MAX(fontSize, 8.0)];
            }
            lbl.textColor = [self colorFromMAMLHex:node.attrs[@"color"] alphaOverride:1.0];

            NSString *display = @"";
            if ([tag isEqualToString:@"Time"]) {
                NSString *fmt = node.attrs[@"format"] ?: @"HH:mm";
                display = [self formattedDateString:fmt];
            } else if ([tag isEqualToString:@"DateTime"]) {
                NSString *fmt = node.attrs[@"format"] ?: @"EEEE, dd/MM";
                display = [self formattedDateString:fmt];
            } else {
                display = node.attrs[@"text"] ?: @"";
                if (display.length == 0 && node.attrs[@"format"]) {
                    display = [self formatMAMLString:node.attrs[@"format"] paras:node.attrs[@"paras"]];
                } else if (display.length == 0 && node.attrs[@"textExp"]) {
                    NSString *exp = [node.attrs[@"textExp"] stringByReplacingOccurrencesOfString:@"'" withString:@""];
                    for (NSString *sk in self.strVars) {
                        NSString *tok = [@"@" stringByAppendingString:sk];
                        exp = [exp stringByReplacingOccurrencesOfString:tok withString:self.strVars[sk]];
                    }
                    display = exp;
                }
            }

            lbl.text = display;
            if (node.attrs[@"w"].length > 0) {
                CGFloat maxW = (CGFloat)[self evalNumber:node.attrs[@"w"] defaultValue:self.designWidth] * scale;
                CGSize fit = [lbl sizeThatFits:CGSizeMake(maxW, CGFLOAT_MAX)];
                lbl.frame = [self alignedFrameAtX:x y:y width:MIN(fit.width, maxW) height:fit.height align:align alignV:alignV];
            } else {
                [lbl sizeToFit];
                CGSize sz = lbl.bounds.size;
                lbl.frame = [self alignedFrameAtX:x y:y width:sz.width height:sz.height align:align alignV:alignV];
            }
        }
    }
}

@end
