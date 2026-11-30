//
//  KamiHeartbeat.h
//  卡密验证插件（arm64 iOS dylib）
//
//  对接后台（已实测验证）：
//    POST https://km.47.254.47.138.nip.io/card/gate/verify
//    {"code":"<卡密>","udid":"<设备ID>"}
//    → {"ver":"3","ok":1,"msg":"","expire":1893456000,"days":9999,"tier":9,...}
//    → {"ver":"3","ok":0,"msg":"卡密不存在"}
//
//  心跳：POST /card/x/hb  {"code","udid"}  → {"ver":"3","ok":1,"server_ts":...}
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, KamiStatus) {
    KamiStatusUnactivated = 0,   // 未激活
    KamiStatusActivating  = 1,   // 激活中
    KamiStatusActive      = 2,   // 已激活，心跳正常
    KamiStatusSuspended   = 3,   // 卡密失效 / 心跳失败
    KamiStatusExpired     = 4,   // 已到期
};

@interface KamiHeartbeat : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) KamiStatus status;
@property (nonatomic, readonly) NSTimeInterval expires;   // 到期时间戳（秒，0=未知或永久）

/// 状态变化回调（main queue 派发），注入方在此控制功能开关
@property (nonatomic, copy, nullable) void (^onStatusChange)(KamiStatus status);

/// 服务器地址（默认 https://www.liangshukeji.uno）
@property (nonatomic, copy) NSString *serverBase;

/// 当前设备 UDID / 设备标识
@property (nonatomic, readonly) NSString *device;

/// 本地是否有有效 token（用于判断是否需要重新验证）
@property (nonatomic, readonly) BOOL hasToken;

/// 心跳间隔（秒），默认 30；激活/心跳时会被后台下发的 hb_interval 覆盖
@property (nonatomic, assign) NSTimeInterval hbInterval;

/// 用户输入卡密后调用；成功后自动开始心跳
- (void)activateWithCardKey:(NSString *)cardKey
                 completion:(void (^)(BOOL ok, NSString * _Nullable message))completion;

/// 一键试用（1 小时）：用预置 trial 卡密激活，一机一次
- (void)trialWithCompletion:(void (^)(BOOL ok, NSString * _Nullable message))completion;

/// 本机是否已经试用过（本地标记）
- (BOOL)isTrialUsed;

/// 本地已有卡密时冷启动恢复
- (BOOL)restoreAndStartHeartbeat;

/// 启停心跳
- (void)startHeartbeat;
- (void)stopHeartbeat;

/// 立即心跳一次
- (void)beatNow:(void (^)(BOOL ok))completion;

/// 清空本地激活状态（不清试用标记）
- (void)clearLocalState;

@end

NS_ASSUME_NONNULL_END
