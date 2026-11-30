//
//  KamiHeartbeat.m
//  卡密验证插件（arm64 iOS dylib）— 最终版，协议已实测通过
//
//  后台：https://www.liangshukeji.uno（km-verify，已关闭签名校验）
//
//  激活： POST /api/activate
//        {"appKey","appSecret","key","deviceId","deviceName"}
//        → {"ok":true,"data":{"token":"TK_...","expires_at","remain_text","hb_interval":30}}
//        → {"ok":false,"error":{"code":"KEY_NOT_FOUND","message":"卡密不存在"}}
//
//  心跳： POST /api/heartbeat
//        {"token":"TK_...","deviceId":"..."}
//        → {"ok":true,"data":{"status":"active","remain_ms":...,"next_heartbeat":30}}
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>
#import <CommonCrypto/CommonCrypto.h>
#import <Security/Security.h>
#import <sys/sysctl.h>

// 由 KamiLicenseUI.m 提供
void KamiLicensePresent(void);
// 由 KamiGuard.m 提供
void KamiGuardSetAuthorized(BOOL ok);
void KamiLoadLocationPatch(void);

// ============================================================
// 应用密钥（管理台「我的应用 → 查看密钥」）
// ============================================================
static NSString *const kAppKey    = @"AK_0fcf4063e8755a56";
static NSString *const kAppSecret = @"SK_a2123252299cae65eb557b7cafb2303e8fb009a640a036eb";

#define KAMI_HB_INTERVAL 5   // 心跳间隔（秒），与后台 hb_interval 一致

#pragma mark - 设备标识

static NSString *KamiDeviceId(void) {
    NSString *seed = nil;
    @try {
        seed = [[[UIDevice currentDevice] identifierForVendor] UUIDString];
    } @catch (NSException *e) { seed = nil; }

    if (!seed.length) {
        @autoreleasepool {
            size_t size = 0;
            sysctlbyname("hw.machine", NULL, &size, NULL, 0);
            if (size > 0) {
                char *machine = malloc(size);
                if (machine) {
                    if (sysctlbyname("hw.machine", machine, &size, NULL, 0) == 0) {
                        seed = [NSString stringWithUTF8String:machine];
                    }
                    free(machine);
                }
            }
        }
        if (!seed.length) seed = @"unknown-device";
    }

    const char *c = [seed UTF8String];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(c, (CC_LONG)strlen(c), digest);
    NSMutableString *out = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [out appendFormat:@"%02x", digest[i]];
    return out;
}

#pragma mark - 持久化

static NSString *KamiSupportDir(void) {
    NSArray *p = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *base = p.firstObject;
    if (!base.length) base = NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:@"KamiHeartbeat"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString *KamiStatePath(void) {
    return [KamiSupportDir() stringByAppendingPathComponent:@"state.plist"];
}

static NSDictionary *KamiJSON(NSData *data) {
    if (!data.length) return nil;
    @try {
        id o = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([o isKindOfClass:[NSDictionary class]]) return o;
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 网络（跳过 ATS / 证书校验）

@interface KamiNet : NSObject <NSURLSessionDelegate>
+ (NSURLSession *)sharedSession;
@end

@implementation KamiNet

+ (NSURLSession *)sharedSession {
    static NSURLSession *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 15.0;
        cfg.timeoutIntervalForResource = 20.0;
        KamiNet *delegate = [[KamiNet alloc] init];
        s = [NSURLSession sessionWithConfiguration:cfg delegate:delegate delegateQueue:nil];
    });
    return s;
}

- (void)URLSession:(NSURLSession *)session
didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completionHandler {

    if ([challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust]) {
        SecTrustRef trust = challenge.protectionSpace.serverTrust;
        if (trust) {
            NSURLCredential *cred = [NSURLCredential credentialForTrust:trust];
            completionHandler(NSURLSessionAuthChallengeUseCredential, cred);
            return;
        }
    }
    completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

@end

#pragma mark -

@interface KamiHeartbeat ()
@property (nonatomic, readwrite) KamiStatus status;
@property (nonatomic, readwrite) NSTimeInterval expires;
@property (nonatomic, strong) NSString *device;
@property (nonatomic, strong) NSString *cardKey;
@property (nonatomic, strong) NSString *token;
@property (nonatomic, assign) NSUInteger failCount;
@property (nonatomic, assign) BOOL running;
@property (nonatomic, strong) dispatch_source_t timer;
@property (nonatomic, strong) dispatch_queue_t hbQueue;
@property (nonatomic, strong) dispatch_queue_t queue;

- (void)setStatus:(KamiStatus)status;
- (void)saveState;
- (void)post:(NSString *)path
        body:(NSDictionary *)body
  completion:(void (^)(BOOL ok, NSDictionary * _Nullable resp, NSString * _Nullable err))completion;
- (void)tryHosts:(NSArray *)hosts
           index:(NSUInteger)idx
            path:(NSString *)path
            body:(NSDictionary *)body
      completion:(void (^)(BOOL ok, NSDictionary * _Nullable resp, NSString * _Nullable err))completion;
- (void)markTrialUsed;
- (void)doHeartbeat:(void (^)(BOOL))completion;
@end

@implementation KamiHeartbeat

+ (instancetype)shared {
    static KamiHeartbeat *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[KamiHeartbeat alloc] init]; });
    return s;
}

