#import <UIKit/UIKit.h>
#import "MTZExtractor.h"

NS_ASSUME_NONNULL_BEGIN

@interface MAMLLockscreenView : UIView

@property (nonatomic, strong, readonly, nullable) MTZThemeMetadata *currentTheme;

/// Bật/tắt hiển thị hình nền nằm trong gói .mtz (nếu tắt sẽ giữ hình nền gốc của iPhone phía dưới)
@property (nonatomic, assign) BOOL useThemeWallpaper;

/// Nạp và dựng giao diện từ một theme Xiaomi đã giải nén
- (void)loadTheme:(nullable MTZThemeMetadata *)theme;

/// Bật/tắt bộ đếm thời gian cập nhật đồng hồ & biến động (tiết kiệm pin khi tắt màn hình)
- (void)setRenderingActive:(BOOL)active;

/// Buộc cập nhật lại bố cục và biến thời gian ngay lập tức
- (void)refreshNow;

@end

NS_ASSUME_NONNULL_END
