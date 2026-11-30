//
//  KamiLicenseUI.m
//  Card verification popup: instant show + paste + trial + all text from server config
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>

@interface KamiLicenseUI : NSObject
+ (void)presentIfNeeded;
+ (void)showWithText:(NSString *)prefill;
+ (void)showError:(NSString *)msg;
+ (void)showSuccess:(NSString *)msg;
+ (UIWindow *)keyWindow;
+ (void)present:(UIAlertController *)alert;
@end

@implementation KamiLicenseUI

+ (void)presentIfNeeded {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.status == KamiStatusActive) return;
    if (hb.status == KamiStatusActivating) return;

    [[KamiUIConfig shared] refreshFromServer:hb.serverBase];
    [self showWithText:nil];
}

+ (void)showWithText:(NSString *)prefill {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    KamiUIConfig *cfg = [KamiUIConfig shared];

    NSString *title = cfg.title ?: @"请输入卡密激活";
    if (hb.status == KamiStatusExpired)        title = @"卡密已到期";
    else if (hb.status == KamiStatusSuspended) title = @"授权已失效";

    NSMutableString *message = [NSMutableString string];
    if (cfg.subtitle.length) [message appendString:cfg.subtitle];
    if (cfg.notice.length) {
        if (message.length) [message appendString:@"\n\n"];
        [message appendString:cfg.notice];
    }
    if (!message.length) [message appendString:@"请粘贴或输入你的卡密"];

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:title
                         message:message
                  preferredStyle:UIAlertControllerStyleAlert];

    BOOL dark = [cfg.theme isEqualToString:@"dark"];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"输入卡密";
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        field.keyboardType = UIKeyboardTypeASCIICapable;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        if (prefill.length) field.text = prefill;
        if (dark) {
            field.textColor = [UIColor whiteColor];
            field.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1.0];
        }
    }];

    if (dark && @available(iOS 13.0, *)) {
        alert.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    UITextField *input = alert.textFields.firstObject;

    UIAlertAction *paste = [UIAlertAction actionWithTitle:(cfg.pasteBtn ?: @"粘贴")
                                                    style:UIAlertActionStyleDefault
                                                  handler:^(UIAlertAction *_) {
        NSString *s = [UIPasteboard generalPasteboard].string ?: @"";
        NSString *clean = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [self showWithText:clean];
    }];

    UIAlertAction *trial = nil;
    if (cfg.trialEnabled) {
        NSString *trialTitle = [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"试用 1 小时");
        trial = [UIAlertAction actionWithTitle:trialTitle style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *_) {
            [hb trialWithCompletion:^(BOOL ok, NSString *msg) {
                if (ok) [self showSuccess:msg ?: @"试用已开通"];
                else { [self showError:msg ?: @"试用失败"]; [self showWithText:nil]; }
            }];
        }];
    }

    UIAlertAction *activate = [UIAlertAction actionWithTitle:(cfg.activateBtn ?: @"激活")
                                                       style:UIAlertActionStyleDefault
                                                     handler:^(UIAlertAction *_) {
        NSString *key = [input.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!key.length) { [self showError:@"卡密不能为空"]; [self showWithText:nil]; return; }
        [hb activateWithCardKey:key completion:^(BOOL ok, NSString *msg) {
            if (ok) [self showSuccess:msg ?: @"激活成功"];
            else { [self showError:msg ?: @"激活失败"]; [self showWithText:key]; }
        }];
    }];

    UIAlertAction *cancel = [UIAlertAction actionWithTitle:(cfg.cancelBtn ?: @"取消")
                                                     style:UIAlertActionStyleCancel
                                                   handler:nil];

    [alert addAction:paste];
    if (trial) [alert addAction:trial];
    [alert addAction:activate];
    [alert addAction:cancel];

    [self present:alert];
}

+ (void)showError:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"提示"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self present:a];
}

+ (void)showSuccess:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"✅"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"开始使用" style:UIAlertActionStyleDefault handler:nil]];
    [self present:a];
}

+ (UIWindow *)keyWindow {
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

+ (void)present:(UIAlertController *)alert {
    UIWindow *win = [self keyWindow];
    if (!win) {
        NSLog(@"[Kami] present FAILED: no key window");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIWindow *w2 = [self keyWindow];
            if (w2 && w2.rootViewController) {
                NSLog(@"[Kami] present retry OK");
                [w2.rootViewController presentViewController:alert animated:YES completion:nil];
            }
        });
        return;
    }

    UIViewController *vc = win.rootViewController;
    if (!vc) {
        NSLog(@"[Kami] present FAILED: no rootViewController");
        return;
    }

    while (vc.presentedViewController) vc = vc.presentedViewController;

    NSLog(@"[Kami] presenting alert on %@", NSStringFromClass([vc class]));
    [vc presentViewController:alert animated:YES completion:^{
        NSLog(@"[Kami] alert presented");
    }];
}

@end

void KamiLicensePresent(void) {
    [KamiLicenseUI presentIfNeeded];
}
