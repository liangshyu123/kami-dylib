//
//  KamiUIConfig.h
//  验证界面全配置：全部字段从后台 /card/x/ui 拉取，改完即生效
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface KamiUIConfig : NSObject

+ (instancetype)shared;

/// 从后台刷新配置
- (void)refreshFromServer:(NSString *)serverBase;
- (void)refreshFromServer:(NSString *)serverBase completion:(void (^)(void))completion;

#pragma mark - 文字内容
@property (nonatomic, copy) NSString *title;         // 标题
@property (nonatomic, copy) NSString *subtitle;      // 副标题
@property (nonatomic, copy) NSString *notice;        // 公告
@property (nonatomic, copy) NSString *contact;       // 联系方式

#pragma mark - 封面 / 背景
@property (nonatomic, copy) NSString *coverUrl;      // 封面图 URL
@property (nonatomic, assign) BOOL   coverFullScreen;// 封面是否全屏铺满（背景）
@property (nonatomic, assign) CGFloat coverHeight;   // 非全屏时的高度，默认 200

#pragma mark - 按钮文字
@property (nonatomic, copy) NSString *pasteBtn;      // 粘贴按钮
@property (nonatomic, copy) NSString *trialBtn;      // 试用按钮
@property (nonatomic, copy) NSString *activateBtn;   // 激活按钮
@property (nonatomic, copy) NSString *cancelBtn;     // 取消按钮
@property (nonatomic, copy) NSString *qqBtn;         // 联系QQ按钮文字
@property (nonatomic, copy) NSString *wxBtn;         // 联系微信按钮文字

#pragma mark - 按钮显隐 / 行为
@property (nonatomic, assign) BOOL trialEnabled;     // 是否显示试用按钮
@property (nonatomic, assign) BOOL pasteEnabled;     // 是否显示粘贴按钮
@property (nonatomic, assign) BOOL cancelEnabled;    // 是否显示取消按钮
@property (nonatomic, assign) BOOL qqEnabled;        // 是否显示QQ客服按钮
@property (nonatomic, assign) BOOL wxEnabled;        // 是否显示微信客服按钮

#pragma mark - 自定义按钮（后台「弹窗按钮」配置）
/// 每项：@{@"text": 按钮文字, @"url": 跳转地址, @"action": @"url"|@"none"}
@property (nonatomic, copy) NSArray<NSDictionary *> *customButtons;

#pragma mark - 版本更新
@property (nonatomic, copy) NSString *versionCurrent;
@property (nonatomic, copy) NSString *versionUrl;
@property (nonatomic, copy) NSString *versionNote;
@property (nonatomic, assign) BOOL versionForce;

#pragma mark - 图片
@property (nonatomic, copy) NSString *iconUrl;      // 小图
@property (nonatomic, copy) NSString *adImageUrl;   // 广告图
@property (nonatomic, copy) NSString *adLink;       // 广告链接

#pragma mark - 客服账号
@property (nonatomic, copy) NSString *qqNumber;      // QQ号
@property (nonatomic, copy) NSString *wxNumber;      // 微信号

#pragma mark - 按钮布局
/// 排列方向：vertical（竖排，默认） / horizontal（横排） / free（自由拖拽）
@property (nonatomic, copy) NSString *buttonLayout;
/// 按钮顺序，逗号分隔，如 "paste,activate,trial,cancel"
@property (nonatomic, copy) NSString *buttonOrder;
/// 按钮间距（像素），默认 10
@property (nonatomic, assign) CGFloat buttonSpacing;
/// 按钮高度（像素），默认 52
@property (nonatomic, assign) CGFloat buttonHeight;
/// 内容区距离顶部比例 0~1，默认 -1 表示自动居中
@property (nonatomic, assign) CGFloat contentTopRatio;

#pragma mark - 自由布局坐标（buttonLayout = free 时生效）
/// 每个按钮的坐标，格式 "paste:0.5,0.62;activate:0.5,0.72;trial:0.5,0.82;cancel:0.5,0.92"
/// x/y 为相对屏幕宽高的比例 0~1，中心点对齐
@property (nonatomic, copy) NSString *buttonPositions;
/// 自由布局时按钮宽度（相对屏幕宽度的比例），默认 0.86
@property (nonatomic, assign) CGFloat buttonWidthRatio;

#pragma mark - 主题
@property (nonatomic, copy) NSString *accentColor;   // 主色，如 #2563eb
@property (nonatomic, copy) NSString *theme;         // dark / light
@property (nonatomic, copy) NSString *template;      // blue / pink / white / dark

#pragma mark - 行为
@property (nonatomic, assign) BOOL exitOnCancel;        // 取消是否退出 App
@property (nonatomic, assign) BOOL exitOnHeartbeatFail;// 心跳失败是否退出 App
@property (nonatomic, assign) BOOL showExpire;          // 是否显示到期时间

@end

NS_ASSUME_NONNULL_END
