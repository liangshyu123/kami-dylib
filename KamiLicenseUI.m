//
//  KamiLicenseUI.m
//  全屏卡密验证界面：封面图 + 输入 + 粘贴 + 试用 + 取消即退出
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>

@interface KamiLicenseUI : NSObject
+ (void)presentIfNeeded;
@end

@interface KamiLicenseVC : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@end

@implementation KamiLicenseVC {
    UITextField *_input;
    UILabel     *_tip;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    KamiUIConfig *cfg = [KamiUIConfig shared];
    BOOL dark = ![cfg.theme isEqualToString:@"light"];

    UIColor *bg      = dark ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:1.0]
                            : [UIColor whiteColor];
    UIColor *textCol = dark ? [UIColor whiteColor] : [UIColor blackColor];
    UIColor *subCol  = dark ? [UIColor colorWithWhite:0.65 alpha:1.0]
                            : [UIColor colorWithWhite:0.35 alpha:1.0];
    UIColor *boxCol  = dark ? [UIColor colorWithWhite:0.17 alpha:1.0]
                            : [UIColor colorWithWhite:0.95 alpha:1.0];
    UIColor *accent  = [UIColor colorWithRed:0.15 green:0.53 blue:1.0 alpha:1.0];

    self.view.backgroundColor = bg;

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:sv];
    self.scroll = sv;

    CGFloat W = self.view.bounds.size.width;
    CGFloat pad = 24;
    CGFloat y = 60;

    // ---- 封面图 ----
    if (cfg.coverUrl.length) {
        UIImageView *cover = [[UIImageView alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 0)];
        cover.contentMode = UIViewContentModeScaleAspectFill;
        cover.clipsToBounds = YES;
        cover.layer.cornerRadius = 14;
        cover.backgroundColor = boxCol;
        cover.tag = 9001;
        [sv addSubview:cover];

        // 异步加载，但要处理 http 的 ATS 问题（服务器是 https）
        NSURL *imgUrl = [NSURL URLWithString:cfg.coverUrl];
        if (imgUrl) {
            dispatch_async(dispatch_get_global_queue(0, 0), ^{
                NSData *d = [NSData dataWithContentsOfURL:imgUrl];
                if (!d) return;
                UIImage *img = [UIImage imageWithData:d];
                if (!img) return;
                dispatch_async(dispatch_get_main_queue(), ^{
                    cover.image = img;
                    CGFloat h = (W - pad*2) * (img.size.height / MAX(img.size.width, 1));
                    h = MIN(h, 220);
                    cover.frame = CGRectMake(pad, y, W - pad*2, h);
                });
            });
        }
        y += 200;
    }

    // ---- 标题 ----
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 34)];
    title.text = cfg.title ?: @"请输入卡密";
    title.font = [UIFont boldSystemFontOfSize:24];
    title.textColor = textCol;
    title.textAlignment = NSTextAlignmentCenter;
    [sv addSubview:title];
    y += 42;

    // ---- 副标题 ----
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 22)];
    sub.text = cfg.subtitle ?: @"";
    sub.font = [UIFont systemFontOfSize:14];
    sub.textColor = subCol;
    sub.textAlignment = NSTextAlignmentCenter;
    [sv addSubview:sub];
    y += 36;

    // ---- 公告 ----
    if (cfg.notice.length || cfg.contact.length) {
        NSMutableString *n = [NSMutableString string];
        if (cfg.notice.length) [n appendString:cfg.notice];
        if (cfg.contact.length) {
            if (n.length) [n appendString:@"\n"];
            [n appendString:cfg.contact];
        }
        UILabel *notice = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 60)];
        notice.text = n;
        notice.font = [UIFont systemFontOfSize:13];
        notice.textColor = subCol;
        notice.textAlignment = NSTextAlignmentCenter;
        notice.numberOfLines = 0;
        [notice sizeToFit];
        notice.frame = CGRectMake(pad, y, W - pad*2, notice.frame.size.height);
        [sv addSubview:notice];
        y += notice.frame.size.height + 20;
    }

    // ---- 输入框 ----
    _input = [[UITextField alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 50)];
    _input.placeholder = @"输入卡密";
    _input.font = [UIFont systemFontOfSize:16];
    _input.textColor = textCol;
    _input.backgroundColor = boxCol;
    _input.layer.cornerRadius = 10;
    _input.layer.borderWidth = 1;
    _input.layer.borderColor = [UIColor colorWithWhite:0.3 alpha:1].CGColor;
    _input.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 50)];
    _input.leftViewMode = UITextFieldViewModeAlways;
    _input.clearButtonMode = UITextFieldViewModeWhileEditing;
    _input.autocorrectionType = UITextAutocorrectionTypeNo;
    _input.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    _input.keyboardType = UIKeyboardTypeASCIICapable;
    _input.delegate = self;
    _input.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"输入卡密"
            attributes:@{NSForegroundColorAttributeName: subCol}];
    [sv addSubview:_input];
    y += 64;

    // ---- 提示 ----
    _tip = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 20)];
    _tip.font = [UIFont systemFontOfSize:12];
    _tip.textColor = [UIColor colorWithRed:1 green:0.3 blue:0.3 alpha:1];
    _tip.textAlignment = NSTextAlignmentCenter;
    [sv addSubview:_tip];
    y += 28;

    // ---- 粘贴按钮 ----
    UIButton *paste = [self makeButton:@"粘贴卡密" y:y color:boxCol textColor:textCol W:W pad:pad];
    [paste addTarget:self action:@selector(onPaste) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:paste];
    y += 60;

    // ---- 激活按钮 ----
    UIButton *act = [self makeButton:(cfg.activateBtn ?: @"激活并进入") y:y color:accent textColor:[UIColor whiteColor] W:W pad:pad];
    act.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [act addTarget:self action:@selector(onActivate) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:act];
    y += 64;

    // ---- 试用按钮 ----
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (cfg.trialEnabled) {
        NSString *tt = [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"免费试用 1 小时");
        UIButton *trial = [self makeButton:tt y:y color:boxCol textColor:accent W:W pad:pad];
        trial.titleLabel.font = [UIFont systemFontOfSize:16];
        [trial addTarget:self action:@selector(onTrial) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:trial];
        y += 60;
    }

    // ---- 取消按钮 ----
    UIButton *cancel = [self makeButton:(cfg.cancelBtn ?: @"取消") y:y color:[UIColor clearColor] textColor:subCol W:W pad:pad];
    cancel.titleLabel.font = [UIFont systemFontOfSize:15];
    [cancel addTarget:self action:@selector(onCancel) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:cancel];
    y += 60;

    sv.contentSize = CGSizeMake(W, y + 40);
}

