//
//  KamiEntry.m
//  dylib 加载入口（多重保障，确保一定弹窗）
//

#import "KamiHeartbeat.h"
#import <UIKit/UIKit.h>

void KamiLicensePresent(void);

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
    NSLog(@"[Kami] bootstrap OK, presenting license UI");

    KamiHeartbeat *hb = [KamiHeartbeat shared];
    hb.onStatusChange = ^(KamiStatus status) {
        NSLog(@"[Kami] status -> %ld", (long)status);
    };

    KamiLicensePresent();
    [hb restoreAndStartHeartbeat];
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
