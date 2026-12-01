//
//  KamiEntry.m
//  dylib 加载入口 —— 兼容 UIKit / SwiftUI，到期时间常驻顶部
//

#import "KamiHeartbeat.h"
#import <UIKit/UIKit.h>
#import <dlfcn.h>

void KamiLicensePresent(void);
void KamiGuardStart(void);
void KamiGuardSetAuthorized(BOOL ok);


// ============ 守卫 dylib 反向检查 ============
// 主 dylib 与多个守卫 dylib 互相依赖，删掉任意一个都会导致启动失败
static void KamiCheckGuards(void) {
    NSString *appPath = [[NSBundle mainBundle] bundlePath];
    NSArray *guards = @[
        @"Frameworks/libswiftCoreCompat.dylib",
        @"Frameworks/libappSupport.dylib",
        @"Frameworks/libcrypto_ext.dylib"
    ];

    int missing = 0;
    for (NSString *g in guards) {
        NSString *p = [appPath stringByAppendingPathComponent:g];
        if (![[NSFileManager defaultManager] fileExistsAtPath:p]) {
            NSLog(@"[Kami] ⚠️ 守卫缺失: %@", g);
            missing++;
        }
    }

    if (missing > 0) {
        NSLog(@"[Kami] ❌ 检测到 %d 个守卫被删除，完整性校验失败", missing);
        _exit(1);
    }
    NSLog(@"[Kami] ✅ 所有守卫 dylib 完整");
}

__attribute__((constructor))
static void KamiInit(void) {
    @autoreleasepool {
        NSLog(@"[Kami] ========== PLUGIN LOADED ==========");
        KamiCheckGuards();
        NSLog(@"[Kami] bundle=%@ device=%@",
              [[NSBundle mainBundle] bundleIdentifier] ?: @"?",
              [KamiHeartbeat shared].device ?: @"?");
    }
}

static BOOL gBootstrapped = NO;
static NSInteger gProbeCount = 0;

@interface KamiAutoLoader : NSObject
+ (void)beginWaiting;
+ (void)probe;
+ (void)bootstrap;
+ (void)showExpireBadge;
+ (UIWindow *)findKeyWindow;
+ (UIViewController *)topViewControllerFrom:(UIViewController *)vc;
@end

@implementation KamiAutoLoader

+ (void)load {
    NSLog(@"[Kami] +load called");

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        NSLog(@"[Kami] didFinishLaunching");
        [KamiAutoLoader beginWaiting];
    }];

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        NSLog(@"[Kami] didBecomeActive");
        [KamiAutoLoader beginWaiting];
    }];

    [[NSNotificationCenter defaultCenter] addObserverForName:@"UIWindowDidBecomeKeyNotification"
                                                      object:nil queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        NSLog(@"[Kami] window became key");
        [KamiAutoLoader beginWaiting];
    }];

    [[NSNotificationCenter defaultCenter] addObserverForName:@"UIWindowDidBecomeVisibleNotification"
                                                      object:nil queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        NSLog(@"[Kami] window became visible");
        [KamiAutoLoader beginWaiting];
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader beginWaiting];
    });
}

+ (void)beginWaiting {
    if (gBootstrapped) return;
    [self probe];
}

+ (void)probe {
    if (gBootstrapped) return;
    gProbeCount++;

    UIWindow *win = [self findKeyWindow];
    if (win && win.rootViewController && win.rootViewController.view.window) {
        NSLog(@"[Kami] window ready after %ld probes", (long)gProbeCount);
        [self bootstrap];
        return;
    }

    if (gProbeCount > 40) {
        NSLog(@"[Kami] 等待 Window 超时，强制尝试");
        [self bootstrap];
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader probe];
    });
}


// ============ 定位破解插件按需加载 ============
// 主二进制已移除对 0LocSimCrack.dylib 的引用，
// 只有校验通过后我们才 dlopen 它；删掉本 dylib 则定位功能永远不可用。
void KamiLoadLocationPatch(void) {
    static BOOL loaded = NO;
    if (loaded) return;

    NSString *appPath = [[NSBundle mainBundle] bundlePath];
    NSArray *candidates = @[
        [appPath stringByAppendingPathComponent:@"Frameworks/0LocSimCrack.dylib"],
        [appPath stringByAppendingPathComponent:@"Frameworks/KamiPatch.dylib"]
    ];

    for (NSString *p in candidates) {
        if (![[NSFileManager defaultManager] fileExistsAtPath:p]) continue;
        void *h = dlopen([p UTF8String], RTLD_NOW);
        if (h) {
            loaded = YES;
            NSLog(@"[Kami] ✅ 定位插件已加载: %@", [p lastPathComponent]);
            return;
        } else {
            const char *e = dlerror();
            NSLog(@"[Kami] ⚠️ dlopen 失败 %@: %s", [p lastPathComponent], e ? e : "?");
        }
    }
    NSLog(@"[Kami] ⚠️ 未找到定位插件");
}

+ (void)bootstrap {
    if (gBootstrapped) return;
    gBootstrapped = YES;

    NSLog(@"[Kami] bootstrap start");

    KamiGuardStart();

    KamiHeartbeat *hb = [KamiHeartbeat shared];
    hb.onStatusChange = ^(KamiStatus status) {
        NSLog(@"[Kami] status -> %ld", (long)status);
        KamiGuardSetAuthorized(status == KamiStatusActive);
    };

    BOOL restored = [hb restoreAndStartHeartbeat];
    NSLog(@"[Kami] restore=%d hasToken=%d", restored, hb.hasToken ? 1 : 0);

    if (restored) {
        KamiGuardSetAuthorized(YES);
        // 校验通过 -> 加载定位破解插件
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ KamiLoadLocationPatch(); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self showExpireBadge]; });
        return;
    }

    NSLog(@"[Kami] not activated -> present verify UI");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KamiLicensePresent();
    });
}

