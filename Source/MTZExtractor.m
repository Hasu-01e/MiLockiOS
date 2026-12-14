#import "MTZExtractor.h"
#import "roothide_compat.h"
#include <zlib.h>
#include <stdint.h>
#include <string.h>

@implementation MTZThemeMetadata
@end

#pragma mark - Helper đọc Little-Endian an toàn

static inline uint16_t ReadLE16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static inline uint32_t ReadLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static inline uint32_t FNV1a32(const char *str) {
    uint32_t hash = 2166136261u;
    if (!str) return hash;
    while (*str) {
        hash ^= (uint8_t)(*str++);
        hash *= 16777619u;
    }
    return hash;
}

#pragma mark - Parser đọc description.xml của Xiaomi MTZ

@interface MTZDescriptionParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, strong) NSMutableString *currentText;
@end

@implementation MTZDescriptionParser

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
    attributes:(NSDictionary<NSString *,NSString *> *)attributeDict {
    self.currentText = [NSMutableString string];
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    if (string) [self.currentText appendString:string];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    NSString *trimmed = [self.currentText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > 0) {
        NSString *lower = elementName.lowercaseString;
        if ([lower isEqualToString:@"title"] && self.title.length == 0) {
            self.title = trimmed;
        } else if (([lower isEqualToString:@"author"] || [lower isEqualToString:@"designer"]) && self.author.length == 0) {
            self.author = trimmed;
        }
    }
    self.currentText = nil;
}

@end

#pragma mark - MTZExtractor Implementation

@implementation MTZExtractor

+ (NSString *)safeThemeIdForFileName:(NSString *)fileName {
    NSString *baseName = [[fileName lastPathComponent] stringByDeletingPathExtension] ?: @"";
    // Chỉ giữ ký tự ASCII an toàn để tên thư mục không lỗi trên mọi hệ thống tệp
    NSMutableString *ascii = [NSMutableString string];
    for (NSUInteger i = 0; i < baseName.length; i++) {
        unichar c = [baseName characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_') {
            [ascii appendFormat:@"%C", c];
        } else if (c == ' ') {
            [ascii appendString:@"_"];
        }
    }

    NSString *trimmed = [ascii stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"_-"]];
    if (trimmed.length < 2) {
        // Hỗ trợ tên file thuần tiếng Trung / tiếng Việt bằng mã băm ổn định
        uint32_t h = FNV1a32(baseName.UTF8String);
        return [NSString stringWithFormat:@"XiaomiTheme_%08X", h];
    }
    return trimmed;
}

