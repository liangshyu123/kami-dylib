//
//  KamiUIConfig.m
//

#import "KamiUIConfig.h"

@interface KamiUIConfig ()
- (void)setString:(id)val forKey:(NSString *)key;
- (void)loadCache;
- (void)persist;
@end

@implementation KamiUIConfig

+ (instancetype)shared {
    static KamiUIConfig *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[KamiUIConfig alloc] init]; });
    return s;
}

- (instancetype)init {
    if (self = [super init]) {
        _title          = @"请输入卡密激活";
        _subtitle       = @"请粘贴或输入你的卡密";
        _notice         = @"";
        _contact        = @"";
        _coverUrl       = @"";
        _coverFullScreen= NO;
        _coverHeight    = 200;
        _pasteBtn       = @"粘贴卡密";
        _trialBtn       = @"免费试用 1 小时";
        _activateBtn    = @"激活并进入";
        _cancelBtn      = @"取消";
        _qqBtn          = @"联系客服QQ";
        _wxBtn          = @"联系客服微信";
        _qqNumber       = @"";
        _wxNumber       = @"";
        _trialEnabled   = YES;
        _pasteEnabled   = YES;
        _cancelEnabled  = YES;
        _customButtons  = @[];
        _versionCurrent = @"";
        _versionUrl     = @"";
        _versionNote    = @"";
        _versionForce   = NO;
        _iconUrl        = @"";
        _adImageUrl     = @"";
        _adLink         = @"";
        _qqEnabled      = YES;
        _wxEnabled      = YES;
        _buttonLayout   = @"vertical";
        _buttonOrder    = @"paste,activate,trial,cancel";
        _buttonSpacing  = 10;
        _buttonHeight   = 52;
        _contentTopRatio = -1;
        _buttonPositions = @"paste:0.5,0.60;activate:0.5,0.70;trial:0.5,0.80;cancel:0.5,0.90";
        _buttonWidthRatio = 0.86;
        _accentColor    = @"#2563eb";
        _theme          = @"dark";
        _template       = @"blue";
        _exitOnCancel       = YES;
        _exitOnHeartbeatFail= YES;
        _showExpire         = YES;
        [self loadCache];
    }
    return self;
}

- (void)setString:(id)val forKey:(NSString *)key {
    if (![val isKindOfClass:[NSString class]]) return;
    NSString *str = (NSString *)val;
    if (str.length == 0 && ![key isEqualToString:@"notice"] && ![key isEqualToString:@"contact"]) return;

    if ([key isEqualToString:@"title"])            _title = [str copy];
    else if ([key isEqualToString:@"subtitle"])    _subtitle = [str copy];
    else if ([key isEqualToString:@"notice"])      _notice = [str copy];
    else if ([key isEqualToString:@"contact"])     _contact = [str copy];
    else if ([key isEqualToString:@"coverUrl"])    _coverUrl = [str copy];
    else if ([key isEqualToString:@"pasteBtn"])    _pasteBtn = [str copy];
    else if ([key isEqualToString:@"trialBtn"])    _trialBtn = [str copy];
    else if ([key isEqualToString:@"activateBtn"]) _activateBtn = [str copy];
    else if ([key isEqualToString:@"cancelBtn"])   _cancelBtn = [str copy];
    else if ([key isEqualToString:@"qqBtn"])       _qqBtn = [str copy];
    else if ([key isEqualToString:@"wxBtn"])       _wxBtn = [str copy];
    else if ([key isEqualToString:@"qqNumber"])    _qqNumber = [str copy];
    else if ([key isEqualToString:@"wxNumber"])    _wxNumber = [str copy];
    else if ([key isEqualToString:@"accentColor"]) _accentColor = [str copy];
    else if ([key isEqualToString:@"theme"])       _theme = [str copy];
    else if ([key isEqualToString:@"template"])    _template = [str copy];
    else if ([key isEqualToString:@"buttonLayout"]) _buttonLayout = [str copy];
    else if ([key isEqualToString:@"buttonOrder"])  _buttonOrder = [str copy];
    else if ([key isEqualToString:@"buttonPositions"]) _buttonPositions = [str copy];
}

