//
//  KamiEntry.m
//  dylib 加载入口 —— 兼容 UIKit / SwiftUI(纯 @main App) 两种生命周期
//
//  关键点：SwiftUI App 的 Window 出现得比 didFinishLaunching 晚很多，
//  所以这里改成「持续轮询直到拿到可用的 rootViewController」再弹窗。
//

#import "KamiHeartbeat.h"
#import <UIKit/UIKit.h>

void KamiLicensePresent(void);
void KamiGuardStart(void);
void KamiGuardSetAuthorized(BOOL ok);

__attribute__((constructor))
static void KamiInit(void) {
    @autoreleasepool {
        NSLog(@"[Kami] ========== PLUGIN LOADED ==========");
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

    // 各种能拿到的时机都挂一下，谁先到就用谁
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

    // 兜底：立刻开始轮询（应对 SwiftUI 通知不来或来太晚）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader beginWaiting];
    });
}

+ (void)beginWaiting {
    if (gBootstrapped) return;

    // 用轮询而不是一次性检查：SwiftUI 的 Window 可能在 1~3 秒后才稳定
    [self probe];
}

+ (void)probe {
    if (gBootstrapped) return;

    gProbeCount++;

    UIViewController *top = [self topViewController];
    if (top && top.view.window) {
        NSLog(@"[Kami] window ready after %ld probes, top=%@",
              (long)gProbeCount, NSStringFromClass([top class]));
        [self bootstrap];
        return;
    }

    // 最多等 20 秒（40 次 x 0.5s）
    if (gProbeCount > 40) {
        NSLog(@"[Kami] ⚠️ 等待 Window 超时，强制尝试弹窗（可能失败）");
        [self bootstrap];
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader probe];
    });
}

+ (void)bootstrap {
    if (gBootstrapped) return;
    gBootstrapped = YES;

    NSLog(@"[Kami] bootstrap start");

    // 启动防护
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
        [self showExpireBadge];
        return;
    }

    NSLog(@"[Kami] not activated -> present verify UI");
    // 给 SwiftUI 一点时间把首屏绘制完，避免弹窗被盖住
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KamiLicensePresent();
    });
}

#pragma mark - 顶层 VC

+ (UIViewController *)topViewController {
    UIWindow *win = [self findKeyWindow];
    if (!win) return nil;
    UIViewController *vc = win.rootViewController;
    if (!vc) return nil;
    return [self topViewControllerFrom:vc];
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

+ (UIWindow *)findKeyWindow {
    UIWindow *win = nil;

    if (@available(iOS 13.0, *)) {
        // 优先：前台活跃场景的 keyWindow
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
        // 次选：任意场景的任意 window
        if (!win) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.windowLevel < UIWindowLevelAlert && w.rootViewController) { win = w; break; }
                }
                if (win) break;
            }
        }
    }

    if (!win) {
        NSArray *ws = [UIApplication sharedApplication].windows;
        for (UIWindow *w in ws) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win) {
            for (UIWindow *w in ws) {
                if (w.rootViewController) { win = w; break; }
            }
        }
    }
    return win;
}

#pragma mark - 到期提示条

+ (void)showExpireBadge {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.expires <= 0) return;

    UIWindow *win = [self findKeyWindow];
    if (!win) {
        // 窗口还没好，稍后重试
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self showExpireBadge]; });
        return;
    }

    // 已经挂过就只更新文字
    UILabel *badge = (UILabel *)[win viewWithTag:0x4B414D49];
    if (!badge) {
        badge = [[UILabel alloc] init];
        badge.tag = 0x4B414D49;
        badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        badge.textColor = [UIColor whiteColor];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.adjustsFontSizeToFitWidth = YES;
        badge.minimumScaleFactor = 0.75;
        badge.layer.cornerRadius = 14;
        badge.clipsToBounds = YES;
        badge.frame = CGRectMake(20, 58, win.bounds.size.width - 40, 28);
        badge.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        badge.userInteractionEnabled = NO;
        [win addSubview:badge];
        NSLog(@"[Kami] expire badge added (persistent)");
    }

    // 刷新内容
    NSDate *expDate = [NSDate dateWithTimeIntervalSince1970:hb.expires];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";

    NSInteger left = (NSInteger)(hb.expires - [[NSDate date] timeIntervalSince1970]);
    NSString *leftText;
    if (left > 0) {
        NSInteger d = left / 86400, h = (left % 86400) / 3600, m = (left % 3600) / 60;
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
    badge.backgroundColor = left < 86400
        ? [UIColor colorWithRed:0.85 green:0.3 blue:0.25 alpha:0.92]
        : [UIColor colorWithRed:0.16 green:0.47 blue:0.9 alpha:0.92];

    // 每秒刷新一次
    static BOOL timerStarted = NO;
    if (!timerStarted) {
        timerStarted = YES;
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            KamiHeartbeat *h2 = [KamiHeartbeat shared];
            if (h2.expires <= 0) { [t invalidate]; return; }
            [KamiAutoLoader showExpireBadge];
        }];
    }
}