/// Giải nén buffer ZIP bằng Central Directory (hỗ trợ đầy đủ Android ZipOutputStream Data Descriptor và file rỗng)
+ (BOOL)unzipData:(NSData *)zipData toDirectory:(NSString *)destDir error:(NSError **)error {
    const uint8_t *bytes = (const uint8_t *)zipData.bytes;
    NSUInteger length = zipData.length;

    if (length < 22) {
        if (error) *error = [NSError errorWithDomain:@"MiLockiOS" code:100 userInfo:@{NSLocalizedDescriptionKey: @"File .mtz không hợp lệ hoặc quá nhỏ."}];
        return NO;
    }

    // 1. Tìm End of Central Directory (EOCD - 0x06054b50) từ cuối file ngược lên
    NSInteger maxCommentSearch = MIN((NSInteger)length - 22, 65557);
    NSInteger eocdOffset = -1;
    for (NSInteger offset = (NSInteger)length - 22; offset >= (NSInteger)length - 22 - maxCommentSearch && offset >= 0; offset--) {
        if (ReadLE32(bytes + offset) == 0x06054b50) {
            // Xác thực sơ bộ cdOffset + cdSize <= offset để tránh trùng byte ngẫu nhiên trong comment
            uint32_t testCdSize   = ReadLE32(bytes + offset + 12);
            uint32_t testCdOffset = ReadLE32(bytes + offset + 16);
            if ((uint64_t)testCdOffset + (uint64_t)testCdSize <= (uint64_t)offset) {
                eocdOffset = offset;
                break;
            }
        }
    }

    if (eocdOffset < 0) {
        if (error) *error = [NSError errorWithDomain:@"MiLockiOS" code:101 userInfo:@{NSLocalizedDescriptionKey: @"Không tìm thấy cấu trúc ZIP/MTZ hợp lệ (EOCD)."}];
        return NO;
    }

    uint16_t totalEntries = ReadLE16(bytes + eocdOffset + 10);
    uint32_t cdSize       = ReadLE32(bytes + eocdOffset + 12);
    uint32_t cdOffset     = ReadLE32(bytes + eocdOffset + 16);

    if ((uint64_t)cdOffset + (uint64_t)cdSize > length) {
        if (error) *error = [NSError errorWithDomain:@"MiLockiOS" code:102 userInfo:@{NSLocalizedDescriptionKey: @"Central Directory bị hỏng trong file .mtz."}];
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:destDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *standardizedDest = [destDir stringByStandardizingPath];
    NSString *destPrefix = [standardizedDest hasSuffix:@"/"] ? standardizedDest : [standardizedDest stringByAppendingString:@"/"];

    NSUInteger pos = cdOffset;
    NSUInteger cdEnd = (NSUInteger)cdOffset + (NSUInteger)cdSize;
    NSUInteger extractedCount = 0;

    // Duyệt theo cdEnd thay vì chỉ totalEntries để hỗ trợ cả archive > 65535 entry nếu không có ZIP64
    while (pos + 46 <= cdEnd && pos + 46 <= length) {
        if (ReadLE32(bytes + pos) != 0x02014b50) break;

        uint16_t method           = ReadLE16(bytes + pos + 10);
        uint32_t compressedSize   = ReadLE32(bytes + pos + 20);
        uint32_t uncompressedSize = ReadLE32(bytes + pos + 24);
        uint16_t nameLen          = ReadLE16(bytes + pos + 28);
        uint16_t extraLen         = ReadLE16(bytes + pos + 30);
        uint16_t commentLen       = ReadLE16(bytes + pos + 32);
        uint32_t localHdrOffset   = ReadLE32(bytes + pos + 42);

        if (pos + 46 + nameLen > length) break;

        NSString *entryName = [[NSString alloc] initWithBytes:(bytes + pos + 46)
                                                       length:nameLen
                                                     encoding:NSUTF8StringEncoding];
        if (!entryName) {
            entryName = [[NSString alloc] initWithBytes:(bytes + pos + 46)
                                                 length:nameLen
                                               encoding:NSISOLatin1StringEncoding];
        }

        pos += 46 + nameLen + extraLen + commentLen;
        if (!entryName || entryName.length == 0) continue;

        // Bỏ qua rác __MACOSX nếu nén trên macOS
        if ([entryName hasPrefix:@"__MACOSX/"]) continue;

        // Chống Zip-Slip (path traversal)
        NSString *cleanRel = [entryName stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
        while ([cleanRel hasPrefix:@"/"]) cleanRel = [cleanRel substringFromIndex:1];
        if (cleanRel.length == 0 || [cleanRel containsString:@".."]) continue;

        NSString *outPath = [[destDir stringByAppendingPathComponent:cleanRel] stringByStandardizingPath];
        if (![outPath hasPrefix:destPrefix] && ![outPath isEqualToString:standardizedDest]) continue;

        if ([cleanRel hasSuffix:@"/"]) {
            [fm createDirectoryAtPath:outPath withIntermediateDirectories:YES attributes:nil error:nil];
            continue;
        }

        // Kiểm tra Local File Header (0x04034b50)
        if ((uint64_t)localHdrOffset + 30 > length) continue;
        if (ReadLE32(bytes + localHdrOffset) != 0x04034b50) continue;

        uint16_t localNameLen  = ReadLE16(bytes + localHdrOffset + 26);
        uint16_t localExtraLen = ReadLE16(bytes + localHdrOffset + 28);
        uint64_t dataOffset    = (uint64_t)localHdrOffset + 30 + localNameLen + localExtraLen;
        if (dataOffset + compressedSize > length) continue;

        NSData *outData = nil;
        if (method == 0) {
            outData = [NSData dataWithBytes:(bytes + dataOffset) length:compressedSize];
        } else if (method == 8) {
            if (uncompressedSize == 0) {
                outData = [NSData data];
            } else {
                // Giới hạn an toàn chống zip-bomb (tối đa 128MB/file)
                if (uncompressedSize > 128u * 1024u * 1024u) continue;

                NSMutableData *inflated = [NSMutableData dataWithLength:MAX(uncompressedSize, 1u)];
                z_stream strm;
                memset(&strm, 0, sizeof(strm));
                strm.next_in = (Bytef *)(bytes + dataOffset);
                strm.avail_in = compressedSize;

                if (inflateInit2(&strm, -MAX_WBITS) == Z_OK) {
                    int ret = Z_OK;
                    NSUInteger totalOut = 0;
                    while (ret == Z_OK) {
                        if (totalOut >= inflated.length) {
                            if (inflated.length > 128u * 1024u * 1024u) break;
                            [inflated increaseLengthBy:MAX(uncompressedSize / 2, 16384u)];
                        }
                        strm.next_out = (Bytef *)inflated.mutableBytes + totalOut;
                        strm.avail_out = (uInt)(inflated.length - totalOut);
                        ret = inflate(&strm, Z_SYNC_FLUSH);
                        totalOut = strm.total_out;
                    }
                    inflateEnd(&strm);
                    if (ret == Z_STREAM_END || totalOut == uncompressedSize) {
                        [inflated setLength:totalOut];
                        outData = inflated;
                    }
                }
            }
        }

        if (outData) {
            NSString *parentDir = [outPath stringByDeletingLastPathComponent];
            [fm createDirectoryAtPath:parentDir withIntermediateDirectories:YES attributes:nil error:nil];
            if ([outData writeToFile:outPath atomically:YES]) {
                extractedCount++;
            }
        }

        (void)totalEntries;
    }

    if (extractedCount == 0) {
        if (error) *error = [NSError errorWithDomain:@"MiLockiOS" code:103 userInfo:@{NSLocalizedDescriptionKey: @"File .mtz không chứa dữ liệu giải nén được."}];
        return NO;
    }

    return YES;
}

+ (void)unpackNestedLockscreenArchivesInDir:(NSString *)rootDir {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *enumerator = [fm enumeratorAtPath:rootDir];
    NSMutableArray<NSString *> *foundArchives = [NSMutableArray array];

    NSString *relPath = nil;
    while ((relPath = [enumerator nextObject])) {
        NSString *name = relPath.lastPathComponent.lowercaseString;
        if ([name isEqualToString:@"lockscreen"] || [name isEqualToString:@"lockscreen.zip"]) {
            NSString *full = [rootDir stringByAppendingPathComponent:relPath];
            BOOL isDir = NO;
            if ([fm fileExistsAtPath:full isDirectory:&isDir] && !isDir) {
                [foundArchives addObject:full];
            }
        }
    }

    for (NSString *nestedPath in foundArchives) {
        NSData *nestedZip = [NSData dataWithContentsOfFile:nestedPath options:NSDataReadingMappedIfSafe error:nil];
        if (nestedZip.length > 22) {
            const uint8_t *hdr = (const uint8_t *)nestedZip.bytes;
            if (hdr[0] == 'P' && hdr[1] == 'K') {
                NSString *parentDir = [nestedPath stringByDeletingLastPathComponent];
                NSString *lockOutDir = [parentDir stringByAppendingPathComponent:@"lockscreen_unpacked"];
                [self unzipData:nestedZip toDirectory:lockOutDir error:nil];
            }
        }
    }
}

+ (nullable MTZThemeMetadata *)importMTZAtPath:(NSString *)mtzPath error:(NSError **)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:mtzPath]) {
        if (error) *error = [NSError errorWithDomain:@"MiLockiOS" code:404 userInfo:@{NSLocalizedDescriptionKey: @"Không tìm thấy file .mtz."}];
        return nil;
    }

    NSData *mtzData = [NSData dataWithContentsOfFile:mtzPath options:NSDataReadingMappedIfSafe error:error];
    if (!mtzData) return nil;

    NSString *safeId = [self safeThemeIdForFileName:mtzPath];
    [self ensureDirectories];

    NSString *targetDir = [MiLockExtractedThemesDir() stringByAppendingPathComponent:safeId];
    [fm removeItemAtPath:targetDir error:nil];

    if (![self unzipData:mtzData toDirectory:targetDir error:error]) {
        [fm removeItemAtPath:targetDir error:nil];
        return nil;
    }

    // Tự động tìm & bung gói ZIP lồng `lockscreen` / `lockscreen.zip` dù nằm ở thư mục gốc hay thư mục con
    [self unpackNestedLockscreenArchivesInDir:targetDir];

    MTZThemeMetadata *meta = [self themeWithId:safeId];
    if (!meta || (!meta.manifestPath && !meta.wallpaperPath)) {
        [fm removeItemAtPath:targetDir error:nil];
        if (error) {
            *error = [NSError errorWithDomain:@"MiLockiOS"
                                         code:104
                                     userInfo:@{NSLocalizedDescriptionKey: @"File .mtz này không chứa lockscreen (manifest.xml) hoặc hình nền khóa."}];
        }
        return nil;
    }
    return meta;
}