- (void)refreshFromServer:(NSString *)serverBase {
    [self refreshFromServer:serverBase completion:nil];
}

- (void)refreshFromServer:(NSString *)serverBase completion:(void (^)(void))completion {
    if (!serverBase.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), completion);
        return;
    }

    NSString *urlStr = [NSString stringWithFormat:@"%@/card/x/ui", serverBase];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:8.0];
    req.HTTPMethod = @"GET";
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];

    __weak typeof(self) weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:
      ^(NSData *data, NSURLResponse *resp, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (error || !data.length) {
            NSLog(@"[Kami] ui config fetch failed: %@", error);
            if (completion) dispatch_async(dispatch_get_main_queue(), completion);
            return;
        }

        NSDictionary *json = nil;
        @try {
            id o = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([o isKindOfClass:[NSDictionary class]]) json = o;
        } @catch (NSException *e) {
            if (completion) dispatch_async(dispatch_get_main_queue(), completion);
            return;
        }
        if (!json) {
            if (completion) dispatch_async(dispatch_get_main_queue(), completion);
            return;
        }

        NSDictionary *d = json[@"data"];
        if (![d isKindOfClass:[NSDictionary class]]) d = json;

        [self setString:d[@"title"]       forKey:@"title"];
        [self setString:d[@"subtitle"]    forKey:@"subtitle"];
        [self setString:d[@"notice"]      forKey:@"notice"];
        [self setString:d[@"contact"]     forKey:@"contact"];
        [self setString:d[@"coverUrl"]    forKey:@"coverUrl"];
        [self setString:d[@"pasteBtn"]    forKey:@"pasteBtn"];
        [self setString:d[@"trialBtn"]    forKey:@"trialBtn"];
        [self setString:d[@"activateBtn"] forKey:@"activateBtn"];
        [self setString:d[@"cancelBtn"]   forKey:@"cancelBtn"];
        [self setString:d[@"accentColor"] forKey:@"accentColor"];
        [self setString:d[@"theme"]       forKey:@"theme"];
        [self setString:d[@"buttonLayout"] forKey:@"buttonLayout"];
        [self setString:d[@"buttonOrder"]  forKey:@"buttonOrder"];
        [self setString:d[@"buttonPositions"] forKey:@"buttonPositions"];

        id v;
        if ((v = d[@"trialEnabled"])      && [v isKindOfClass:[NSNumber class]]) self.trialEnabled  = [v boolValue];
        if ((v = d[@"pasteEnabled"])      && [v isKindOfClass:[NSNumber class]]) self.pasteEnabled  = [v boolValue];
        if ((v = d[@"cancelEnabled"])     && [v isKindOfClass:[NSNumber class]]) self.cancelEnabled = [v boolValue];
        if ((v = d[@"buttons"])           && [v isKindOfClass:[NSArray class]])  self.customButtons = v;
        if ((v = d[@"iconUrl"])           && [v isKindOfClass:[NSString class]]) self.iconUrl = [v copy];
        if ((v = d[@"adImageUrl"])        && [v isKindOfClass:[NSString class]]) self.adImageUrl = [v copy];
        if ((v = d[@"adLink"])            && [v isKindOfClass:[NSString class]]) self.adLink = [v copy];
        if ((v = d[@"version"])           && [v isKindOfClass:[NSDictionary class]]) {
            NSDictionary *ver = (NSDictionary *)v;
            self.versionCurrent = ver[@"current"] ?: @"";
            self.versionUrl     = ver[@"url"] ?: @"";
            self.versionNote    = ver[@"note"] ?: @"";
            self.versionForce   = [ver[@"force"] boolValue];
        }
        if ((v = d[@"qqEnabled"])         && [v isKindOfClass:[NSNumber class]]) self.qqEnabled = [v boolValue];
        if ((v = d[@"wxEnabled"])         && [v isKindOfClass:[NSNumber class]]) self.wxEnabled = [v boolValue];
        if ((v = d[@"coverFullScreen"])   && [v isKindOfClass:[NSNumber class]]) self.coverFullScreen = [v boolValue];
        if ((v = d[@"exitOnCancel"])      && [v isKindOfClass:[NSNumber class]]) self.exitOnCancel = [v boolValue];
        if ((v = d[@"exitOnHeartbeatFail"]) && [v isKindOfClass:[NSNumber class]]) self.exitOnHeartbeatFail = [v boolValue];
        if ((v = d[@"showExpire"])        && [v isKindOfClass:[NSNumber class]]) self.showExpire = [v boolValue];
        if ((v = d[@"coverHeight"]) && [v isKindOfClass:[NSNumber class]]) self.coverHeight = [v doubleValue];
        if ((v = d[@"buttonSpacing"]) && [v isKindOfClass:[NSNumber class]]) self.buttonSpacing = [v doubleValue];
        if ((v = d[@"buttonHeight"]) && [v isKindOfClass:[NSNumber class]]) self.buttonHeight = [v doubleValue];
        if ((v = d[@"contentTopRatio"]) && [v isKindOfClass:[NSNumber class]]) self.contentTopRatio = [v doubleValue];
        if ((v = d[@"buttonWidthRatio"]) && [v isKindOfClass:[NSNumber class]]) self.buttonWidthRatio = [v doubleValue];

        NSLog(@"[Kami] ui config updated: %@", d);
        [self persist];
        if (completion) dispatch_async(dispatch_get_main_queue(), completion);
    }] resume];
}