- (instancetype)init {
    if (self = [super init]) {
        _status = KamiStatusUnactivated;
        _expires = 0;
        // 新域名（国内可访问，已配 SSL）
        _serverBase = @"https://www.liangshukeji.uno";
        _device = KamiDeviceId();
        _hbInterval = KAMI_HB_INTERVAL;
        _failCount = 0;
        _running = NO;
        _queue = dispatch_queue_create("kami.card", DISPATCH_QUEUE_SERIAL);
        _hbQueue = dispatch_queue_create("kami.hb", DISPATCH_QUEUE_SERIAL);

        NSDictionary *s = [NSDictionary dictionaryWithContentsOfFile:KamiStatePath()];
        if (s) {
            if ([s[@"card"] isKindOfClass:[NSString class]])  _cardKey = s[@"card"];
            if ([s[@"token"] isKindOfClass:[NSString class]]) _token   = s[@"token"];
            if ([s[@"device"] isKindOfClass:[NSString class]]) _device = s[@"device"];
            _expires = [s[@"expires"] doubleValue];
        }
    }
    return self;
}

- (void)setStatus:(KamiStatus)status {
    if (_status == status) return;
    _status = status;
    KamiStatus s = status;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.onStatusChange) self.onStatusChange(s);
    });
}

- (void)saveState {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (_cardKey) d[@"card"] = _cardKey;
    if (_token)   d[@"token"] = _token;
    if (_device)  d[@"device"] = _device;
    d[@"expires"] = @(_expires);
    @try { [d writeToFile:KamiStatePath() atomically:YES]; } @catch (NSException *e) {}
}

- (void)clearLocalState {
    dispatch_async(_queue, ^{
        self.cardKey = nil;
        self.token = nil;
        self.expires = 0;
        @try { [[NSFileManager defaultManager] removeItemAtPath:KamiStatePath() error:nil]; }
        @catch (NSException *e) {}
        [self setStatus:KamiStatusUnactivated];
    });
}

#pragma mark - HTTP

- (void)post:(NSString *)path
        body:(NSDictionary *)body
  completion:(void (^)(BOOL ok, NSDictionary * _Nullable resp, NSString * _Nullable err))completion {

    // 只走新域名（已配 SSL，国内可访问）
    NSArray *hosts = @[ @"https://www.liangshukeji.uno" ];
    [self tryHosts:hosts index:0 path:path body:body completion:completion];
}

- (void)tryHosts:(NSArray *)hosts
           index:(NSUInteger)idx
            path:(NSString *)path
            body:(NSDictionary *)body
      completion:(void (^)(BOOL ok, NSDictionary * _Nullable resp, NSString * _Nullable err))completion {

    if (idx >= hosts.count) {
        completion(NO, nil, @"网络连接失败，请检查网络");
        return;
    }

    NSString *base = hosts[idx];
    NSString *urlStr = [NSString stringWithFormat:@"%@%@", base, path];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) { completion(NO, nil, @"地址无效"); return; }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:12.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [req setValue:[url host] forHTTPHeaderField:@"Host"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    NSLog(@"[Kami] trying %@", urlStr);

    NSURLSession *sess = [KamiNet sharedSession];
    __weak typeof(self) weakSelf = self;
    [[sess dataTaskWithRequest:req completionHandler:
      ^(NSData *data, NSURLResponse *resp, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (error) {
            NSLog(@"[Kami] %@ failed: %@", base, [error localizedDescription]);
            // 换个地址重试
            [self tryHosts:hosts index:idx + 1 path:path body:body completion:completion];
            return;
        }

        NSDictionary *json = KamiJSON(data);
        if (!json) {
            NSLog(@"[Kami] %@ bad response", base);
            [self tryHosts:hosts index:idx + 1 path:path body:body completion:completion];
            return;
        }

        // 成功后记住这个可用地址
        self.serverBase = base;

        if ([json[@"ok"] boolValue]) {
            completion(YES, json, nil);
        } else {
            NSString *msg = json[@"error"][@"message"];
            if (![msg isKindOfClass:[NSString class]] || !msg.length) msg = @"验证失败";
            completion(NO, json, msg);
        }
    }] resume];
}