+ (void)ensureDirectories {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:MiLockMTZDropDir() withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:MiLockExtractedThemesDir() withIntermediateDirectories:YES attributes:nil error:nil];
}

+ (void)syncDroppedMTZFiles {
    [self ensureDirectories];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:MiLockMTZDropDir() error:nil];

    for (NSString *file in files) {
        NSString *lower = [file lowercaseString];
        if ([lower hasSuffix:@".mtz"] || [lower hasSuffix:@".zip"]) {
            NSString *safeId = [self safeThemeIdForFileName:file];
            NSString *extracted = [MiLockExtractedThemesDir() stringByAppendingPathComponent:safeId];

            if (![fm fileExistsAtPath:extracted]) {
                NSString *fullMtz = [MiLockMTZDropDir() stringByAppendingPathComponent:file];
                [self importMTZAtPath:fullMtz error:nil];
            }
        }
    }
}

+ (nullable NSString *)findFirstExistingPath:(NSArray<NSString *> *)candidates inDir:(NSString *)dir {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *rel in candidates) {
        NSString *p = [dir stringByAppendingPathComponent:rel];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:p isDirectory:&isDir] && !isDir) {
            return p;
        }
    }
    return nil;
}

+ (nullable NSString *)findFileRecursivelyNamed:(NSString *)targetLowerName inDir:(NSString *)dir preferredParentContains:(nullable NSString *)hint {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:dir];
    NSString *fallback = nil;
    NSString *rel = nil;

    while ((rel = [en nextObject])) {
        if ([rel.lastPathComponent.lowercaseString isEqualToString:targetLowerName]) {
            NSString *full = [dir stringByAppendingPathComponent:rel];
            BOOL isDir = NO;
            if ([fm fileExistsAtPath:full isDirectory:&isDir] && !isDir) {
                if (hint.length > 0 && [rel.lowercaseString containsString:hint]) {
                    return full;
                }
                if (!fallback) fallback = full;
            }
        }
    }
    return fallback;
}

