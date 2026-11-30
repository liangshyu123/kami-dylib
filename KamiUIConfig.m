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
        _title         = @"请输入卡密激活";
        _subtitle      = @"请粘贴或输入你的卡密";
        _notice        = @"";
        _contact       = @"";
        _coverUrl      = @"";
        _pasteBtn      = @"粘贴";
        _trialBtn      = @"试用 1 小时";
        _activateBtn   = @"激活";
        _cancelBtn     = @"取消";
        _trialEnabled  = YES;
        _exitOnCancel  = YES;
        _theme         = @"dark";
        [self loadCache];
    }
    return self;
}

- (void)setString:(id)val forKey:(NSString *)key {
    if (![val isKindOfClass:[NSString class]]) return;
    NSString *str = (NSString *)val;
    if (str.length == 0 && ![key isEqualToString:@"notice"]) return;

    if ([key isEqualToString:@"title"])            _title = [str copy];
    else if ([key isEqualToString:@"subtitle"])    _subtitle = [str copy];
    else if ([key isEqualToString:@"notice"])      _notice = [str copy];
    else if ([key isEqualToString:@"contact"])     _contact = [str copy];
    else if ([key isEqualToString:@"coverUrl"])    _coverUrl = [str copy];
    else if ([key isEqualToString:@"pasteBtn"])    _pasteBtn = [str copy];
    else if ([key isEqualToString:@"trialBtn"])    _trialBtn = [str copy];
    else if ([key isEqualToString:@"activateBtn"]) _activateBtn = [str copy];
    else if ([key isEqualToString:@"cancelBtn"])   _cancelBtn = [str copy];
    else if ([key isEqualToString:@"theme"])       _theme = [str copy];
}

- (void)refreshFromServer:(NSString *)serverBase {
    if (!serverBase.length) return;

    NSString *urlStr = [NSString stringWithFormat:@"%@/card/x/ui", serverBase];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:6.0];
    req.HTTPMethod = @"GET";
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];

    __weak typeof(self) weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:
      ^(NSData *data, NSURLResponse *resp, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (error || !data.length) return;

        NSDictionary *json = nil;
        @try {
            id o = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([o isKindOfClass:[NSDictionary class]]) json = o;
        } @catch (NSException *e) { return; }
        if (!json) return;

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
        [self setString:d[@"theme"]       forKey:@"theme"];

        id te = d[@"trialEnabled"];
        if ([te isKindOfClass:[NSNumber class]]) self.trialEnabled = [(NSNumber *)te boolValue];

        id ex = d[@"exitOnCancel"];
        if ([ex isKindOfClass:[NSNumber class]]) self.exitOnCancel = [(NSNumber *)ex boolValue];

        [self persist];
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
        @"pasteBtn": _pasteBtn ?: @"", @"trialBtn": _trialBtn ?: @"",
        @"activateBtn": _activateBtn ?: @"", @"cancelBtn": _cancelBtn ?: @"",
        @"trialEnabled": @(_trialEnabled), @"exitOnCancel": @(_exitOnCancel),
        @"theme": _theme ?: @"dark",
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
    [self setString:d[@"theme"]       forKey:@"theme"];
    id te = d[@"trialEnabled"];
    if ([te isKindOfClass:[NSNumber class]]) _trialEnabled = [(NSNumber *)te boolValue];
    id ex = d[@"exitOnCancel"];
    if ([ex isKindOfClass:[NSNumber class]]) _exitOnCancel = [(NSNumber *)ex boolValue];
}

@end
