#import "LBWebView.h"

#import <dlfcn.h>
#import <math.h>
#import <objc/runtime.h>

static void *kLBWebViewKVOContext = &kLBWebViewKVOContext;

static NSArray<NSString *> *LBObservedKeyPaths(void) {
    static NSArray<NSString *> *paths;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        paths = @[@"title", @"URL", @"estimatedProgress", @"loading", @"canGoBack", @"canGoForward"];
    });
    return paths;
}

static void LBLoadWebKit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (NSClassFromString(@"WKWebView") != Nil) return;
        NSArray<NSString *> *paths = @[
            @"/System/Library/Frameworks/WebKit.framework/WebKit",
            @"/System/Library/PrivateFrameworks/WebKit.framework/WebKit",
            @"/System/Library/StagedFrameworks/Safari/WebKit.framework/WebKit",
        ];
        for (NSString *path in paths) {
            if (dlopen(path.UTF8String, RTLD_NOW | RTLD_GLOBAL) != NULL &&
                NSClassFromString(@"WKWebView") != Nil) {
                break;
            }
        }
    });
}

#pragma mark - Runtime-Only Protocols (Zero Link-Time WebKit Dependency)

@protocol LBWKNavigationActionProtocol <NSObject>
@property (nonatomic, readonly, copy) NSURLRequest *request;
@end

@protocol LBWKWebViewConfigurationProtocol <NSObject>
@property (nonatomic, assign) BOOL allowsInlineMediaPlayback;
@property (nonatomic, assign) BOOL mediaPlaybackRequiresUserAction;
@property (nonatomic, assign) NSUInteger mediaTypesRequiringUserActionForPlayback;
@end

@protocol LBWKWebViewProtocol <NSObject>
- (instancetype)initWithFrame:(CGRect)frame configuration:(id)configuration;
@property (nonatomic, readonly, strong) UIScrollView *scrollView;
@property (nonatomic, readonly, copy, nullable) NSURL *URL;
@property (nonatomic, readonly, copy, nullable) NSString *title;
@property (nonatomic, readonly, assign) double estimatedProgress;
@property (nonatomic, readonly, assign, getter=isLoading) BOOL loading;
@property (nonatomic, readonly, assign) BOOL canGoBack;
@property (nonatomic, readonly, assign) BOOL canGoForward;
@property (nonatomic, copy, nullable) NSString *customUserAgent;
@property (nonatomic, assign) CGFloat pageZoom;
@property (nonatomic, weak, nullable) id navigationDelegate;
@property (nonatomic, weak, nullable) id UIDelegate;
@property (nonatomic, assign, getter=isInspectable) BOOL inspectable;
@property (nonatomic, strong, nullable) UIColor *underPageBackgroundColor;
- (nullable id)loadRequest:(NSURLRequest *)request;
- (nullable id)reload;
- (void)stopLoading;
- (nullable id)goBack;
- (nullable id)goForward;
- (void)evaluateJavaScript:(NSString *)javaScriptString
         completionHandler:(void (^ _Nullable)(id _Nullable result, NSError * _Nullable error))completionHandler;
- (void)_setUnobscuredSafeAreaInsets:(UIEdgeInsets)insets;
- (void)_setObscuredInsets:(UIEdgeInsets)insets;
- (void)_overrideLayoutParametersWithMinimumLayoutSize:(CGSize)minimumLayoutSize
                        maximumUnobscuredSizeOverride:(CGSize)maximumUnobscuredSizeOverride;
@end

@protocol LBWKWebsiteDataStoreProtocol <NSObject>
+ (id)defaultDataStore;
+ (NSSet<NSString *> *)allWebsiteDataTypes;
- (void)removeDataOfTypes:(NSSet<NSString *> *)dataTypes
            modifiedSince:(NSDate *)date
        completionHandler:(void (^)(void))completionHandler;
@end

#pragma mark - Delegate

@interface LBWebView ()
@property (nonatomic, strong, nullable) UIView<LBWKWebViewProtocol> *wkView;
@property (nonatomic, strong, nullable) id delegateProxy;
@property (nonatomic, assign) BOOL observingKVO;
@property (nonatomic, assign) BOOL tornDown;
@property (nonatomic, assign) BOOL supportsNativePageZoom;
- (void)notifyStateChange;
- (void)notifyLoadError:(NSError *)error;
- (void)notifyOpenNewWindow:(NSURL *)url;
- (void)notifyProcessTerminated;
- (void)applyZoomFallbackIfNeeded;
@end

@interface LBWebKitDelegate : NSObject
@property (nonatomic, weak, nullable) LBWebView *owner;
@end

@implementation LBWebKitDelegate

