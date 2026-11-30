//
//  KamiGuard_Link.m
//  守卫 dylib：验证主 dylib 存在并加载它
//  编译时用 -DKAMI_GUARD_NAME=xxx 区分不同守卫
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <unistd.h>

#ifndef KAMI_MAIN_DYLIB
#define KAMI_MAIN_DYLIB "CardKeyGate2.dylib"
#endif

#ifndef KAMI_GUARD_TAG
#define KAMI_GUARD_TAG "guard"
#endif

__attribute__((constructor))
static void KamiGuardLinkInit(void) {
    @autoreleasepool {
        NSString *appPath = [[NSBundle mainBundle] bundlePath];
        NSString *mainDylib = [appPath stringByAppendingPathComponent:
                               [NSString stringWithFormat:@"Frameworks/%s", KAMI_MAIN_DYLIB]];

        BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:mainDylib];

        if (!exists) {
            NSLog(@"[%s] ❌ 主 dylib 缺失: %@", KAMI_GUARD_TAG, mainDylib);
            // 主 dylib 没了，说明被篡改，直接终止
            _exit(1);
        }

        // 主动加载主 dylib，确保其初始化执行
        void *h = dlopen([mainDylib UTF8String], RTLD_NOW | RTLD_GLOBAL);
        if (!h) {
            NSLog(@"[%s] ❌ 主 dylib 加载失败: %s", KAMI_GUARD_TAG, dlerror());
            _exit(1);
        }

        NSLog(@"[%s] ✅ 主 dylib 已验证并加载", KAMI_GUARD_TAG);
    }
}
