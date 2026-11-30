--- a/DSH-Go/kami-dylib/KamiEntry.m
+++ b/DSH-Go/kami-dylib/KamiEntry.m
@@ -1,49 +1,91 @@
 //
 //  KamiEntry.m
-//  dylib 加载入口：
-//  1. +load 立即登记状态回调
-//  2. 首帧立刻弹验证框（秒弹，不犹豫）
-//  3. 冷启动有 token 则静默恢复心跳 + 后台校验，不重复弹
+//  dylib 加载入口（多重保障，确保一定弹窗）
 //
 
 #import "KamiHeartbeat.h"
 #import <UIKit/UIKit.h>
 
-// 由 KamiLicenseUI.m 提供
 void KamiLicensePresent(void);
 
 __attribute__((constructor))
 static void KamiInit(void) {
     @autoreleasepool {
-        NSLog(@"[Kami] plugin loaded, device=%@",
-              [KamiHeartbeat shared].device ?: @"?");
+        NSLog(@"[Kami] ========== PLUGIN LOADED ==========");
+        NSLog(@"[Kami] device=%@", [KamiHeartbeat shared].device ?: @"?");
     }
 }
 
 @interface KamiAutoLoader : NSObject
++ (void)bootstrap;
 @end
 
 @implementation KamiAutoLoader
 
 + (void)load {
-    @autoreleasepool {
-        KamiHeartbeat *hb = [KamiHeartbeat shared];
+    NSLog(@"[Kami] +load called");
 
-        hb.onStatusChange = ^(KamiStatus status) {
-            NSLog(@"[Kami] status -> %ld", (long)status);
-        };
+    // 监听 App 启动完成
+    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
+                                                      object:nil
+                                                       queue:[NSOperationQueue mainQueue]
+                                                  usingBlock:^(NSNotification *note) {
+        NSLog(@"[Kami] didFinishLaunching");
+        [self bootstrap];
+    }];
 
-        // 秒弹：主线程最早时机弹出验证框。
-        // 用 dispatch_async 到 main 保证 Window 已就绪，但不再额外延迟。
-        dispatch_async(dispatch_get_main_queue(), ^{
-            NSLog(@"[Kami] first frame, presenting license UI");
-            KamiLicensePresent();
+    // 兜底：如果启动通知已错过，延迟再试
+    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
+                   dispatch_get_main_queue(), ^{
+        NSLog(@"[Kami] fallback timer fired");
+        [self bootstrap];
+    });
+}
 
-            // 冷启动：有本地 token 就后台静默恢复心跳校验，
-            // 若有效会通过 onStatusChange 置 Active；弹框逻辑内已跳过 Active 状态。
-            [hb restoreAndStartHeartbeat];
+static BOOL gBootstrapped = NO;
+
++ (void)bootstrap {
+    if (gBootstrapped) return;
+
+    UIWindow *win = [self keyWindow];
+    if (!win || !win.rootViewController) {
+        // Window 还没好，等 0.5 秒再试
+        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
+                       dispatch_get_main_queue(), ^{
+            [self bootstrap];
         });
+        return;
     }
+
+    gBootstrapped = YES;
+    NSLog(@"[Kami] bootstrap OK, presenting license UI");
+
+    KamiHeartbeat *hb = [KamiHeartbeat shared];
+    hb.onStatusChange = ^(KamiStatus status) {
+        NSLog(@"[Kami] status -> %ld", (long)status);
+    };
+
+    KamiLicensePresent();
+    [hb restoreAndStartHeartbeat];
 }
 
++ (UIWindow *)keyWindow {
+    UIWindow *win = nil;
+    if (@available(iOS 13.0, *)) {
+        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
+            if (![scene isKindOfClass:NSClassFromString(@"UIWindowScene")]) continue;
+            for (UIWindow *w in scene.windows) {
+                if (w.isKeyWindow) { win = w; break; }
+            }
+            if (win) break;
+        }
+    }
+    if (!win) {
+        NSArray *ws = UIApplication.sharedApplication.windows;
+        for (UIWindow *w in ws) { if (w.isKeyWindow) { win = w; break; } }
+        if (!win && ws.count) win = ws.firstObject;
+    }
+    return win;
+}
+
 @end
