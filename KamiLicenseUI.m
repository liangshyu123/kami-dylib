//
//  KamiLicenseUI.m
//  全屏验证界面：背景图 + 可配置按钮 + 显示到期时间
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>

// 弹窗状态（全局）
static BOOL gPresenting = NO;

void KamiResetPresenting(void) {
    gPresenting = NO;
}

@interface KamiLicenseUI : NSObject
+ (void)presentIfNeeded;
+ (void)showVerifyUI;
@end

@interface KamiLicenseVC : UIViewController <UITextFieldDelegate>
- (UIButton *)makeButton:(NSString *)title y:(CGFloat)y bg:(UIColor *)bg fg:(UIColor *)fg
                       W:(CGFloat)W pad:(CGFloat)pad;
- (NSDictionary *)parsePositions:(NSString *)raw;
- (CGPoint)pointFor:(NSString *)key inMap:(NSDictionary *)map defaultY:(CGFloat)dy;
- (void)bindAction:(UIButton *)btn key:(NSString *)key;
- (void)onPaste;
- (void)onActivate;
- (void)onTrial;
- (void)onCancel;
@end

@implementation KamiLicenseVC {
    UITextField *_input;
    UILabel     *_tip;
    UIImageView *_bg;
    UIView      *_overlay;
    BOOL        _dark;
    UIColor     *_accent;
    UIColor     *_textCol;
    UIColor     *_subCol;
    UIColor     *_boxCol;
}