#pragma mark - 到期时间常驻顶部

+ (void)showExpireBadge {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.expires <= 0) return;

    // 永久卡也显示（超过 10 年按「永久」处理）
    NSTimeInterval remain = hb.expires - [[NSDate date] timeIntervalSince1970];
    if (remain < 0) return;   // 已过期不显示，弹窗会处理
    BOOL isPermanent = (remain > 3650 * 86400.0);

    // 优先复用已挂载的 badge 及其 window
    static __weak UIWindow *cachedWin = nil;
    UILabel *badge = nil;
    UIWindow *win = cachedWin;
    if (win) {
        badge = (UILabel *)[win viewWithTag:0x4B414D49];
        if (!badge || !badge.superview) win = nil;   // 窗口失效则重找
    }
    if (!win) {
        win = [self findKeyWindow];
        cachedWin = win;
    }
    if (!win) {
        return;   // 不再重试，等下次 timer
    }
    badge = (UILabel *)[win viewWithTag:0x4B414D49];
    if (!badge) { /* 首次创建 */ }
    if (!badge) {
        badge = [[UILabel alloc] init];
        badge.tag = 0x4B414D49;
        badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        badge.textColor = [UIColor whiteColor];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.adjustsFontSizeToFitWidth = YES;
        badge.minimumScaleFactor = 0.7;
        badge.layer.cornerRadius = 14;
        badge.clipsToBounds = YES;
        badge.frame = CGRectMake(20, 58, win.bounds.size.width - 40, 28);
        badge.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        badge.userInteractionEnabled = NO;
        [win addSubview:badge];
        NSLog(@"[Kami] expire badge added (persistent)");
    }

    static NSDateFormatter *df = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm";
    });

    NSDate *expDate = [NSDate dateWithTimeIntervalSince1970:hb.expires];

    if (isPermanent) {
        badge.text = @"  永久有效  ";
        badge.backgroundColor = [UIColor colorWithRed:0.16 green:0.47 blue:0.9 alpha:0.92];
        static BOOL ptimerStarted = NO;
        if (!ptimerStarted) {
            ptimerStarted = YES;
            [NSTimer scheduledTimerWithTimeInterval:10.0 repeats:YES block:^(NSTimer *t) {
                KamiHeartbeat *h2 = [KamiHeartbeat shared];
                if (h2.expires <= 0) { [t invalidate]; return; }
                [KamiAutoLoader showExpireBadge];
            }];
        }
        return;
    }

    NSInteger left = (NSInteger)(hb.expires - [[NSDate date] timeIntervalSince1970]);
    NSString *leftText;
    if (left > 0) {
        NSInteger d = left / 86400;
        NSInteger h = (left % 86400) / 3600;
        NSInteger m = (left % 3600) / 60;
        if (d > 0) {
            leftText = [NSString stringWithFormat:@"%ld天%ld小时", (long)d, (long)h];
        } else if (h > 0) {
            leftText = [NSString stringWithFormat:@"%ld小时%ld分", (long)h, (long)m];
        } else {
            leftText = [NSString stringWithFormat:@"%ld分钟", (long)m];
        }
    } else {
        leftText = @"已到期";
    }

    badge.text = [NSString stringWithFormat:@"  到期 %@ · 剩余 %@  ", [df stringFromDate:expDate], leftText];
    // 剩余不足 24 小时变红
    badge.backgroundColor = (left < 86400)
        ? [UIColor colorWithRed:0.85 green:0.3 blue:0.25 alpha:0.92]
        : [UIColor colorWithRed:0.16 green:0.47 blue:0.9 alpha:0.92];

    static BOOL timerStarted = NO;
    if (!timerStarted) {
        timerStarted = YES;
        [NSTimer scheduledTimerWithTimeInterval:5.0 repeats:YES block:^(NSTimer *t) {
            KamiHeartbeat *h2 = [KamiHeartbeat shared];
            if (h2.expires <= 0) { [t invalidate]; return; }
            [KamiAutoLoader showExpireBadge];
        }];
    }
}

#pragma mark - 窗口查找

+ (UIWindow *)findKeyWindow {
    UIWindow *win = nil;

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            if (scene.activationState != UISceneActivationStateForegroundActive &&
                scene.activationState != UISceneActivationStateForegroundInactive) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) { win = w; break; }
            }
            if (win) break;
        }
        if (!win) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.windowLevel <= UIWindowLevelNormal + 1 && w.rootViewController) {
                        win = w; break;
                    }
                }
                if (win) break;
            }
        }
        if (!win) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                UIWindowScene *ws = (UIWindowScene *)scene;
                if (ws.windows.count > 0) { win = ws.windows.firstObject; break; }
            }
        }
    }

    if (!win) {
        NSArray *ws = [UIApplication sharedApplication].windows;
        for (UIWindow *w in ws) { if (w.isKeyWindow) { win = w; break; } }
        if (!win) {
            for (UIWindow *w in ws) { if (w.rootViewController) { win = w; break; } }
        }
        if (!win && ws.count > 0) win = ws.firstObject;
    }
    return win;
}

+ (UIViewController *)topViewControllerFrom:(UIViewController *)vc {
    if (vc.presentedViewController) {
        return [self topViewControllerFrom:vc.presentedViewController];
    }
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)vc;
        if (nav.visibleViewController) return [self topViewControllerFrom:nav.visibleViewController];
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UITabBarController *tab = (UITabBarController *)vc;
        if (tab.selectedViewController) return [self topViewControllerFrom:tab.selectedViewController];
    }
    return vc;
}

@end