+ (void)initialize {
    if (self != [LBWebKitDelegate class]) return;
    LBLoadWebKit();
    for (NSString *name in @[@"WKNavigationDelegate", @"WKUIDelegate"]) {
        Protocol *proto = objc_getProtocol(name.UTF8String);
        if (proto != NULL) {
            class_addProtocol(self, proto);
        }
    }
}

- (void)webView:(id)webView
    decidePolicyForNavigationAction:(id<LBWKNavigationActionProtocol>)navigationAction
                    decisionHandler:(void (^)(NSInteger))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    NSString *scheme = url.scheme.lowercaseString;
    if (scheme.length == 0 ||
        [scheme isEqualToString:@"http"] ||
        [scheme isEqualToString:@"https"] ||
        [scheme isEqualToString:@"about"] ||
        [scheme isEqualToString:@"data"] ||
        [scheme isEqualToString:@"blob"] ||
        [scheme isEqualToString:@"javascript"]) {
        decisionHandler(1); // WKNavigationActionPolicyAllow
    } else {
        decisionHandler(0); // WKNavigationActionPolicyCancel
    }
}

- (nullable id)webView:(id)webView
    createWebViewWithConfiguration:(id)configuration
               forNavigationAction:(id<LBWKNavigationActionProtocol>)navigationAction
                    windowFeatures:(id)windowFeatures {
    NSURL *url = navigationAction.request.URL;
    if (url != nil) {
        [self.owner notifyOpenNewWindow:url];
    }
    return nil;
}

- (void)webView:(id)webView didCommitNavigation:(id)navigation {
    [self.owner notifyStateChange];
}

- (void)webView:(id)webView didFinishNavigation:(id)navigation {
    [self.owner applyZoomFallbackIfNeeded];
    [self.owner notifyStateChange];
}

- (void)webView:(id)webView didFailNavigation:(id)navigation withError:(NSError *)error {
    [self.owner notifyLoadError:error];
}

- (void)webView:(id)webView didFailProvisionalNavigation:(id)navigation withError:(NSError *)error {
    [self.owner notifyLoadError:error];
}

- (void)webViewWebContentProcessDidTerminate:(id)webView {
    [self.owner notifyProcessTerminated];
}

@end

#pragma mark - LBWebView

@implementation LBWebView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) return nil;
    _pageZoom = 1.0;
    self.backgroundColor = [UIColor colorWithRed:0.03 green:0.05 blue:0.10 alpha:1.0];
    self.opaque = YES;
    [self buildWebView];
    return self;
}

- (void)dealloc {
    [self teardown];
}

- (void)buildWebView {
    LBLoadWebKit();
    Class webViewClass = NSClassFromString(@"WKWebView");
    Class configClass = NSClassFromString(@"WKWebViewConfiguration");
    if (webViewClass == Nil || configClass == Nil) return;

    id<LBWKWebViewConfigurationProtocol> config = [[configClass alloc] init];
    if ([config respondsToSelector:@selector(setAllowsInlineMediaPlayback:)]) {
        config.allowsInlineMediaPlayback = YES;
    }
    if ([config respondsToSelector:@selector(setMediaPlaybackRequiresUserAction:)]) {
        config.mediaPlaybackRequiresUserAction = NO;
    }
    if ([config respondsToSelector:@selector(setMediaTypesRequiringUserActionForPlayback:)]) {
        config.mediaTypesRequiringUserActionForPlayback = 0;
    }

    UIView<LBWKWebViewProtocol> *webView = [(id<LBWKWebViewProtocol>)[webViewClass alloc]
                                            initWithFrame:self.bounds
                                            configuration:config];
    if (webView == nil) return;

    webView.frame = self.bounds;
    webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    webView.backgroundColor = self.backgroundColor;

    if ([webView respondsToSelector:@selector(setUnderPageBackgroundColor:)]) {
        webView.underPageBackgroundColor = self.backgroundColor;
    }
    if ([webView respondsToSelector:@selector(setInspectable:)]) {
        webView.inspectable = NO;
    }

    UIScrollView *sv = [webView respondsToSelector:@selector(scrollView)] ? webView.scrollView : nil;
    if (sv != nil) {
        sv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        sv.contentInset = UIEdgeInsetsZero;
        sv.scrollIndicatorInsets = UIEdgeInsetsZero;
        sv.bounces = YES;
        sv.showsVerticalScrollIndicator = YES;
        sv.showsHorizontalScrollIndicator = NO;
        sv.backgroundColor = self.backgroundColor;
    }

    LBWebKitDelegate *proxy = [LBWebKitDelegate new];
    proxy.owner = self;
    self.delegateProxy = proxy;

    if ([webView respondsToSelector:@selector(setNavigationDelegate:)]) {
        webView.navigationDelegate = proxy;
    }
    if ([webView respondsToSelector:@selector(setUIDelegate:)]) {
        webView.UIDelegate = proxy;
    }

    self.supportsNativePageZoom = ([webView respondsToSelector:@selector(setPageZoom:)] &&
                                   [webView respondsToSelector:@selector(pageZoom)]);

    for (NSString *keyPath in LBObservedKeyPaths()) {
        [(NSObject *)webView addObserver:self
                              forKeyPath:keyPath
                                 options:NSKeyValueObservingOptionNew
                                 context:kLBWebViewKVOContext];
    }
    self.observingKVO = YES;

    [self addSubview:webView];
    self.wkView = webView;
    [self fillScreen];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.wkView == nil) return;
    self.wkView.frame = self.bounds;
    [self fillScreen];
}

