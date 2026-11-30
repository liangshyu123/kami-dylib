//
//  KamiLicenseUI.m
//  卡密验证界面 —— 通用版：任何 App 都能弹（不依赖宿主 Window）
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>

// 弹窗状态（全局）
static BOOL gPresenting = NO;
static UIWindow *gOverlayWindow = nil;

void KamiResetPresenting(void) {
    gPresenting = NO;
    if (gOverlayWindow) {
        dispatch_async(dispatch_get_main_queue(), ^{
            gOverlayWindow.hidden = YES;
            gOverlayWindow.rootViewController = nil;
            gOverlayWindow = nil;
        });
    }
}

@interface KamiLicenseUI : NSObject
+ (void)presentIfNeeded;
+ (void)showVerifyUI;
+ (void)showInOwnWindow;
+ (UIWindowScene *)activeWindowScene;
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
    NSScanner *sc = [NSScanner scannerWithString:h];
    unsigned int val = 0;
    if (![sc scanHexInt:&val]) return fallback;
    return [UIColor colorWithRed:((val >> 16) & 0xFF) / 255.0
                           green:((val >> 8) & 0xFF) / 255.0
                            blue:(val & 0xFF) / 255.0
                           alpha:1.0];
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

    // ---- 封面图：全屏背景 ----
    if (cfg.coverUrl.length) {
        _bg = [[UIImageView alloc] initWithFrame:self.view.bounds];
        _bg.contentMode = UIViewContentModeScaleAspectFill;
        _bg.clipsToBounds = YES;
        _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:_bg];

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
                    dispatch_async(dispatch_get_main_queue(), ^{ self->_bg.image = img; });
                });
            }
        }

        _overlay = [[UIView alloc] initWithFrame:self.view.bounds];
        _overlay.backgroundColor = _dark ? [UIColor colorWithWhite:0 alpha:0.62]
                                         : [UIColor colorWithWhite:1 alpha:0.72];
        _overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:_overlay];
    }

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.backgroundColor = [UIColor clearColor];
    [self.view addSubview:sv];

    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat pad = 26;
    CGFloat contentH = 520;
    CGFloat y = cfg.coverUrl.length ? MAX(70, (H - contentH) / 2.0) : 90;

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

    // 到期时间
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
    _input.returnKeyType = UIReturnKeyGo;
    _input.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"输入卡密"
            attributes:@{NSForegroundColorAttributeName: _subCol}];
    [sv addSubview:_input];
    y += 66;

    // 提示
    _tip = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - pad*2, 20)];
    _tip.font = [UIFont systemFontOfSize:12.5];
    _tip.textAlignment = NSTextAlignmentCenter;
    [sv addSubview:_tip];
    y += 30;

    // 按钮
    {
        CGFloat bh = cfg.buttonHeight > 0 ? cfg.buttonHeight : 52;
        CGFloat gap = cfg.buttonSpacing >= 0 ? cfg.buttonSpacing : 10;
        BOOL freeMode = ![cfg.buttonLayout isEqualToString:@"vertical"] &&
                        ![cfg.buttonLayout isEqualToString:@"horizontal"];

        NSDictionary *btnConf = @{
            @"paste":    @{@"t": cfg.pasteBtn ?: @"粘贴卡密", @"bg": _boxCol, @"fg": _textCol},
            @"activate": @{@"t": cfg.activateBtn ?: @"激活并进入", @"bg": _accent, @"fg": [UIColor whiteColor]},
            @"trial":    @{@"t": [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"免费试用 1 小时"),
                           @"bg": _boxCol, @"fg": _accent},
            @"cancel":   @{@"t": cfg.cancelBtn ?: @"取消", @"bg": [UIColor clearColor], @"fg": _subCol},
        };

        if (freeMode) {
            NSDictionary *posMap = [self parsePositions:cfg.buttonPositions];
            CGFloat bw = W * (cfg.buttonWidthRatio > 0 ? cfg.buttonWidthRatio : 0.86);
            for (NSString *k in @[@"paste", @"activate", @"trial", @"cancel"]) {
                if ([k isEqualToString:@"paste"] && !cfg.pasteEnabled) continue;
                if ([k isEqualToString:@"trial"] && !cfg.trialEnabled) continue;
                if ([k isEqualToString:@"cancel"] && !cfg.cancelEnabled) continue;

                NSDictionary *cf = btnConf[k];
                CGPoint p = [self pointFor:k inMap:posMap defaultY:0.6];
                UIButton *b = [self makeButton:cf[@"t"] y:0 bg:cf[@"bg"] fg:cf[@"fg"] W:W pad:0];
                b.frame = CGRectMake(p.x * W - bw/2, p.y * H - bh/2, bw, bh);
                b.autoresizingMask = UIViewAutoresizingNone;
                if ([k isEqualToString:@"activate"]) b.titleLabel.font = [UIFont boldSystemFontOfSize:17];
                [self bindAction:b key:k];
                [sv addSubview:b];
            }
        } else {
            BOOL horizontal = [cfg.buttonLayout isEqualToString:@"horizontal"];
            NSArray *order = [cfg.buttonOrder componentsSeparatedByString:@","];
            NSMutableArray *items = [NSMutableArray array];
            for (NSString *raw in order) {
                NSString *key = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if ([key isEqualToString:@"paste"] && !cfg.pasteEnabled) continue;
                if ([key isEqualToString:@"trial"] && !cfg.trialEnabled) continue;
                if ([key isEqualToString:@"cancel"] && !cfg.cancelEnabled) continue;
                if (btnConf[key]) [items addObject:key];
            }
            if (horizontal && items.count > 1) {
                CGFloat totalGap = gap * (items.count - 1);
                CGFloat bw = (W - pad*2 - totalGap) / items.count;
                CGFloat x = pad;
                for (NSString *k in items) {
                    NSDictionary *cf = btnConf[k];
                    UIButton *b = [self makeButton:cf[@"t"] y:y bg:cf[@"bg"] fg:cf[@"fg"] W:W pad:pad];
                    b.frame = CGRectMake(x, y, bw, bh);
                    b.autoresizingMask = UIViewAutoresizingNone;
                    [self bindAction:b key:k];
                    [sv addSubview:b];
                    x += bw + gap;
                }
                y += bh + gap;
            } else {
                for (NSString *k in items) {
                    NSDictionary *cf = btnConf[k];
                    UIButton *b = [self makeButton:cf[@"t"] y:y bg:cf[@"bg"] fg:cf[@"fg"] W:W pad:pad];
                    b.frame = CGRectMake(pad, y, W - pad*2, bh);
                    if ([k isEqualToString:@"activate"]) b.titleLabel.font = [UIFont boldSystemFontOfSize:17];
                    [self bindAction:b key:k];
                    [sv addSubview:b];
                    y += bh + gap;
                }
            }
        }
    }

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