// 解析 #RRGGBB 颜色
static UIColor *KamiColor(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:[NSString class]] || hex.length < 7) return fallback;
    NSString *h = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (h.length != 6) return fallback;
    unsigned int r = 0, g = 0, b = 0;
    NSScanner *sc = [NSScanner scannerWithString:h];
    unsigned int val = 0;
    if (![sc scanHexInt:&val]) return fallback;
    r = (val >> 16) & 0xFF; g = (val >> 8) & 0xFF; b = val & 0xFF;
    return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:1.0];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    KamiUIConfig *cfg = [KamiUIConfig shared];
    KamiHeartbeat *hb  = [KamiHeartbeat shared];

    _dark    = ![cfg.theme isEqualToString:@"light"];
    _accent  = KamiColor(cfg.accentColor, [UIColor colorWithRed:0.15 green:0.47 blue:0.95 alpha:1.0]);
    _textCol = _dark ? [UIColor whiteColor] : [UIColor blackColor];
    _subCol  = _dark ? [UIColor colorWithWhite:0.72 alpha:1.0] : [UIColor colorWithWhite:0.35 alpha:1.0];
    _boxCol  = _dark ? [UIColor colorWithWhite:0.18 alpha:0.85] : [UIColor colorWithWhite:0.96 alpha:0.9];

    self.view.backgroundColor = _dark ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:1.0]
                                      : [UIColor whiteColor];

    // ---- 封面图：全屏铺满作为背景 ----
    if (cfg.coverUrl.length) {
        _bg = [[UIImageView alloc] initWithFrame:self.view.bounds];
        _bg.contentMode = UIViewContentModeScaleAspectFill;
        _bg.clipsToBounds = YES;
        _bg.backgroundColor = [UIColor clearColor];
        _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:_bg];

        // 支持两种格式：data:image/...;base64,xxx 或 http(s) URL
        NSString *cu = cfg.coverUrl;
        if ([cu hasPrefix:@"data:image"]) {
            NSRange r = [cu rangeOfString:@"base64,"];
            if (r.location != NSNotFound) {
                NSString *b64 = [cu substringFromIndex:r.location + r.length];
                NSData *d = [[NSData alloc] initWithBase64EncodedString:b64
                                                                 options:NSDataBase64DecodingIgnoreUnknownCharacters];
                if (d) {
                    UIImage *img = [UIImage imageWithData:d];
                    if (img) _bg.image = img;
                }
            }
        } else {
            NSURL *imgUrl = [NSURL URLWithString:cu];
            if (imgUrl) {
                dispatch_async(dispatch_get_global_queue(0, 0), ^{
                    NSData *d = [NSData dataWithContentsOfURL:imgUrl];
                    if (!d) return;
                    UIImage *img = [UIImage imageWithData:d];
                    if (!img) return;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [UIView transitionWithView:self->_bg duration:0.25
                                           options:UIViewAnimationOptionTransitionCrossDissolve
                                        animations:^{ self->_bg.image = img; }
                                        completion:nil];
                    });
                });
            }
        }

        // 半透明遮罩，保证文字清晰可读（可后台调暗度）
        _overlay = [[UIView alloc] initWithFrame:self.view.bounds];
        _overlay.backgroundColor = _dark
            ? [UIColor colorWithWhite:0 alpha:0.62]
            : [UIColor colorWithWhite:1 alpha:0.72];
        _overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:_overlay];
    }

    // ---- 内容区 ----
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.backgroundColor = [UIColor clearColor];
    [self.view addSubview:sv];

    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat pad = 26;

    // 内容垂直居中（全屏背景时）
    CGFloat contentH = 520;   // 预估内容高度
    CGFloat y = cfg.coverUrl.length ? MAX(80, (H - contentH) / 2.0) : 90;

    // 标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 34)];
    title.text = cfg.title ?: @"请输入卡密";
    title.font = [UIFont boldSystemFontOfSize:26];
    title.textColor = _textCol;
    title.textAlignment = NSTextAlignmentCenter;
    title.adjustsFontSizeToFitWidth = YES;
    [sv addSubview:title];
    y += 44;

    // 副标题
    if (cfg.subtitle.length) {
        UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 22)];
        sub.text = cfg.subtitle;
        sub.font = [UIFont systemFontOfSize:14];
        sub.textColor = _subCol;
        sub.textAlignment = NSTextAlignmentCenter;
        [sv addSubview:sub];
        y += 32;
    }

    // 公告 + 联系方式
    if (cfg.notice.length || cfg.contact.length) {
        NSMutableString *n = [NSMutableString string];
        if (cfg.notice.length) [n appendString:cfg.notice];
        if (cfg.contact.length) {
            if (n.length) [n appendString:@"\n"];
            [n appendString:cfg.contact];
        }
        UILabel *notice = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 0)];
        notice.text = n;
        notice.font = [UIFont systemFontOfSize:13];
        notice.textColor = _subCol;
        notice.textAlignment = NSTextAlignmentCenter;
        notice.numberOfLines = 0;
        [notice sizeToFit];
        notice.frame = CGRectMake(pad, y, W - pad*2, notice.frame.size.height);
        [sv addSubview:notice];
        y += notice.frame.size.height + 18;
    }

    // 到期时间提示
    if (cfg.showExpire && hb.expires > 0) {
        NSDate *expDate = [NSDate dateWithTimeIntervalSince1970:hb.expires];
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm";
        NSInteger left = (NSInteger)(hb.expires - [[NSDate date] timeIntervalSince1970]);
        NSString *leftText = @"";
        if (left > 0) {
            NSInteger h = left / 3600, m = (left % 3600) / 60;
            leftText = h > 0 ? [NSString stringWithFormat:@"剩余 %ld 小时 %ld 分", (long)h, (long)m]
                             : [NSString stringWithFormat:@"剩余 %ld 分钟", (long)m];
        }
        UILabel *exp = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 0)];
        exp.text = [NSString stringWithFormat:@"到期时间：%@  %@", [df stringFromDate:expDate], leftText];
        exp.font = [UIFont systemFontOfSize:12];
        exp.textColor = _subCol;
        exp.textAlignment = NSTextAlignmentCenter;
        exp.numberOfLines = 0;
        [exp sizeToFit];
        exp.frame = CGRectMake(pad, y, W - pad*2, exp.frame.size.height);
        [sv addSubview:exp];
        y += exp.frame.size.height + 14;
    }

    // 输入框
    _input = [[UITextField alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 52)];
    _input.font = [UIFont systemFontOfSize:16];
    _input.textColor = _textCol;
    _input.backgroundColor = _boxCol;
    _input.layer.cornerRadius = 12;
    _input.layer.borderWidth = 1;
    _input.layer.borderColor = (_dark ? [UIColor colorWithWhite:1 alpha:0.18]
                                      : [UIColor colorWithWhite:0 alpha:0.12]).CGColor;
    _input.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 52)];
    _input.leftViewMode = UITextFieldViewModeAlways;
    _input.clearButtonMode = UITextFieldViewModeWhileEditing;
    _input.autocorrectionType = UITextAutocorrectionTypeNo;
    _input.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    _input.keyboardType = UIKeyboardTypeASCIICapable;
    _input.delegate = self;
    _input.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"输入卡密"
            attributes:@{NSForegroundColorAttributeName: _subCol}];
    _input.returnKeyType = UIReturnKeyGo;
    [sv addSubview:_input];
    y += 66;

    // 提示
    _tip = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 20)];
    _tip.font = [UIFont systemFontOfSize:12.5];
    _tip.textAlignment = NSTextAlignmentCenter;
    [sv addSubview:_tip];
    y += 30;

    // ---- 按钮（顺序/方向/间距/高度 全部后台可配）----
    {
        CGFloat bh = cfg.buttonHeight > 0 ? cfg.buttonHeight : 52;
        CGFloat gap = cfg.buttonSpacing >= 0 ? cfg.buttonSpacing : 10;
        BOOL freeMode = [cfg.buttonLayout isEqualToString:@"free"];

        // ===== 自由布局：按 x/y 比例绝对定位 =====
        if (freeMode) {
            CGFloat Wf = W, Hf = H;
            CGFloat bw = Wf * (cfg.buttonWidthRatio > 0 ? cfg.buttonWidthRatio : 0.86);
            NSDictionary *posMap = [self parsePositions:cfg.buttonPositions];
            NSDictionary *btnConf = @{
                @"paste":    @{@"t": cfg.pasteBtn ?: @"粘贴卡密",  @"bg": _boxCol,  @"fg": _textCol},
                @"activate": @{@"t": cfg.activateBtn ?: @"激活并进入", @"bg": _accent, @"fg": [UIColor whiteColor]},
                @"trial":    @{@"t": [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"免费试用 1 小时"), @"bg": _boxCol, @"fg": _accent},
                @"cancel":   @{@"t": cfg.cancelBtn ?: @"取消", @"bg": [UIColor clearColor], @"fg": _subCol},
            };
            NSArray *order = @[@"paste", @"activate", @"trial", @"cancel"];
            for (NSString *k in order) {
                // 显隐判断
                if ([k isEqualToString:@"paste"] && !cfg.pasteEnabled) continue;
                if ([k isEqualToString:@"trial"] && !cfg.trialEnabled) continue;
                if ([k isEqualToString:@"cancel"] && !cfg.cancelEnabled) continue;

                NSDictionary *conf = btnConf[k];
                CGPoint p = [self pointFor:k inMap:posMap defaultY:0.6];
                CGFloat cx = p.x * Wf;
                CGFloat cy = p.y * Hf;
                CGFloat bh2 = cfg.buttonHeight > 0 ? cfg.buttonHeight : 52;

                UIButton *b = [self makeButton:conf[@"t"] y:0 bg:conf[@"bg"] fg:conf[@"fg"] W:W pad:0];
                b.frame = CGRectMake(cx - bw/2, cy - bh2/2, bw, bh2);
                b.autoresizingMask = UIViewAutoresizingNone;
                if ([k isEqualToString:@"activate"]) b.titleLabel.font = [UIFont boldSystemFontOfSize:17];
                [self bindAction:b key:k];
                [self.view addSubview:b];   // 直接加到 view，不受 scroll 影响
            }
            sv.contentSize = CGSizeMake(W, H);
        } else {

        BOOL horizontal = [cfg.buttonLayout isEqualToString:@"horizontal"];

        // 解析顺序
        NSArray *order = [cfg.buttonOrder componentsSeparatedByString:@","];
        if (order.count == 0) order = @[@"paste", @"activate", @"trial", @"cancel"];

        // 构建按钮列表（按顺序 + 显隐过滤）
        NSMutableArray *items = [NSMutableArray array];
        for (NSString *raw in order) {
            NSString *key = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([key isEqualToString:@"paste"] && cfg.pasteEnabled) {
                [items addObject:@{@"k": @"paste", @"t": cfg.pasteBtn ?: @"粘贴卡密",
                                   @"bg": _boxCol, @"fg": _textCol, @"bold": @NO}];
            } else if ([key isEqualToString:@"activate"]) {
                [items addObject:@{@"k": @"activate", @"t": cfg.activateBtn ?: @"激活并进入",
                                   @"bg": _accent, @"fg": [UIColor whiteColor], @"bold": @YES}];
            } else if ([key isEqualToString:@"trial"] && cfg.trialEnabled) {
                NSString *tt = [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"免费试用 1 小时");
                [items addObject:@{@"k": @"trial", @"t": tt,
                                   @"bg": _boxCol, @"fg": _accent, @"bold": @NO}];
            } else if ([key isEqualToString:@"cancel"] && cfg.cancelEnabled) {
                [items addObject:@{@"k": @"cancel", @"t": cfg.cancelBtn ?: @"取消",
                                   @"bg": [UIColor clearColor], @"fg": _subCol, @"bold": @NO}];
            }
        }

        if (horizontal && items.count > 1) {
            // 横排：等分宽度
            CGFloat totalGap = gap * (items.count - 1);
            CGFloat bw = (W - pad*2 - totalGap) / items.count;
            CGFloat x = pad;
            for (NSDictionary *it in items) {
                UIButton *b = [self makeButton:it[@"t"] y:y bg:it[@"bg"] fg:it[@"fg"] W:W pad:pad];
                b.frame = CGRectMake(x, y, bw, bh);
                b.autoresizingMask = UIViewAutoresizingNone;
                if ([it[@"bold"] boolValue]) b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
                else b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
                [self bindAction:b key:it[@"k"]];
                [sv addSubview:b];
                x += bw + gap;
            }
            y += bh + gap;
        } else {
            // 竖排
            for (NSDictionary *it in items) {
                UIButton *b = [self makeButton:it[@"t"] y:y bg:it[@"bg"] fg:it[@"fg"] W:W pad:pad];
                b.frame = CGRectMake(pad, y, W - pad*2, bh);
                if ([it[@"bold"] boolValue]) b.titleLabel.font = [UIFont boldSystemFontOfSize:17];
                [self bindAction:b key:it[@"k"]];
                [sv addSubview:b];
                y += bh + gap;
            }
        }
    }

        } // end else (vertical/horizontal)

    sv.contentSize = CGSizeMake(W, y + 40);
}

