//
//  KamiUIConfig.m
//

#import "KamiUIConfig.h"

@implementation KamiUIConfig

+ (instancetype)shared {
    static KamiUIConfig *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[KamiUIConfig alloc] init]; });
    return s;
}

- (instancetype)init {
    if (self = [super init]) {
        // 默认值（后台拉不到时用这些）
        _title        = @"请输入卡密激活";
        _subtitle     = @"请粘贴或输入你的卡密";
        _notice       = @"";
        _pasteBtn     = @"粘贴";
        _trialBtn     = @"试用 1 小时";
        _activateBtn  = @"激活";
        _cancelBtn    = @"取消";
        _trialEnabled = YES;
        _theme        = @"dark";

        // 先加载上次缓存的配置（断网也能用后台改过的文案）
        [self loadCache];
    }
    return self;
}

- (void)loadCache {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:KamiUIConfigPath()];
    if (!d) return;
    [self applyString:d[@"title"]       to:&_title];
    [self applyString:d[@"subtitle"]    to:&_subtitle];
    [self applyString:d[@"notice"]      to:&_notice];
    [self applyString:d[@"pasteBtn"]    to:&_pasteBtn];
    [self applyString:d[@"trialBtn"]    to:&_trialBtn];
    [self applyString:d[@"activateBtn"] to:&_activateBtn];
    [self applyString:d[@"cancelBtn"]   to:&_cancelBtn];
    [self applyString:d[@"theme"]       to:&_theme];
    id te = d[@"trialEnabled"];
    if ([te isKindOfClass:[NSNumber class]]) _trialEnabled = [te boolValue];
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

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:
      ^(NSData *data, NSURLResponse *resp, NSError *error) {
        if (error || !data.length) return;

        NSDictionary *json = nil;
        @try {
            id o = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([o isKindOfClass:[NSDictionary class]]) json = o;
        } @catch (NSException *e) { return; }
        if (!json) return;

        NSDictionary *d = json[@"data"];
        if (![d isKindOfClass:[NSDictionary class]]) d = json;   // 兼容直接平铺

        // 逐字段覆盖，类型不对就保留原值
        [self applyString:d[@"title"]        to:&_title];
        [self applyString:d[@"subtitle"]     to:&_subtitle];
        [self applyString:d[@"notice"]       to:&_notice];
        [self applyString:d[@"pasteBtn"]     to:&_pasteBtn];
        [self applyString:d[@"trialBtn"]     to:&_trialBtn];
        [self applyString:d[@"activateBtn"]  to:&_activateBtn];
        [self applyString:d[@"cancelBtn"]    to:&_cancelBtn];
        [self applyString:d[@"theme"]        to:&_theme];

        id te = d[@"trialEnabled"];
        if ([te isKindOfClass:[NSNumber class]]) _trialEnabled = [te boolValue];

        // 缓存到本地，下次启动即使断网也能用后台配置
        [self persist];
    }] resume];
}

- (void)applyString:(id)val to:(NSString **)target {
    if ([val isKindOfClass:[NSString class]] && [(NSString *)val length]) {
        *target = val;
    }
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
        @"title": _title ?: @"", @"subtitle": _subtitle ?: @"", @"notice": _notice ?: @"",
        @"pasteBtn": _pasteBtn ?: @"", @"trialBtn": _trialBtn ?: @"",
        @"activateBtn": _activateBtn ?: @"", @"cancelBtn": _cancelBtn ?: @"",
        @"trialEnabled": @(_trialEnabled), @"theme": _theme ?: @"dark",
    };
    @try { [d writeToFile:KamiUIConfigPath() atomically:YES]; } @catch (NSException *e) {}
}

@end