- (void)fillScreen {
    UIView<LBWKWebViewProtocol> *webView = self.wkView;
    if (webView == nil) return;
    CGSize size = self.bounds.size;
    if (size.width <= 0 || size.height <= 0) return;

    if ([webView respondsToSelector:@selector(_setUnobscuredSafeAreaInsets:)]) {
        [webView _setUnobscuredSafeAreaInsets:UIEdgeInsetsZero];
    }
    if ([webView respondsToSelector:@selector(_setObscuredInsets:)]) {
        [webView _setObscuredInsets:UIEdgeInsetsZero];
    }
    if ([webView respondsToSelector:@selector(_overrideLayoutParametersWithMinimumLayoutSize:maximumUnobscuredSizeOverride:)]) {
        [webView _overrideLayoutParametersWithMinimumLayoutSize:size
                                 maximumUnobscuredSizeOverride:size];
    }
}

#pragma mark - Properties

- (BOOL)isAvailable {
    return self.wkView != nil;
}

- (nullable UIScrollView *)webScrollView {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(scrollView)]) return nil;
    return self.wkView.scrollView;
}

- (nullable NSURL *)currentURL {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(URL)]) return nil;
    return self.wkView.URL;
}

- (nullable NSString *)pageTitle {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(title)]) return nil;
    return self.wkView.title;
}

- (double)estimatedProgress {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(estimatedProgress)]) return 0.0;
    return self.wkView.estimatedProgress;
}

- (BOOL)isLoading {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(isLoading)]) return NO;
    return self.wkView.isLoading;
}

- (BOOL)canGoBack {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(canGoBack)]) return NO;
    return self.wkView.canGoBack;
}

- (BOOL)canGoForward {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(canGoForward)]) return NO;
    return self.wkView.canGoForward;
}

- (void)setCustomUserAgent:(NSString *)customUserAgent {
    _customUserAgent = [customUserAgent copy];
    if (self.wkView != nil && [self.wkView respondsToSelector:@selector(setCustomUserAgent:)]) {
        self.wkView.customUserAgent = _customUserAgent;
    }
}

- (void)setPageZoom:(CGFloat)pageZoom {
    _pageZoom = MAX(0.5, MIN(3.0, pageZoom));
    if (self.wkView == nil) return;
    if (self.supportsNativePageZoom) {
        self.wkView.pageZoom = _pageZoom;
    } else {
        [self applyZoomFallbackIfNeeded];
    }
}

- (void)applyZoomFallbackIfNeeded {
    if (self.wkView == nil || self.supportsNativePageZoom) return;
    NSString *js = fabs(self.pageZoom - 1.0) < 0.01
        ? @"document.documentElement.style.zoom='';"
        : [NSString stringWithFormat:@"document.documentElement.style.zoom='%.2f';", (double)self.pageZoom];
    [self evaluateJavaScript:js completion:nil];
}

#pragma mark - Navigation & JS

- (void)loadURL:(NSURL *)url {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(loadRequest:)]) return;
    NSURLRequest *req = [NSURLRequest requestWithURL:url
                                         cachePolicy:NSURLRequestUseProtocolCachePolicy
                                     timeoutInterval:30.0];
    [self.wkView loadRequest:req];
}

- (void)reload {
    if (self.wkView != nil && [self.wkView respondsToSelector:@selector(reload)]) {
        [self.wkView reload];
    }
}

- (void)stopLoading {
    if (self.wkView != nil && [self.wkView respondsToSelector:@selector(stopLoading)]) {
        [self.wkView stopLoading];
    }
}

- (void)goBack {
    if (self.wkView != nil && [self.wkView respondsToSelector:@selector(goBack)]) {
        [self.wkView goBack];
    }
}

- (void)goForward {
    if (self.wkView != nil && [self.wkView respondsToSelector:@selector(goForward)]) {
        [self.wkView goForward];
    }
}

