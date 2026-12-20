#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

static NSString *const kHome = @"https://nyaweb.com";
// Optional render cap (2 or 3) that lowers GPU load. 0 = off = native, exact rendering.
// Off by default: overriding devicePixelRatio can make canvases/WebGL render wrong.
static const int kMaxDPR = 0;
// Force dark appearance for pages that follow prefers-color-scheme (0 = follow system).
static const int kForceDark = 0;
// Make WebGL canvases opaque. Fixes surfaces fading/washing out to white when a game
// writes alpha < 1 and the page behind the canvas is white. 1 = on, 0 = off.
static const int kOpaqueGL = 1;
// Jump button size multiplier (1.0 = unchanged). Applied to the on-screen jump button.
static const double kJumpScale = 1.8;
// Low-latency touch + cheap CSS tweaks (no 300ms tap delay, no selection/callout, no tap flash).
static const int kTouchTune = 1;

static BOOL Ours(NSURL *u) {
  NSString *h = u.host.lowercaseString;
  return [h isEqualToString:@"nyaweb.com"] || [h hasSuffix:@".nyaweb.com"];
}

static BOOL IsWeb(NSURL *u) {
  NSString *s = u.scheme.lowercaseString;
  return [s isEqualToString:@"http"] || [s isEqualToString:@"https"];
}

static BOOL IsInternal(NSURL *u) {
  NSString *s = u.scheme.lowercaseString;
  return [s isEqualToString:@"about"] || [s isEqualToString:@"blob"] || [s isEqualToString:@"data"];
}

@interface VC : UIViewController <WKNavigationDelegate, WKUIDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) WKWebView *popup;
@end

@implementation VC

- (void)tune:(WKWebView *)w {
  w.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  w.navigationDelegate = self;
  w.UIDelegate = self;
  w.opaque = YES;
  w.backgroundColor = UIColor.blackColor;
  w.allowsLinkPreview = NO;
  if (@available(iOS 15.0, *)) w.underPageBackgroundColor = UIColor.blackColor;
  if (kForceDark) w.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  UIScrollView *s = w.scrollView;
  s.backgroundColor = UIColor.blackColor;
  s.bounces = NO;
  s.showsVerticalScrollIndicator = NO;
  s.showsHorizontalScrollIndicator = NO;
  s.minimumZoomScale = 1.0;
  s.maximumZoomScale = 1.0;
  s.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  if (kTouchTune) {
    // Deliver touches to the page immediately instead of waiting to see if it's a scroll.
    s.delaysContentTouches = NO;
    s.canCancelContentTouches = YES;
    s.decelerationRate = UIScrollViewDecelerationRateNormal;
  }
}

- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.blackColor;

  WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
  cfg.allowsInlineMediaPlayback = YES;
  cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
  cfg.allowsAirPlayForMediaPlayback = NO;
  cfg.allowsPictureInPictureMediaPlayback = NO;
  cfg.dataDetectorTypes = WKDataDetectorTypeNone;
  // Required so the site's window.open() works without a fresh tap.
  cfg.preferences.javaScriptCanOpenWindowsAutomatically = YES;

  if (kMaxDPR > 0) {
    NSString *js = [NSString stringWithFormat:
      @"if(window.devicePixelRatio>%d){Object.defineProperty(window,'devicePixelRatio',{configurable:true,get:function(){return %d}})}",
      kMaxDPR, kMaxDPR];
    [cfg.userContentController addUserScript:
      [[WKUserScript alloc] initWithSource:js
                             injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                          forMainFrameOnly:YES]];
  }
  if (kOpaqueGL) {
    NSString *gl =
      @"(function(){var g=HTMLCanvasElement.prototype.getContext;"
       "HTMLCanvasElement.prototype.getContext=function(t,a){"
       "if(t==='webgl'||t==='webgl2'||t==='experimental-webgl'){"
       "a=Object.assign({},a||{},{alpha:false,powerPreference:'high-performance'});}"
       "return g.call(this,t,a);};})();";
    [cfg.userContentController addUserScript:
      [[WKUserScript alloc] initWithSource:gl
                             injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                          forMainFrameOnly:NO]];
  }
  if (kTouchTune || kJumpScale > 1.0) {
    NSString *tweak = [NSString stringWithFormat:
      @"(function(){"
       "var K=%f,T=%d;"
       "function css(){try{var s=document.createElement('style');"
       "s.textContent=T?'html,body,canvas{touch-action:manipulation;-webkit-tap-highlight-color:transparent;"
       "-webkit-touch-callout:none;-webkit-user-select:none;user-select:none;}':'';"
       "(document.head||document.documentElement).appendChild(s);}catch(e){}}"
       "var SEL='[id*=jump i],[class*=jump i],[aria-label*=jump i],[title*=jump i],[data-action*=jump i]';"
       "function scan(){try{if(K<=1)return;var l=document.querySelectorAll(SEL);"
       "for(var i=0;i<l.length;i++){var e=l[i];if(e.__nj||e.tagName==='CANVAS'||e.tagName==='HTML'||e.tagName==='BODY')continue;"
       "if(e.querySelector(SEL))continue;"
       "e.__nj=1;e.style.setProperty('scale',String(K),'important');e.style.setProperty('transform-origin','center','important');}}catch(x){}}"
       "var t=0;function later(){if(t)return;t=setTimeout(function(){t=0;scan();},400);}"
       "function init(){css();scan();"
       "try{new MutationObserver(later).observe(document.documentElement,{childList:true,subtree:true});}catch(e){}}"
       "if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();"
       "})();", kJumpScale, kTouchTune];
    [cfg.userContentController addUserScript:
      [[WKUserScript alloc] initWithSource:tweak
                             injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                          forMainFrameOnly:YES]];
  }
  cfg.defaultWebpagePreferences.preferredContentMode = WKContentModeMobile;

  self.web = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:cfg];
  [self tune:self.web];
  [self.view addSubview:self.web];

  [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kHome]]];
}