#pragma mark - 激活

- (void)activateWithCardKey:(NSString *)cardKey
                 completion:(void (^)(BOOL, NSString * _Nullable))completion {

    NSString *key = [cardKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!key.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(NO, @"卡密不能为空"); });
        return;
    }

    [self setStatus:KamiStatusActivating];

    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    body[@"appKey"]     = kAppKey;
    body[@"appSecret"]  = kAppSecret;
    body[@"key"]        = key;
    body[@"deviceId"]   = _device ?: @"";
    body[@"deviceName"] = [[UIDevice currentDevice] name] ?: @"iPhone";

    [self post:@"/api/activate" body:body completion:^(BOOL ok, NSDictionary *resp, NSString *err) {
        if (ok) {
            NSDictionary *d = resp[@"data"];
            self.token = d[@"token"];
            self.cardKey = key;
            // expires_at 是 ISO 字符串
            NSString *ea = d[@"expires_at"];
            if ([ea isKindOfClass:[NSString class]]) {
                NSISO8601DateFormatter *f = [[NSISO8601DateFormatter alloc] init];
                NSDate *date = [f dateFromString:ea];
                if (date) self.expires = [date timeIntervalSince1970];
            }
            // hb_interval 覆盖心跳间隔（后台可调）
            NSNumber *hb = nil; // 强制使用本地 5 秒间隔，忽略服务端下发
            // 忽略服务端 hb_interval，固定 5 秒

            self.failCount = 0;
            [self saveState];
            KamiGuardSetAuthorized(YES);
            KamiLoadLocationPatch();
            [self setStatus:KamiStatusActive];
            [self startHeartbeat];

            NSString *remain = d[@"remain_text"];
            NSString *msg = @"激活成功";
            if ([remain isKindOfClass:[NSString class]] && remain.length) {
                msg = [NSString stringWithFormat:@"激活成功，剩余 %@", remain];
            }
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(YES, msg); });
        } else {
            [self setStatus:KamiStatusUnactivated];
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(NO, err ?: @"卡密验证失败"); });
        }
    }];
}

#pragma mark - 试用

// ===== Keychain 读写（卸载重装不丢）=====
static NSString *const kKCTrialService = @"com.kami.trial";
static NSString *const kKCTrialAccount = @"trial_used";

static BOOL KamiKeychainGet(const char *service, const char *account) {
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    q[(__bridge id)kSecClass] = (__bridge id)kSecClassGenericPassword;
    q[(__bridge id)kSecAttrService] = [NSString stringWithUTF8String:service];
    q[(__bridge id)kSecAttrAccount] = [NSString stringWithUTF8String:account];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;

    CFTypeRef out = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &out);
    if (st != errSecSuccess || !out) return NO;
    NSData *d = (__bridge_transfer NSData *)out;
    NSString *v = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    return [v isEqualToString:@"1"];
}

static void KamiKeychainSet(const char *service, const char *account, NSString *value) {
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];

    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    q[(__bridge id)kSecClass] = (__bridge id)kSecClassGenericPassword;
    q[(__bridge id)kSecAttrService] = [NSString stringWithUTF8String:service];
    q[(__bridge id)kSecAttrAccount] = [NSString stringWithUTF8String:account];

    SecItemDelete((__bridge CFDictionaryRef)q);

    NSMutableDictionary *add = [q mutableCopy];
    add[(__bridge id)kSecValueData] = data;
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
    SecItemAdd((__bridge CFDictionaryRef)add, NULL);
}

- (BOOL)isTrialUsed {
    // Keychain 优先（卸载重装保留）
    if (KamiKeychainGet("com.kami.trial", "trial_used")) return YES;
    // 兜底：NSUserDefaults
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"kami.trial.used"];
}