+ (UIWindow *)findKeyWindow;
+ (UIViewController *)topViewControllerFrom:(UIViewController *)vc;
@end

@implementation KamiAutoLoader

+ (void)load {
    NSLog(@"[Kami] +load called");

    // 各种能拿到的时机都挂一下，谁先到就用谁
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

    // 兜底：立刻开始轮询（应对 SwiftUI 通知不来或来太晚）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader beginWaiting];
    });
}

+ (void)beginWaiting {
    if (gBootstrapped) return;

    // 用轮询而不是一次性检查：SwiftUI 的 Window 可能在 1~3 秒后才稳定
    [self probe];
}

+ (void)probe {
    if (gBootstrapped) return;

    gProbeCount++;

    UIViewController *top = [self topViewController];
    if (top && top.view.window) {
        NSLog(@"[Kami] window ready after %ld probes, top=%@",
              (long)gProbeCount, NSStringFromClass([top class]));
        [self bootstrap];
        return;
    }

    // 最多等 20 秒（40 次 x 0.5s）
    if (gProbeCount > 40) {
        NSLog(@"[Kami] ⚠️ 等待 Window 超时，强制尝试弹窗（可能失败）");
        [self bootstrap];
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [KamiAutoLoader probe];
    });
}

+ (void)bootstrap {
    if (gBootstrapped) return;
    gBootstrapped = YES;

    NSLog(@"[Kami] bootstrap start");

    // 启动防护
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
        [self showExpireBadge];
        return;
    }

    NSLog(@"[Kami] not activated -> present verify UI");
    // 给 SwiftUI 一点时间把首屏绘制完，避免弹窗被盖住
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KamiLicensePresent();
    });
}

#pragma mark - 顶层 VC

+ (UIViewController *)topViewController {
    UIWindow *win = [self findKeyWindow];
    if (!win) return nil;
    UIViewController *vc = win.rootViewController;
    if (!vc) return nil;
    return [self topViewControllerFrom:vc];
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

+ (UIWindow *)findKeyWindow {
    UIWindow *win = nil;

    if (@available(iOS 13.0, *)) {
        // 优先：前台活跃场景的 keyWindow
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
        // 次选：任意场景的任意 window
        if (!win) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.windowLevel < UIWindowLevelAlert && w.rootViewController) { win = w; break; }
                }
                if (win) break;
            }
        }
    }

    if (!win) {
        NSArray *ws = [UIApplication sharedApplication].windows;
        for (UIWindow *w in ws) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win) {
            for (UIWindow *w in ws) {
                if (w.rootViewController) { win = w; break; }
            }
        }
    }
    return win;
}

#pragma mark - 到期提示条

+ (void)showExpireBadge {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.expires <= 0) return;

    UIWindow *win = [self findKeyWindow];
    if (!win) return;

    NSDate *expDate = [NSDate dateWithTimeIntervalSince1970:hb.expires];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";

    NSInteger left = (NSInteger)(hb.expires - [[NSDate date] timeIntervalSince1970]);
    NSString *leftText;
    if (left > 0) {
        NSInteger h = left / 3600, m = (left % 3600) / 60;
        leftText = h > 0 ? [NSString stringWithFormat:@"剩余 %ld 小时 %ld 分", (long)h, (long)m]
                         : [NSString stringWithFormat:@"剩余 %ld 分钟", (long)m];
    } else {
        leftText = @"已到期";
    }

    UILabel *badge = [[UILabel alloc] init];
    badge.text = [NSString stringWithFormat:@"  到期：%@  %@  ", [df stringFromDate:expDate], leftText];
    badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    badge.textColor = [UIColor whiteColor];
    badge.backgroundColor = left < 600
        ? [UIColor colorWithRed:0.85 green:0.3 blue:0.25 alpha:0.92]
        : [UIColor colorWithRed:0.16 green:0.47 blue:0.9 alpha:0.92];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.adjustsFontSizeToFitWidth = YES;
    badge.layer.cornerRadius = 14;
    badge.clipsToBounds = YES;
    badge.frame = CGRectMake(20, 58, win.bounds.size.width - 40, 28);
    badge.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    badge.alpha = 0;

    [win addSubview:badge];

    [UIView animateWithDuration:0.3 animations:^{ badge.alpha = 1.0; }
                     completion:^(BOOL f) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.6 animations:^{ badge.alpha = 0; }
                             completion:^(BOOL f2) { [badge removeFromSuperview]; }];
        });
    }];
}

@end