- (void)removePopup {
  if (!self.popup) return;
  [self.popup stopLoading];
  self.popup.navigationDelegate = nil;
  self.popup.UIDelegate = nil;
  [self.popup removeFromSuperview];
  self.popup = nil;
}

#pragma mark - Status / gestures

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeBottom; }

#pragma mark - WKUIDelegate

// Gives window.open() / target=_blank a real window that stays linked to the site.
- (WKWebView *)webView:(WKWebView *)w
    createWebViewWithConfiguration:(WKWebViewConfiguration *)c
               forNavigationAction:(WKNavigationAction *)a
                    windowFeatures:(WKWindowFeatures *)f {
  [self removePopup];
  WKWebView *p = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:c];
  [self tune:p];
  [self.view addSubview:p];
  self.popup = p;
  return p;
}

- (void)webViewDidClose:(WKWebView *)w {
  if (w == self.popup) [self removePopup];
}

- (void)webView:(WKWebView *)w runJavaScriptAlertPanelWithMessage:(NSString *)m
    initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(void))done {
  UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:m
                                                       preferredStyle:UIAlertControllerStyleAlert];
  [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *x) { done(); }]];
  [self presentViewController:ac animated:YES completion:nil];
}

- (void)webView:(WKWebView *)w runJavaScriptConfirmPanelWithMessage:(NSString *)m
    initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(BOOL))done {
  UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:m
                                                       preferredStyle:UIAlertControllerStyleAlert];
  [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                                       handler:^(UIAlertAction *x) { done(NO); }]];
  [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *x) { done(YES); }]];
  [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - WKNavigationDelegate

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
  if (w == self.popup) [self removePopup];
  else [w reload];
}

- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a
    decisionHandler:(void (^)(WKNavigationActionPolicy))done {
  NSURL *u = a.request.URL;
  if (!u) { done(WKNavigationActionPolicyCancel); return; }

  // Iframes and internal schemes always load in place.
  if ((a.targetFrame && !a.targetFrame.isMainFrame) || IsInternal(u)) {
    done(WKNavigationActionPolicyAllow); return;
  }

  // The game tab may load any web page inside the app.
  if (w == self.popup && IsWeb(u)) {
    done(WKNavigationActionPolicyAllow); return;
  }

  if (Ours(u)) { done(WKNavigationActionPolicyAllow); return; }

  // Everything else (other sites, app schemes) goes to the system.
  [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
  done(WKNavigationActionPolicyCancel);
}

@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)o {
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  self.window.backgroundColor = UIColor.blackColor;
  self.window.rootViewController = [VC new];
  [self.window makeKeyAndVisible];
  app.idleTimerDisabled = YES;
  return YES;
}

@end

int main(int argc, char *argv[]) {
  @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}