//
//  KamiUIConfig.h / .m
//  弹窗配置：从后台拉取，可在管理台/服务器上直接改，不用重编译 dylib
//
//  接口： GET  <serverBase>/card/x/ui
//  返回： {"ok":1,"data":{"title","subtitle","notice","pasteBtn","trialBtn",
//                        "activateBtn","cancelBtn","trialEnabled","theme"}}
//  兜底： 拿不到就用本地默认值
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface KamiUIConfig : NSObject

+ (instancetype)shared;

/// 从后台刷新配置（异步，失败静默保留旧值/默认值）
- (void)refreshFromServer:(NSString *)serverBase;

@property (nonatomic, copy) NSString *title;        // 弹窗标题
@property (nonatomic, copy) NSString *subtitle;     // 副标题/提示
@property (nonatomic, copy) NSString *notice;       // 公告（非空则显示）
@property (nonatomic, copy) NSString *pasteBtn;     // 粘贴按钮
@property (nonatomic, copy) NSString *trialBtn;     // 试用按钮
@property (nonatomic, copy) NSString *activateBtn;  // 激活按钮
@property (nonatomic, copy) NSString *cancelBtn;    // 取消按钮
@property (nonatomic, assign) BOOL trialEnabled;    // 是否显示试用按钮
@property (nonatomic, copy) NSString *theme;        // dark / light

@end

NS_ASSUME_NONNULL_END
