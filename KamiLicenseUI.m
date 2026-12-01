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

    // 模板：blue（深蓝）/ pink（粉色）/ white（白色）/ dark（暗黑）
    NSString *tpl = cfg.template.length ? cfg.template : @"blue";
    BOOL tplLight = [tpl isEqualToString:@"white"] || [tpl isEqualToString:@"light"];
    _dark    = !tplLight;
    UIColor *tplAccent = _accent;
    if ([tpl isEqualToString:@"blue"]) {
        tplAccent = [UIColor colorWithRed:0.15 green:0.47 blue:0.95 alpha:1.0];
    } else if ([tpl isEqualToString:@"pink"]) {
        tplAccent = [UIColor colorWithRed:0.93 green:0.35 blue:0.55 alpha:1.0];
    } else if (tplLight) {
        tplAccent = [UIColor colorWithRed:0.15 green:0.47 blue:0.95 alpha:1.0];
    }
    _accent  = KamiColor(cfg.accentColor, tplAccent);
    _textCol = _dark ? [UIColor whiteColor] : [UIColor blackColor];
    _subCol  = _dark ? [UIColor colorWithWhite:0.72 alpha:1.0] : [UIColor colorWithWhite:0.35 alpha:1.0];
    _boxCol  = _dark ? [UIColor colorWithWhite:0.18 alpha:0.85] : [UIColor colorWithWhite:0.96 alpha:0.9];

    if ([tpl isEqualToString:@"pink"]) {
        self.view.backgroundColor = _dark
            ? [UIColor colorWithRed:0.13 green:0.06 blue:0.10 alpha:1.0]
            : [UIColor colorWithRed:1.0 green:0.97 blue:0.98 alpha:1.0];
    } else if ([tpl isEqualToString:@"blue"]) {
        self.view.backgroundColor = _dark
            ? [UIColor colorWithRed:0.05 green:0.09 blue:0.20 alpha:1.0]
            : [UIColor whiteColor];
    } else {
        self.view.backgroundColor = _dark
            ? [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:1.0]
            : [UIColor whiteColor];
    }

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

        NSMutableDictionary *btnConf = [@{
            @"paste":    @{@"t": cfg.pasteBtn ?: @"粘贴卡密", @"bg": _boxCol, @"fg": _textCol},
            @"activate": @{@"t": cfg.activateBtn ?: @"激活并进入", @"bg": _accent, @"fg": [UIColor whiteColor]},
            @"trial":    @{@"t": [hb isTrialUsed] ? @"已试用过" : (cfg.trialBtn ?: @"免费试用 1 小时"),
                           @"bg": _boxCol, @"fg": _accent},
            @"cancel":   @{@"t": cfg.cancelBtn ?: @"取消", @"bg": [UIColor clearColor], @"fg": _subCol},
            @"qq":       @{@"t": cfg.qqBtn ?: @"联系客服QQ", @"bg": _boxCol, @"fg": _accent},
            @"wx":       @{@"t": cfg.wxBtn ?: @"联系客服微信", @"bg": _boxCol, @"fg": _accent},
        } mutableCopy];

        // 后台配置的自定义按钮：custom_0 / custom_1 ...
        NSMutableArray *customKeys = [NSMutableArray array];
        NSArray *cbList = cfg.customButtons ?: @[];
        for (NSUInteger i = 0; i < cbList.count; i++) {
            id item = cbList[i];
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *cb = (NSDictionary *)item;
            NSString *txt = cb[@"text"];
            if (![txt isKindOfClass:[NSString class]] || txt.length == 0) continue;
            NSString *ck = [NSString stringWithFormat:@"custom_%lu", (unsigned long)i];
            btnConf[ck] = @{@"t": txt, @"bg": _boxCol, @"fg": _accent};
            [customKeys addObject:ck];
        }

        if (freeMode) {
            NSDictionary *posMap = [self parsePositions:cfg.buttonPositions];
            CGFloat bw = W * (cfg.buttonWidthRatio > 0 ? cfg.buttonWidthRatio : 0.86);
            NSMutableArray *freeKeys = [@[@"paste", @"activate", @"trial", @"cancel", @"qq", @"wx"] mutableCopy];
            [freeKeys addObjectsFromArray:customKeys];
            for (NSString *k in freeKeys) {
                if ([k isEqualToString:@"paste"] && !cfg.pasteEnabled) continue;
                if ([k isEqualToString:@"qq"] && !cfg.qqEnabled) continue;
                if ([k isEqualToString:@"wx"] && !cfg.wxEnabled) continue;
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
                if ([key isEqualToString:@"qq"] && !cfg.qqEnabled) continue;
                if ([key isEqualToString:@"wx"] && !cfg.wxEnabled) continue;
                if (btnConf[key]) [items addObject:key];
            }
            // 自定义按钮追加到末尾（后台 buttonOrder 不指定时）
            for (NSString *ck in customKeys) {
                if (![items containsObject:ck]) [items addObject:ck];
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

    // ---- 广告图 + 链接 ----
    if (cfg.adImageUrl.length) {
        UIImageView *ad = [[UIImageView alloc] initWithFrame:CGRectMake(pad, y + 8, W - pad*2, 90)];
        ad.contentMode = UIViewContentModeScaleAspectFill;
        ad.clipsToBounds = YES;
        ad.layer.cornerRadius = 12;
        ad.userInteractionEnabled = YES;
        ad.autoresizingMask = UIViewAutoresizingNone;
        [sv addSubview:ad];
        [self loadImage:cfg.adImageUrl into:ad];

        if (cfg.adLink.length) {
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onAdTap)];
            [ad addGestureRecognizer:tap];
        }
        y += 100;
    }

    sv.contentSize = CGSizeMake(W, y + 40);

    // ---- 强制更新弹窗（后台「版本更新」开启强制时）----
    if (cfg.versionForce && cfg.versionUrl.length) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self showForceUpdate];
        });
    }
}