#pragma mark - 本地缓存

static NSString *KamiUIConfigPath(void) {
    NSArray *p = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *base = p.firstObject;
    if (!base.length) base = NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:@"KamiHeartbeat"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"ui.plist"];
}

- (void)persist {
    NSDictionary *d = @{
        @"title": _title ?: @"", @"subtitle": _subtitle ?: @"",
        @"notice": _notice ?: @"", @"contact": _contact ?: @"",
        @"coverUrl": _coverUrl ?: @"",
        @"coverFullScreen": @(_coverFullScreen), @"coverHeight": @(_coverHeight),
        @"pasteBtn": _pasteBtn ?: @"", @"trialBtn": _trialBtn ?: @"",
        @"activateBtn": _activateBtn ?: @"", @"cancelBtn": _cancelBtn ?: @"",
        @"qqBtn": _qqBtn ?: @"", @"wxBtn": _wxBtn ?: @"",
        @"qqNumber": _qqNumber ?: @"", @"wxNumber": _wxNumber ?: @"",
        @"qqEnabled": @(_qqEnabled), @"wxEnabled": @(_wxEnabled),
        @"buttons": _customButtons ?: @[], @"iconUrl": _iconUrl ?: @"",
        @"adImageUrl": _adImageUrl ?: @"", @"adLink": _adLink ?: @"",
        @"trialEnabled": @(_trialEnabled), @"pasteEnabled": @(_pasteEnabled),
        @"cancelEnabled": @(_cancelEnabled),
        @"accentColor": _accentColor ?: @"#2563eb", @"theme": _theme ?: @"dark", @"template": _template ?: @"blue",
        @"exitOnCancel": @(_exitOnCancel),
        @"exitOnHeartbeatFail": @(_exitOnHeartbeatFail),
        @"showExpire": @(_showExpire),
    };
    @try { [d writeToFile:KamiUIConfigPath() atomically:YES]; } @catch (NSException *e) {}
}

