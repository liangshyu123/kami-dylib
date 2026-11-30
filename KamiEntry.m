//
//  KamiEntry.m
//  dylib 加载入口（多重保障，确保一定弹窗）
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
        NSLog(@"[Kami] device=%@", [KamiHeartbeat shared].device ?: @"?");
    }
}

static BOOL gBootstrapped = NO;

@interface KamiAutoLoader : NSObject
+ (void)bootstrap;
+ (void)showExpireBadge;
+ (UIWindow *)findKeyWindow;
@end

@implementation KamiAutoLoader

+ (void)load {
    NSLog(@"[Kami] +load called");

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        NSLog(@"[Kami] didFinishLaunching");
        [KamiAutoLoader bootstrap];
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSLog(@"[Kami] fallback timer fired");
        [KamiAutoLoader bootstrap];
    });
}

+ (void)bootstrap {
    if (gBootstrapped) return;

    UIWindow *win = [KamiAutoLoader findKeyWindow];
    if (!win || !win.rootViewController) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [KamiAutoLoader bootstrap];
        });
        return;
    }

    gBootstrapped = YES;

    // 启动防护（反调试 + hook 定位功能）
    KamiGuardStart();

    KamiHeartbeat *hb = [KamiHeartbeat shared];
    hb.onStatusChange = ^(KamiStatus status) {
        NSLog(@"[Kami] status -> %ld", (long)status);
        // 授权状态同步给防护层
        KamiGuardSetAuthorized(status == KamiStatusActive);
    };

    // 关键：先用本地 token 恢复，成功就不弹窗（试用 1 小时内可反复进出）
    BOOL restored = [hb restoreAndStartHeartbeat];
    NSLog(@"[Kami] restore result: %d (token=%@)", restored, hb.hasToken ? @"yes" : @"no");

    if (restored) {
        NSLog(@"[Kami] already activated, showing expire badge");
        KamiGuardSetAuthorized(YES);
        [KamiAutoLoader showExpireBadge];
        return;
    }

    NSLog(@"[Kami] not activated, presenting verify UI");
    KamiLicensePresent();
}

// D 方案：App 内常驻显示到期时间（悬浮小条，5 秒后自动淡出）
+ (void)showExpireBadge {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.expires <= 0) return;

    UIWindow *win = [self findKeyWindow];
    if (!win) return;

    NSDate *expDate = [NSDate dateWithTimeIntervalSince1970:hb.expires];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";

    NSInteger left = (NSInteger)(hb.expires - [[NSDate date] timeIntervalSince1970]);
    NSString *leftText = @"";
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
    badge.numberOfLines = 1;
    badge.adjustsFontSizeToFitWidth = YES;
    [badge sizeToFit];
    badge.layer.cornerRadius = 14;
    badge.clipsToBounds = YES;
    badge.frame = CGRectMake(20, 58, win.bounds.size.width - 40, 28);
    badge.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    badge.alpha = 0;

    [win addSubview:badge];

    [UIView animateWithDuration:0.3 animations:^{
        badge.alpha = 1.0;
    } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.6 animations:^{
                badge.alpha = 0;
            } completion:^(BOOL f2) {
                [badge removeFromSuperview];
            }];
        });
    }];
}

+ (UIWindow *)findKeyWindow {
    UIWindow *win = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) { win = w; break; }
            }
            if (win) break;
        }
    }
    if (!win) {
        NSArray *ws = [UIApplication sharedApplication].windows;
        for (UIWindow *w in ws) {
            if (w.isKeyWindow) { win = w; break; }
        }
        if (!win && ws.count > 0) win = ws.firstObject;
    }
    return win;
}

@end