- (void)evaluateJavaScript:(NSString *)script
                completion:(void (^ _Nullable)(NSString * _Nullable result, NSError * _Nullable error))completion {
    if (self.wkView == nil || ![self.wkView respondsToSelector:@selector(evaluateJavaScript:completionHandler:)]) {
        if (completion != nil) completion(nil, nil);
        return;
    }
    [self.wkView evaluateJavaScript:script completionHandler:^(id _Nullable result, NSError * _Nullable error) {
        if (completion == nil) return;
        NSString *stringValue = nil;
        if ([result isKindOfClass:[NSString class]]) {
            stringValue = (NSString *)result;
        } else if (result != nil && result != (id)kCFNull) {
            stringValue = [result description];
        }
        completion(stringValue, error);
    }];
}

- (void)scrollByX:(CGFloat)dx y:(CGFloat)dy {
    UIScrollView *sv = self.webScrollView;
    if (sv != nil) {
        CGPoint current = sv.contentOffset;
        UIEdgeInsets inset = sv.adjustedContentInset;
        CGFloat minX = -inset.left;
        CGFloat minY = -inset.top;
        CGFloat maxX = MAX(minX, sv.contentSize.width - sv.bounds.size.width + inset.right);
        CGFloat maxY = MAX(minY, sv.contentSize.height - sv.bounds.size.height + inset.bottom);
        CGPoint target = CGPointMake(MAX(minX, MIN(maxX, current.x + dx)),
                                     MAX(minY, MIN(maxY, current.y + dy)));
        if (fabs(target.x - current.x) > 0.25 || fabs(target.y - current.y) > 0.25) {
            [sv setContentOffset:target animated:NO];
            return;
        }
    }
    // Fallback for pages that scroll inside a nested container or window.scrollBy
    NSString *js = [NSString stringWithFormat:@"window.scrollBy({left:%.1f,top:%.1f,behavior:'instant'});",
                    (double)dx, (double)dy];
    [self evaluateJavaScript:js completion:nil];
}

- (void)clearWebsiteData:(void (^ _Nullable)(void))completion {
    Class storeClass = NSClassFromString(@"WKWebsiteDataStore");
    if (storeClass == Nil || ![storeClass respondsToSelector:@selector(defaultDataStore)]) {
        if (completion != nil) completion();
        return;
    }
    id<LBWKWebsiteDataStoreProtocol> store = [(id)storeClass defaultDataStore];
    if (store == nil || ![store respondsToSelector:@selector(removeDataOfTypes:modifiedSince:completionHandler:)]) {
        if (completion != nil) completion();
        return;
    }
    NSSet<NSString *> *types = [(id)storeClass allWebsiteDataTypes];
    [store removeDataOfTypes:types modifiedSince:NSDate.distantPast completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion != nil) completion();
        });
    }];
}

#pragma mark - KVO & Cleanup

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
    if (context != kLBWebViewKVOContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    [self notifyStateChange];
}

- (void)teardown {
    if (self.tornDown) return;
    self.tornDown = YES;

    UIView<LBWKWebViewProtocol> *webView = self.wkView;
    if (webView != nil) {
        if (self.observingKVO) {
            for (NSString *keyPath in LBObservedKeyPaths()) {
                [(NSObject *)webView removeObserver:self
                                         forKeyPath:keyPath
                                            context:kLBWebViewKVOContext];
            }
            self.observingKVO = NO;
        }
        if ([webView respondsToSelector:@selector(setNavigationDelegate:)]) {
            webView.navigationDelegate = nil;
        }
        if ([webView respondsToSelector:@selector(setUIDelegate:)]) {
            webView.UIDelegate = nil;
        }
        if ([webView respondsToSelector:@selector(stopLoading)]) {
            [webView stopLoading];
        }
        [webView removeFromSuperview];
        self.wkView = nil;
    }
    if ([self.delegateProxy isKindOfClass:[LBWebKitDelegate class]]) {
        ((LBWebKitDelegate *)self.delegateProxy).owner = nil;
    }
    self.delegateProxy = nil;
}

#pragma mark - Callbacks

- (void)notifyStateChange {
    if (self.tornDown) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.tornDown && self.onStateChange != nil) {
            self.onStateChange();
        }
    });
}

- (void)notifyLoadError:(NSError *)error {
    if (self.tornDown || error == nil) return;
    if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) {
        return;
    }
    // WebKitErrorFrameLoadInterruptedByPolicyChange (102)
    if ([error.domain isEqualToString:@"WebKitErrorDomain"] && error.code == 102) {
        return;
    }
    NSString *msg = error.localizedDescription ?: @"Failed to load page.";
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.tornDown && self.onLoadError != nil) {
            self.onLoadError(msg);
        }
    });
}

- (void)notifyOpenNewWindow:(NSURL *)url {
    if (self.tornDown || url == nil) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.tornDown && self.onOpenNewWindow != nil) {
            self.onOpenNewWindow(url);
        }
    });
}

- (void)notifyProcessTerminated {
    if (self.tornDown) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.tornDown && self.onProcessTerminated != nil) {
            self.onProcessTerminated();
        }
    });
}

@end
