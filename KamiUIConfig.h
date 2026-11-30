//
//  KamiUIConfig.h
//  弹窗配置：从后台 /card/x/ui 拉取，后台可随时改
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface KamiUIConfig : NSObject

+ (instancetype)shared;

/// 从后台刷新配置
- (void)refreshFromServer:(NSString *)serverBase;

@property (nonatomic, copy) NSString *title;         // 标题
@property (nonatomic, copy) NSString *subtitle;      // 副标题
@property (nonatomic, copy) NSString *notice;        // 公告
@property (nonatomic, copy) NSString *contact;       // 联系方式
@property (nonatomic, copy) NSString *coverUrl;      // 封面图 URL
@property (nonatomic, copy) NSString *pasteBtn;      // 粘贴按钮
@property (nonatomic, copy) NSString *trialBtn;      // 试用按钮
@property (nonatomic, copy) NSString *activateBtn;   // 激活按钮
@property (nonatomic, copy) NSString *cancelBtn;     // 取消按钮
@property (nonatomic, assign) BOOL trialEnabled;     // 是否显示试用
@property (nonatomic, assign) BOOL exitOnCancel;     // 取消是否退出 App
@property (nonatomic, copy) NSString *theme;         // dark / light

@end

NS_ASSUME_NONNULL_END