- (UIButton *)makeButton:(NSString *)title y:(CGFloat)y color:(UIColor *)bg textColor:(UIColor *)fg W:(CGFloat)W pad:(CGFloat)pad {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(pad, y, W - pad*2, 50);
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:fg forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16];
    b.backgroundColor = bg;
    b.layer.cornerRadius = 10;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return b;
}

- (void)onPaste {
    NSString *s = [UIPasteboard generalPasteboard].string ?: @"";
    NSString *clean = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _input.text = clean;
    _tip.text = @"已粘贴";
    _tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.4 alpha:1];
}

- (void)onActivate {
    NSString *key = [_input.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!key.length) {
        _tip.text = @"卡密不能为空";
        _tip.textColor = [UIColor colorWithRed:1 green:0.3 blue:0.3 alpha:1];
        return;
    }
    _tip.text = @"验证中…";
    _tip.textColor = [UIColor colorWithWhite:0.6 alpha:1];

    __weak typeof(self) weakSelf = self;
    [[KamiHeartbeat shared] activateWithCardKey:key completion:^(BOOL ok, NSString *msg) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (ok) {
            [self dismissAndContinue];
        } else {
            self->_tip.text = msg ?: @"激活失败";
            self->_tip.textColor = [UIColor colorWithRed:1 green:0.3 blue:0.3 alpha:1];
        }
    }];
}

- (void)onTrial {
    _tip.text = @"申请试用中…";
    _tip.textColor = [UIColor colorWithWhite:0.6 alpha:1];

    __weak typeof(self) weakSelf = self;
    [[KamiHeartbeat shared] trialWithCompletion:^(BOOL ok, NSString *msg) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (ok) {
            [self dismissAndContinue];
        } else {
            self->_tip.text = msg ?: @"试用失败";
            self->_tip.textColor = [UIColor colorWithRed:1 green:0.3 blue:0.3 alpha:1];
        }
    }];
}

- (void)onCancel {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    if (cfg.exitOnCancel) {
        // 直接退出 App，防止跳过验证白嫖
        NSLog(@"[Kami] cancel pressed -> exit app");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            exit(0);
        });
    } else {
        [self dismissAndContinue];
    }
}

- (void)dismissAndContinue {
    NSLog(@"[Kami] verification passed, dismissing");
    [self dismissViewControllerAnimated:YES completion:^{
        NSLog(@"[Kami] ready to use");
    }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [self onActivate];
    return YES;
}

@end

#pragma mark -

@implementation KamiLicenseUI

+ (void)presentIfNeeded {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.status == KamiStatusActive) return;
    if (hb.status == KamiStatusActivating) return;

    [[KamiUIConfig shared] refreshFromServer:hb.serverBase];

    // 稍等一下，让配置拉回来后弹窗
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self showFullScreen];
    });
}

+ (void)showFullScreen {
    UIWindow *win = [self keyWindow];
    if (!win || !win.rootViewController) {
        NSLog(@"[Kami] no window, retry");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self showFullScreen];
        });
        return;
    }

    KamiLicenseVC *vc = [[KamiLicenseVC alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    vc.view.backgroundColor = [UIColor blackColor];

    UIViewController *top = win.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;

    NSLog(@"[Kami] presenting fullscreen verify VC");
    [top presentViewController:vc animated:NO completion:^{
        NSLog(@"[Kami] verify VC presented");
    }];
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

@end

void KamiLicensePresent(void) {
    [KamiLicenseUI presentIfNeeded];
}