+ (nullable MTZThemeMetadata *)themeWithId:(NSString *)themeId {
    if (themeId.length == 0) return nil;
    NSString *dir = [MiLockExtractedThemesDir() stringByAppendingPathComponent:themeId];
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) return nil;

    MTZThemeMetadata *meta = [[MTZThemeMetadata alloc] init];
    meta.themeId = themeId;
    meta.extractedPath = dir;
    meta.title = themeId;
    meta.author = @"Xiaomi Theme";

    // 1. Đọc description.xml (kể cả khi nằm trong thư mục con)
    NSString *descPath = [self findFirstExistingPath:@[@"description.xml"] inDir:dir];
    if (!descPath) {
        descPath = [self findFileRecursivelyNamed:@"description.xml" inDir:dir preferredParentContains:nil];
    }
    if (descPath) {
        NSData *xmlData = [NSData dataWithContentsOfFile:descPath];
        if (xmlData) {
            MTZDescriptionParser *parserDelegate = [[MTZDescriptionParser alloc] init];
            NSXMLParser *xml = [[NSXMLParser alloc] initWithData:xmlData];
            xml.delegate = parserDelegate;
            [xml parse];
            if (parserDelegate.title.length > 0) meta.title = parserDelegate.title;
            if (parserDelegate.author.length > 0) meta.author = parserDelegate.author;
        }
    }

    // 2. Tìm manifest.xml của MAML Lockscreen (ưu tiên bản 1080p/advance, có fallback tìm đệ quy)
    meta.manifestPath = [self findFirstExistingPath:@[
        @"lockscreen_unpacked/advance/manifest.xml",
        @"lockscreen_unpacked/advance_1080p/manifest.xml",
        @"lockscreen/advance/manifest.xml",
        @"lockscreen/advance_1080p/manifest.xml",
        @"advance/manifest.xml",
        @"advance_1080p/manifest.xml",
        @"manifest.xml"
    ] inDir:dir];
    if (!meta.manifestPath) {
        meta.manifestPath = [self findFileRecursivelyNamed:@"manifest.xml" inDir:dir preferredParentContains:@"advance"];
    }

    // 3. Tìm hình nền khóa (hỗ trợ .jpg, .jpeg, .png, .webp)
    meta.wallpaperPath = [self findFirstExistingPath:@[
        @"wallpaper/default_lock_wallpaper.jpg",
        @"wallpaper/default_lock_wallpaper.png",
        @"wallpaper/default_lock_wallpaper.webp",
        @"wallpaper/default_wallpaper.jpg",
        @"wallpaper/default_wallpaper.png",
        @"wallpaper/default_wallpaper.webp",
        @"lockscreen_unpacked/advance/default_lock_wallpaper.jpg",
        @"lockscreen_unpacked/advance/default_lock_wallpaper.png",
        @"lockscreen_unpacked/advance/lock_bg.jpg",
        @"lockscreen_unpacked/advance/bg.jpg",
        @"lockscreen_unpacked/advance/bg.png"
    ] inDir:dir];

    if (!meta.wallpaperPath) {
        NSString *wpDir = [dir stringByAppendingPathComponent:@"wallpaper"];
        NSArray<NSString *> *wpFiles = [fm contentsOfDirectoryAtPath:wpDir error:nil];
        for (NSString *f in [wpFiles sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
            NSString *low = f.lowercaseString;
            if ([low hasSuffix:@".jpg"] || [low hasSuffix:@".jpeg"] || [low hasSuffix:@".png"] || [low hasSuffix:@".webp"]) {
                meta.wallpaperPath = [wpDir stringByAppendingPathComponent:f];
                break;
            }
        }
    }

    return meta;
}