- (NSDictionary *)parsePositions:(NSString *)raw {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    if (!raw.length) return m;
    for (NSString *p in [raw componentsSeparatedByString:@";"]) {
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
        NSArray *order = @[@"paste", @"activate", @"trial", @"cancel"];
        NSUInteger i = [order indexOfObject:key];
        if (i == NSNotFound) i = 0;
        return CGPointMake(0.5, dy + i * 0.10);
    }
    NSArray *xy = [v componentsSeparatedByString:@","];
    if (xy.count != 2) return CGPointMake(0.5, dy);
    return CGPointMake(MAX(0, MIN(1, [xy[0] doubleValue])),
                       MAX(0, MIN(1, [xy[1] doubleValue])));
}

- (void)bindAction:(UIButton *)btn key:(NSString *)key {
    SEL sel = NULL;
    if ([key isEqualToString:@"paste"])         sel = @selector(onPaste);
    else if ([key isEqualToString:@"activate"]) sel = @selector(onActivate);
    else if ([key isEqualToString:@"trial"])    sel = @selector(onTrial);
    else if ([key isEqualToString:@"cancel"])   sel = @selector(onCancel);
    if (sel) [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
}

- (void)onPaste {
    NSString *s = [UIPasteboard generalPasteboard].string ?: @"";
    _input.text = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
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

    __weak typeof(self) ws = self;
    [[KamiHeartbeat shared] activateWithCardKey:key completion:^(BOOL ok, NSString *msg) {
        __strong typeof(ws) self2 = ws;
        if (!self2) return;
        if (ok) {
            KamiResetPresenting();
            [self2 dismissViewControllerAnimated:YES completion:nil];
        } else {
            self2->_tip.text = msg ?: @"激活失败";
            self2->_tip.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        }
    }];
}

- (void)onTrial {
    _tip.text = @"申请试用中…";
    _tip.textColor = _subCol;

    __weak typeof(self) ws = self;
    [[KamiHeartbeat shared] trialWithCompletion:^(BOOL ok, NSString *msg) {
        __strong typeof(ws) self2 = ws;
        if (!self2) return;
        if (ok) {
            KamiResetPresenting();
            [self2 dismissViewControllerAnimated:YES completion:nil];
        } else {
            self2->_tip.text = msg ?: @"试用失败";
            self2->_tip.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        }
    }];
}

- (void)onCancel {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    if (cfg.exitOnCancel) {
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
    if (gPresenting) return;
    gPresenting = YES;

    [[KamiUIConfig shared] refreshFromServer:hb.serverBase];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self showVerifyUI];
    });
}

+ (void)showVerifyUI {
    // 一律用自建 UIWindow —— 这样不依赖宿主 App 的 VC 结构，任何 App 都能弹
    [self showInOwnWindow];
}

+ (void)showInOwnWindow {
    UIWindowScene *scene = [self activeWindowScene];

    KamiLicenseVC *vc = [[KamiLicenseVC alloc] init];

    UIWindow *w = nil;
    if (@available(iOS 13.0, *)) {
        if (scene) {
            w = [[UIWindow alloc] initWithWindowScene:scene];
        }
    }
    if (!w) {
        w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }

    w.frame = [UIScreen mainScreen].bounds;
    w.windowLevel = UIWindowLevelAlert + 5;   // 盖过一切
    w.backgroundColor = [UIColor blackColor];
    w.rootViewController = vc;
    w.hidden = NO;
    [w makeKeyAndVisible];

    gOverlayWindow = w;

    NSLog(@"[Kami] ✅ verify UI shown in own window (scene=%@)",
          scene ? NSStringFromClass([scene class]) : @"nil");
}

+ (UIWindowScene *)activeWindowScene {
    if (@available(iOS 13.0, *)) {
        UIWindowScene *fallback = nil;
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)sc;
            if (ws.activationState == UISceneActivationStateForegroundActive) return ws;
            if (!fallback) fallback = ws;
        }
        return fallback;
    }
    return nil;
}

@end

void KamiLicensePresent(void) {
    [KamiLicenseUI presentIfNeeded];
}