- (void)loadCache {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:KamiUIConfigPath()];
    if (!d) return;
    [self setString:d[@"title"]       forKey:@"title"];
    [self setString:d[@"subtitle"]    forKey:@"subtitle"];
    [self setString:d[@"notice"]      forKey:@"notice"];
    [self setString:d[@"contact"]     forKey:@"contact"];
    [self setString:d[@"coverUrl"]    forKey:@"coverUrl"];
    [self setString:d[@"pasteBtn"]    forKey:@"pasteBtn"];
    [self setString:d[@"trialBtn"]    forKey:@"trialBtn"];
    [self setString:d[@"activateBtn"] forKey:@"activateBtn"];
    [self setString:d[@"cancelBtn"]   forKey:@"cancelBtn"];
    [self setString:d[@"accentColor"] forKey:@"accentColor"];
    [self setString:d[@"theme"]       forKey:@"theme"];
        [self setString:d[@"buttonLayout"] forKey:@"buttonLayout"];
        [self setString:d[@"buttonOrder"]  forKey:@"buttonOrder"];
        [self setString:d[@"buttonPositions"] forKey:@"buttonPositions"];

    id v;
    if ((v = d[@"trialEnabled"])      && [v isKindOfClass:[NSNumber class]]) _trialEnabled  = [v boolValue];
    if ((v = d[@"pasteEnabled"])      && [v isKindOfClass:[NSNumber class]]) _pasteEnabled  = [v boolValue];
    if ((v = d[@"cancelEnabled"])     && [v isKindOfClass:[NSNumber class]]) _cancelEnabled = [v boolValue];
    if ((v = d[@"buttons"])           && [v isKindOfClass:[NSArray class]])  _customButtons = v;
    if ((v = d[@"iconUrl"])           && [v isKindOfClass:[NSString class]]) _iconUrl = [v copy];
    if ((v = d[@"adImageUrl"])        && [v isKindOfClass:[NSString class]]) _adImageUrl = [v copy];
    if ((v = d[@"adLink"])            && [v isKindOfClass:[NSString class]]) _adLink = [v copy];
    if ((v = d[@"qqEnabled"])         && [v isKindOfClass:[NSNumber class]]) _qqEnabled = [v boolValue];
    if ((v = d[@"wxEnabled"])         && [v isKindOfClass:[NSNumber class]]) _wxEnabled = [v boolValue];
    if ((v = d[@"qqNumber"])          && [v isKindOfClass:[NSString class]]) _qqNumber = [v copy];
    if ((v = d[@"wxNumber"])          && [v isKindOfClass:[NSString class]]) _wxNumber = [v copy];
    if ((v = d[@"coverFullScreen"])   && [v isKindOfClass:[NSNumber class]]) _coverFullScreen = [v boolValue];
    if ((v = d[@"exitOnCancel"])      && [v isKindOfClass:[NSNumber class]]) _exitOnCancel = [v boolValue];
    if ((v = d[@"exitOnHeartbeatFail"]) && [v isKindOfClass:[NSNumber class]]) _exitOnHeartbeatFail = [v boolValue];
    if ((v = d[@"showExpire"])        && [v isKindOfClass:[NSNumber class]]) _showExpire = [v boolValue];
    if ((v = d[@"coverHeight"]) && [v isKindOfClass:[NSNumber class]]) _coverHeight = [v doubleValue];
    if ((v = d[@"buttonSpacing"]) && [v isKindOfClass:[NSNumber class]]) _buttonSpacing = [v doubleValue];
    if ((v = d[@"buttonHeight"]) && [v isKindOfClass:[NSNumber class]]) _buttonHeight = [v doubleValue];
    if ((v = d[@"contentTopRatio"]) && [v isKindOfClass:[NSNumber class]]) _contentTopRatio = [v doubleValue];
    if ((v = d[@"buttonWidthRatio"]) && [v isKindOfClass:[NSNumber class]]) _buttonWidthRatio = [v doubleValue];
}

@end