- (UIButton *)makeButton:(NSString *)title y:(CGFloat)y bg:(UIColor *)bg fg:(UIColor *)fg
                       W:(CGFloat)W pad:(CGFloat)pad {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(pad, y, W - pad*2, 52);
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:fg forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    b.backgroundColor = bg;
    b.layer.cornerRadius = 12;
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return b;
}

// 解析 "paste:0.5,0.60;activate:0.5,0.70" → @{@"paste": @"0.5,0.60", ...}
- (NSDictionary *)parsePositions:(NSString *)raw {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    if (!raw.length) return m;
    NSArray *parts = [raw componentsSeparatedByString:@";"];
    for (NSString *p in parts) {
        NSArray *kv = [p componentsSeparatedByString:@":"];
        if (kv.count == 2) {
            NSString *k = [kv[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSString *v = [kv[1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (k.length && v.length) m[k] = v;
        }
    }
    return m;
}

- (CGPoint)pointFor:(NSString *)key inMap:(NSDictionary *)map defaultY:(CGFloat)dy {
    NSString *v = map[key];
    if (!v) {
        // 默认纵向排列
        NSArray *order = @[@"paste", @"activate", @"trial", @"cancel"];
        NSUInteger i = [order indexOfObject:key];
        if (i == NSNotFound) i = 0;
        return CGPointMake(0.5, dy + i * 0.10);
    }
    NSArray *xy = [v componentsSeparatedByString:@","];
    if (xy.count != 2) return CGPointMake(0.5, dy);
    CGFloat x = [xy[0] doubleValue];
    CGFloat y = [xy[1] doubleValue];
    x = MAX(0.0, MIN(1.0, x));
    y = MAX(0.0, MIN(1.0, y));
    return CGPointMake(x, y);
}

- (void)bindAction:(UIButton *)btn key:(NSString *)key {
    SEL sel = NULL;
    if ([key isEqualToString:@"paste"])         sel = @selector(onPaste);
    else if ([key isEqualToString:@"activate"])   sel = @selector(onActivate);
    else if ([key isEqualToString:@"trial"])      sel = @selector(onTrial);
    else if ([key isEqualToString:@"cancel"])     sel = @selector(onCancel);
    if (sel) [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
}

- (void)onPaste {
    NSString *s = [UIPasteboard generalPasteboard].string ?: @"";
    NSString *clean = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _input.text = clean;
    _tip.text = @"已粘贴";
    _tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.45 alpha:1];
}

- (void)onActivate {
    NSString *key = [_input.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!key.length) {
        _tip.text = @"卡密不能为空";
        _tip.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        return;
    }
    _tip.text = @"验证中…";
    _tip.textColor = _subCol;

    __weak typeof(self) weakSelf = self;
    [[KamiHeartbeat shared] activateWithCardKey:key completion:^(BOOL ok, NSString *msg) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (ok) {
            KamiResetPresenting();
            [self dismissViewControllerAnimated:YES completion:nil];
        } else {
            self->_tip.text = msg ?: @"激活失败";
            self->_tip.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        }
    }];
}

- (void)onTrial {
    _tip.text = @"申请试用中…";
    _tip.textColor = _subCol;

    __weak typeof(self) weakSelf = self;
    [[KamiHeartbeat shared] trialWithCompletion:^(BOOL ok, NSString *msg) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (ok) {
            KamiResetPresenting();
            [self dismissViewControllerAnimated:YES completion:nil];
        } else {
            self->_tip.text = msg ?: @"试用失败";
            self->_tip.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        }
    }];
}

- (void)onCancel {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    if (cfg.exitOnCancel) {
        NSLog(@"[Kami] cancel -> exit");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ exit(0); });
    } else {
        KamiResetPresenting();
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [self onActivate];
    return YES;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self.view endEditing:YES];
}

@end

#pragma mark -

@implementation KamiLicenseUI

+ (void)presentIfNeeded {
    KamiHeartbeat *hb = [KamiHeartbeat shared];
    if (hb.status == KamiStatusActive) return;
    if (hb.status == KamiStatusActivating) return;

    // 防止重复弹窗
    if (gPresenting) {
        NSLog(@"[Kami] verify UI already presenting, skip");
        return;
    }
    gPresenting = YES;

    [[KamiUIConfig shared] refreshFromServer:hb.serverBase];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self showVerifyUI];
    });
}

+ (void)showVerifyUI {
    UIWindow *win = [self keyWindow];
    if (!win || !win.rootViewController) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self showVerifyUI]; });
        return;
    }

    KamiLicenseVC *vc = [[KamiLicenseVC alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;

    UIViewController *top = win.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;

    NSLog(@"[Kami] presenting verify UI");
    [top presentViewController:vc animated:NO completion:^{
        // 弹窗展示后不重置，等用户操作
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
        for (UIWindow *w in ws) { if (w.isKeyWindow) { win = w; break; } }
        if (!win && ws.count > 0) win = ws.firstObject;
    }
    return win;
}

@end

void KamiLicensePresent(void) {
    [KamiLicenseUI presentIfNeeded];
}