#pragma mark - 图片加载

- (void)loadImage:(NSString *)urlStr into:(UIImageView *)iv {
    if ([urlStr hasPrefix:@"data:image"]) {
        NSRange r = [urlStr rangeOfString:@"base64,"];
        if (r.location == NSNotFound) return;
        NSString *b64 = [urlStr substringFromIndex:r.location + r.length];
        NSData *d = [[NSData alloc] initWithBase64EncodedString:b64
                                                         options:NSDataBase64DecodingIgnoreUnknownCharacters];
        if (d) iv.image = [UIImage imageWithData:d];
        return;
    }
    NSURL *u = [NSURL URLWithString:urlStr];
    if (!u) return;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSData *d = [NSData dataWithContentsOfURL:u];
        if (!d) return;
        UIImage *img = [UIImage imageWithData:d];
        if (!img) return;
        dispatch_async(dispatch_get_main_queue(), ^{ iv.image = img; });
    });
}

- (void)onAdTap {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    if (!cfg.adLink.length) return;
    NSURL *u = [NSURL URLWithString:cfg.adLink];
    if (!u) return;
    if ([[UIApplication sharedApplication] canOpenURL:u])
        [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
}

#pragma mark - 强制更新

- (void)showForceUpdate {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"发现新版本"
                                                                message:(cfg.versionNote.length ? cfg.versionNote : [NSString stringWithFormat:@"当前版本 %@，请更新后再使用", cfg.versionCurrent])
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"立即更新" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSURL *u = [NSURL URLWithString:cfg.versionUrl];
        if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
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
        NSArray *order = @[@"paste", @"activate", @"trial", @"qq", @"wx", @"cancel"];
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
    // 自定义按钮：custom_N，直接按后台配置的 URL 跳转
    if ([key hasPrefix:@"custom_"]) {
        NSUInteger idx = [[key substringFromIndex:7] integerValue];
        NSArray *list = [KamiUIConfig shared].customButtons ?: @[];
        if (idx < list.count) {
            NSString *tapKey = [NSString stringWithFormat:@"tap_%lu", (unsigned long)idx];
            btn.accessibilityIdentifier = tapKey;
            [btn addTarget:self action:@selector(onCustomButton:) forControlEvents:UIControlEventTouchUpInside];
        }
        return;
    }

    SEL sel = NULL;
    if ([key isEqualToString:@"paste"])         sel = @selector(onPaste);
    else if ([key isEqualToString:@"activate"]) sel = @selector(onActivate);
    else if ([key isEqualToString:@"trial"])    sel = @selector(onTrial);
    else if ([key isEqualToString:@"cancel"])   sel = @selector(onCancel);
    else if ([key isEqualToString:@"qq"])       sel = @selector(onContactQQ);
    else if ([key isEqualToString:@"wx"])       sel = @selector(onContactWX);
    if (sel) [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
}

#pragma mark - 自定义按钮点击

- (void)onCustomButton:(UIButton *)sender {
    NSString *ident = sender.accessibilityIdentifier ?: @"";
    if (![ident hasPrefix:@"tap_"]) return;
    NSUInteger idx = [[ident substringFromIndex:4] integerValue];

    NSArray *list = [KamiUIConfig shared].customButtons ?: @[];
    if (idx >= list.count) return;
    NSDictionary *item = list[idx];
    if (![item isKindOfClass:[NSDictionary class]]) return;

    NSString *urlStr = item[@"url"];
    NSString *title  = item[@"text"];

    // 没配 URL：提示并复制文字
    if (![urlStr isKindOfClass:[NSString class]] || urlStr.length == 0) {
        _tip.text = [NSString stringWithFormat:@"%@（未配置链接）", title ?: @""];
        _tip.textColor = _subCol;
        return;
    }

    NSURL *url = [NSURL URLWithString:urlStr];

    // http / https 用系统浏览器打开
    if (url && ([url.scheme.lowercaseString isEqualToString:@"http"] ||
                [url.scheme.lowercaseString isEqualToString:@"https"])) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        return;
    }

    // 自定义 scheme（mqq:// weixin:// 等）：能打开就打开，不能就把文字复制走
    if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    } else {
        if ([title isKindOfClass:[NSString class]] && title.length) {
            [UIPasteboard generalPasteboard].string = title;
        }
        _tip.text = [NSString stringWithFormat:@"已在后台配置（需外部App打开）：%@", title ?: @""];
        _tip.textColor = _subCol;
    }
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

#pragma mark - 联系客服

- (void)onContactQQ {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    NSString *uin = cfg.qqNumber ?: @"";

    if (uin.length == 0) {
        _tip.text = @"未配置客服QQ";
        _tip.textColor = _subCol;
        return;
    }

    // 复制到剪贴板
    [UIPasteboard generalPasteboard].string = uin;

    // 尝试直接打开 QQ 聊天
    NSString *addUrl = [NSString stringWithFormat:@"mqqapi://card/show_pslcard?src_type=internal&version=1&uin=%@&card_type=person&source=sharecard", uin];
    NSURL *url = [NSURL URLWithString:addUrl];

    if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL ok) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_tip.text = ok ? [NSString stringWithFormat:@"已打开QQ · QQ号 %@ 已复制", uin]
                                     : [NSString stringWithFormat:@"QQ号 %@ 已复制", uin];
                self->_tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.45 alpha:1];
            });
        }];
    } else {
        // 没装 QQ，尝试打开 App Store 或提示
        NSURL *qq = [NSURL URLWithString:@"mqq://"];
        if (qq && [[UIApplication sharedApplication] canOpenURL:qq]) {
            [[UIApplication sharedApplication] openURL:qq options:@{} completionHandler:nil];
        }
        _tip.text = [NSString stringWithFormat:@"QQ号 %@ 已复制，请打开QQ搜索添加", uin];
        _tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.45 alpha:1];
    }
}

