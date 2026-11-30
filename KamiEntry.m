--- a/DSH-Go/kami-dylib/KamiEntry.m
+++ b/DSH-Go/kami-dylib/KamiEntry.m
@@ -16,8 +16,11 @@
     }
 }
 
+static BOOL gBootstrapped = NO;
+
 @interface KamiAutoLoader : NSObject
 + (void)bootstrap;
++ (UIWindow *)findKeyWindow;
 @end
 
 @implementation KamiAutoLoader
@@ -25,34 +28,29 @@
 + (void)load {
     NSLog(@"[Kami] +load called");
 
-    // 监听 App 启动完成
     [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                       object:nil
                                                        queue:[NSOperationQueue mainQueue]
                                                   usingBlock:^(NSNotification *note) {
         NSLog(@"[Kami] didFinishLaunching");
-        [self bootstrap];
+        [KamiAutoLoader bootstrap];
     }];
 
-    // 兜底：如果启动通知已错过，延迟再试
     dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                    dispatch_get_main_queue(), ^{
         NSLog(@"[Kami] fallback timer fired");
-        [self bootstrap];
+        [KamiAutoLoader bootstrap];
     });
 }
 
-static BOOL gBootstrapped = NO;
-
 + (void)bootstrap {
     if (gBootstrapped) return;
 
-    UIWindow *win = [self keyWindow];
+    UIWindow *win = [KamiAutoLoader findKeyWindow];
     if (!win || !win.rootViewController) {
-        // Window 还没好，等 0.5 秒再试
         dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                        dispatch_get_main_queue(), ^{
-            [self bootstrap];
+            [KamiAutoLoader bootstrap];
         });
         return;
     }
@@ -69,21 +67,24 @@
     [hb restoreAndStartHeartbeat];
 }
 
-+ (UIWindow *)keyWindow {
++ (UIWindow *)findKeyWindow {
     UIWindow *win = nil;
     if (@available(iOS 13.0, *)) {
-        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
-            if (![scene isKindOfClass:NSClassFromString(@"UIWindowScene")]) continue;
-            for (UIWindow *w in scene.windows) {
+        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
+            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
+            UIWindowScene *ws = (UIWindowScene *)scene;
+            for (UIWindow *w in ws.windows) {
                 if (w.isKeyWindow) { win = w; break; }
             }
             if (win) break;
         }
     }
     if (!win) {
-        NSArray *ws = UIApplication.sharedApplication.windows;
-        for (UIWindow *w in ws) { if (w.isKeyWindow) { win = w; break; } }
-        if (!win && ws.count) win = ws.firstObject;
+        NSArray *ws = [UIApplication sharedApplication].windows;
+        for (UIWindow *w in ws) {
+            if (w.isKeyWindow) { win = w; break; }
+        }
+        if (!win && ws.count > 0) win = ws.firstObject;
     }
     return win;
 }
