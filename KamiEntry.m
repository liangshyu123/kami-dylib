//
//  KamiEntry.m
//  dylib 加载入口：
//  1. +load 立即登记状态回调
//  2. 首帧立刻弹验证框（秒弹，不犹豫）
//  3. 冷启动有 token 则静默恢复心跳 + 后台校验，不重复弹
//

#import "KamiHeartbeat.h"
#import <UIKit/UIKit.h>

// 由 KamiLicenseUI.m 提供
void KamiLicensePresent(void);

__attribute__((constructor))
static void KamiInit(void) {
    @autoreleasepool {
        NSLog(@"[Kami] plugin loaded, device=%@",
              [KamiHeartbeat shared].device ?: @"?");
    }
}

@interface KamiAutoLoader : NSObject
@end

@implementation KamiAutoLoader

+ (void)load {
    @autoreleasepool {
        KamiHeartbeat *hb = [KamiHeartbeat shared];

        hb.onStatusChange = ^(KamiStatus status) {
            NSLog(@"[Kami] status -> %ld", (long)status);
        };

        // 秒弹：主线程最早时机弹出验证框。
        // 用 dispatch_async 到 main 保证 Window 已就绪，但不再额外延迟。
        dispatch_async(dispatch_get_main_queue(), ^{
            NSLog(@"[Kami] first frame, presenting license UI");
            KamiLicensePresent();

            // 冷启动：有本地 token 就后台静默恢复心跳校验，
            // 若有效会通过 onStatusChange 置 Active；弹框逻辑内已跳过 Active 状态。
            [hb restoreAndStartHeartbeat];
        });
    }
}

@end