- (void)onContactWX {
    KamiUIConfig *cfg = [KamiUIConfig shared];
    NSString *wx = cfg.wxNumber ?: @"";

    if (wx.length == 0) {
        _tip.text = @"未配置客服微信";
        _tip.textColor = _subCol;
        return;
    }

    // 复制到剪贴板
    [UIPasteboard generalPasteboard].string = wx;

    // 打开微信
    NSURL *url = [NSURL URLWithString:@"weixin://"];
    if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL ok) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_tip.text = [NSString stringWithFormat:@"微信号 %@ 已复制，微信搜索添加", wx];
                self->_tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.45 alpha:1];
            });
        }];
    } else {
        _tip.text = [NSString stringWithFormat:@"微信号 %@ 已复制，请打开微信搜索添加", wx];
        _tip.textColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.45 alpha:1];
    }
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

    // 先拉配置，拉完（成功或失败）再弹窗，保证显示的是后台最新内容
    __block BOOL shown = NO;
    void (^showOnce)(void) = ^{
        if (shown) return;
        shown = YES;
        [self showVerifyUI];
    };

    [[KamiUIConfig shared] refreshFromServer:hb.serverBase completion:^{
        showOnce();
    }];

    // 兜底：最多等 4 秒，网络太慢也先弹出来（用本地缓存）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        showOnce();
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
