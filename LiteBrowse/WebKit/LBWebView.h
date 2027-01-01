#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * Ultra-lightweight tvOS wrapper around WebKit's WKWebView loaded dynamically
 * at runtime via dlopen/NSClassFromString. Zero compile-time link to WebKit.
 */
@interface LBWebView : UIView

@property (nonatomic, readonly) BOOL isAvailable;
@property (nonatomic, readonly, nullable) UIScrollView *webScrollView;
@property (nonatomic, readonly, nullable) NSURL *currentURL;
@property (nonatomic, readonly, nullable) NSString *pageTitle;
@property (nonatomic, readonly) double estimatedProgress;
@property (nonatomic, readonly) BOOL isLoading;
@property (nonatomic, readonly) BOOL canGoBack;
@property (nonatomic, readonly) BOOL canGoForward;

@property (nonatomic, copy, nullable) NSString *customUserAgent;
@property (nonatomic) CGFloat pageZoom;

@property (nonatomic, copy, nullable) void (^onStateChange)(void);
@property (nonatomic, copy, nullable) void (^onLoadError)(NSString *message);
@property (nonatomic, copy, nullable) void (^onOpenNewWindow)(NSURL *url);
@property (nonatomic, copy, nullable) void (^onProcessTerminated)(void);

- (void)loadURL:(NSURL *)url;
- (void)reload;
- (void)stopLoading;
- (void)goBack;
- (void)goForward;
- (void)evaluateJavaScript:(NSString *)script
                completion:(void (^ _Nullable)(NSString * _Nullable result, NSError * _Nullable error))completion;
- (void)scrollByX:(CGFloat)dx y:(CGFloat)dy;
- (void)clearWebsiteData:(void (^ _Nullable)(void))completion;
- (void)teardown;

@end

NS_ASSUME_NONNULL_END
