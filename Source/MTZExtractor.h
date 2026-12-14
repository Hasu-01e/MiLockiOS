#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MTZThemeMetadata : NSObject
@property (nonatomic, copy) NSString *themeId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *extractedPath;
@property (nonatomic, copy, nullable) NSString *manifestPath;
@property (nonatomic, copy, nullable) NSString *wallpaperPath;
@end

@interface MTZExtractor : NSObject

/// Giải nén một file .mtz (hoặc .zip) Xiaomi vào thư mục đích, tự động bung gói `lockscreen` lồng bên trong.
+ (nullable MTZThemeMetadata *)importMTZAtPath:(NSString *)mtzPath
                                         error:(NSError * _Nullable * _Nullable)error;

/// Quét thư mục MTZ drop folder để tự động giải nén các file .mtz mới được chép vào (qua Filza/SSH).
+ (void)syncDroppedMTZFiles;

/// Trả về danh sách tất cả các theme Xiaomi đã sẵn sàng sử dụng.
+ (NSArray<MTZThemeMetadata *> *)installedThemes;

/// Lấy thông tin một theme theo themeId (tên thư mục đã giải nén).
+ (nullable MTZThemeMetadata *)themeWithId:(NSString *)themeId;

/// Xóa hoàn toàn một theme đã giải nén (và file .mtz tương ứng nếu có).
+ (BOOL)deleteThemeWithId:(NSString *)themeId;

/// Tạo mã định danh an toàn cho tên file (hỗ trợ tên file tiếng Việt / tiếng Trung).
+ (NSString *)safeThemeIdForFileName:(NSString *)fileName;

@end

NS_ASSUME_NONNULL_END