+ (NSArray<MTZThemeMetadata *> *)installedThemes {
    [self syncDroppedMTZFiles];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:MiLockExtractedThemesDir() error:nil];
    NSMutableArray<MTZThemeMetadata *> *result = [NSMutableArray array];

    for (NSString *d in [dirs sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        if ([d hasPrefix:@"."]) continue;
        MTZThemeMetadata *meta = [self themeWithId:d];
        if (meta && (meta.manifestPath || meta.wallpaperPath)) {
            [result addObject:meta];
        }
    }
    return result;
}

+ (BOOL)deleteThemeWithId:(NSString *)themeId {
    if (themeId.length == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];

    NSString *extractedDir = [MiLockExtractedThemesDir() stringByAppendingPathComponent:themeId];
    BOOL removedExtracted = [fm removeItemAtPath:extractedDir error:nil];

    // Xóa luôn file .mtz gốc trong thư mục drop để không tự giải nén lại khi sync
    NSArray<NSString *> *dropFiles = [fm contentsOfDirectoryAtPath:MiLockMTZDropDir() error:nil];
    for (NSString *f in dropFiles) {
        if ([[self safeThemeIdForFileName:f] isEqualToString:themeId]) {
            [fm removeItemAtPath:[MiLockMTZDropDir() stringByAppendingPathComponent:f] error:nil];
        }
    }

    return removedExtracted;
}

@end