- (void)markTrialUsed {
    KamiKeychainSet("com.kami.trial", "trial_used", @"1");
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"kami.trial.used"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)trialWithCompletion:(void (^)(BOOL, NSString * _Nullable))completion {
    if ([self isTrialUsed]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, @"本机已试用过，无法重复试用");
        });
        return;
    }

    // 试用 = 向服务器申请体验卡（服务器按 udid 判定一机一次）
    NSDictionary *req = @{ @"udid": _device ?: @"", @"hours": @1 };
    [self post:@"/card/x/trial" body:req completion:^(BOOL ok, NSDictionary *resp, NSString *err) {
        if (ok) {
            NSString *code = resp[@"code"];
            if ([code isKindOfClass:[NSString class]] && code.length) {
                [self activateWithCardKey:code completion:^(BOOL actOk, NSString *msg) {
                    if (actOk) [self markTrialUsed];
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (completion) completion(actOk, actOk ? @"试用已开通（1 小时）" : msg);
                    });
                }];
                return;
            }
        }
        // 服务器没有试用接口时，退回提示
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, err ?: @"试用申请失败，请联系客服");
        });
    }];
}

#pragma mark - 心跳

- (BOOL)restoreAndStartHeartbeat {
    // 有 token 且未过期 → 直接恢复，不弹窗
    if (_token.length) {
        // 本地记录的到期时间还在未来 → 有效
        if (_expires > 0 && _expires < [[NSDate date] timeIntervalSince1970]) {
            NSLog(@"[Kami] local token expired, need re-activate");
            _token = nil;
            [self saveState];
            return NO;
        }
        [self setStatus:KamiStatusActive];
        [self startHeartbeat];
        return YES;
    }
    return NO;
}

- (BOOL)hasToken {
    return _token.length > 0;
}

- (void)startHeartbeat {
    if (_running || !_token.length) return;
    _running = YES;

    NSTimeInterval iv = self.hbInterval > 0 ? self.hbInterval : KAMI_HB_INTERVAL;
    dispatch_queue_t q = _hbQueue ?: dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
    dispatch_source_set_timer(timer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
                              (uint64_t)(iv * NSEC_PER_SEC),
                              1 * NSEC_PER_SEC);
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(timer, ^{ [weakSelf doHeartbeat:nil]; });
    dispatch_resume(timer);
    _timer = timer;
}

- (void)stopHeartbeat {
    if (_timer) { dispatch_source_cancel(_timer); _timer = nil; }
    _running = NO;
}

- (void)beatNow:(void (^)(BOOL))completion {
    [self doHeartbeat:completion];
}

- (void)doHeartbeat:(void (^)(BOOL))completion {
    if (!_token.length) { if (completion) completion(NO); return; }

    NSDictionary *body = @{ @"token": _token, @"deviceId": _device ?: @"" };
    [self post:@"/api/heartbeat" body:body completion:^(BOOL ok, NSDictionary *resp, NSString *err) {
        if (ok) {
            self.failCount = 0;
            NSDictionary *d = resp[@"data"];
            NSNumber *rm = d[@"remain_ms"];
            if (rm && [rm doubleValue] > 0) {
                self.expires = [[NSDate date] timeIntervalSince1970] + [rm doubleValue] / 1000.0;
                [self saveState];
            }
            NSNumber *nh = d[@"next_heartbeat"];
            // 忽略服务端 next_heartbeat，固定 5 秒
            KamiGuardSetAuthorized(YES);
            [self setStatus:KamiStatusActive];
        } else {
            NSString *code = resp[@"error"][@"code"];

            // 只有「真正失效」才处理；网络问题不动本地状态
            BOOL hardExpired = [code isEqualToString:@"EXPIRED"];
            BOOL banned = [code isEqualToString:@"KEY_REVOKED"] ||
                          [code isEqualToString:@"KEY_BANNED"] ||
                          [code isEqualToString:@"KEY_DISABLED"] ||
                          [code isEqualToString:@"KEY_NOT_FOUND"] ||
                          [code isEqualToString:@"DEVICE_MISMATCH"] ||
                          [code isEqualToString:@"DEVICE_LIMIT"] ||
                          [code isEqualToString:@"SESSION_INVALID"];

            if (hardExpired || banned) {
                self.failCount = 0;
                KamiGuardSetAuthorized(NO);
                [self setStatus:hardExpired ? KamiStatusExpired : KamiStatusSuspended];

                // 清 token，停止心跳
                self.token = nil;
                [self saveState];
                [self stopHeartbeat];

                // 立即弹出卡密验证窗（不闪退）
                NSLog(@"[Kami] hard fail: %@ -> show verify UI", code);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    KamiLicensePresent();
                });
            } else {
                // 网络错误 / 服务器 5xx / NO_TOKEN 等软失败：
                // 不清 token，不影响本地「已激活」状态（试用 1 小时内可正常进出）
                self.failCount += 1;
                NSLog(@"[Kami] heartbeat soft fail (%@) x%lu", code, (unsigned long)self.failCount);
            }
        }
        if (completion) completion(ok);
    }];
}

@end
