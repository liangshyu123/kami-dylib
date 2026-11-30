--- a/DSH-Go/kami-dylib/KamiLicenseUI.m
+++ b/DSH-Go/kami-dylib/KamiLicenseUI.m
@@ -1,9 +1,32 @@
 
 + (void)present:(UIAlertController *)alert {
     UIWindow *win = [self keyWindow];
+    if (!win) {
+        NSLog(@"[Kami] present FAILED: no key window");
+        // 兜底：0.8 秒后重试一次
+        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
+                       dispatch_get_main_queue(), ^{
+            UIWindow *w2 = [self keyWindow];
+            if (w2 && w2.rootViewController) {
+                NSLog(@"[Kami] present retry OK");
+                [w2.rootViewController presentViewController:alert animated:YES completion:nil];
+            }
+        });
+        return;
+    }
+
     UIViewController *vc = win.rootViewController;
+    if (!vc) {
+        NSLog(@"[Kami] present FAILED: no rootViewController");
+        return;
+    }
+
     while (vc.presentedViewController) vc = vc.presentedViewController;
-    if (vc) [vc presentViewController:alert animated:YES completion:nil];
+
+    NSLog(@"[Kami] presenting alert on %@", NSStringFromClass([vc class]));
+    [vc presentViewController:alert animated:YES completion:^{
+        NSLog(@"[Kami] alert presented");
+    }];
 }
 
 @end
