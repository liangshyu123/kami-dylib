//
//  KamiGuard.m
//  防护模块：功能拦截 + 反调试 + 完整性校验
//

#import "KamiHeartbeat.h"
#import "KamiUIConfig.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <sys/sysctl.h>
#import <sys/types.h>
#import <unistd.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <pthread.h>

// iOS SDK 没有 sys/ptrace.h，手动声明
#define PT_DENY_ATTACH 31
extern int ptrace(int request, pid_t pid, caddr_t addr, int data);
#import <CommonCrypto/CommonCrypto.h>

// ==================== 全局授权状态 ====================
static BOOL gAuthorized = NO;

void KamiGuardSetAuthorized(BOOL ok) {
    gAuthorized = ok;
}

BOOL KamiGuardIsAuthorized(void) {
    return gAuthorized;
}

// ==================== 反调试 ====================

static void KamiAntiDebug(void) {
    // 1. 阻止调试器附加
    ptrace(PT_DENY_ATTACH, 0, 0, 0);

    // 2. 检测 sysctl P_TRACED
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    struct kinfo_proc info;
    memset(&info, 0, sizeof(info));
    size_t size = sizeof(info);
    if (sysctl(mib, 4, &info, &size, NULL, 0) == 0) {
        if (info.kp_proc.p_flag & P_TRACED) {
            // 被调试 → 闪退
            exit(0);
        }
    }
}

// ==================== 检测 Frida ====================

static BOOL KamiCheckFrida(void) {
    // 检查常见 Frida 端口
    // 检查 Frida 注入的线程名
    const char *fridaThreads[] = {"frida", "gum-js-loop", "gmain", "gdbus"};
    thread_act_array_t threads;
    mach_msg_type_number_t count;
    if (task_threads(mach_task_self(), &threads, &count) == KERN_SUCCESS) {
        for (mach_msg_type_number_t i = 0; i < count; i++) {
            thread_t t = threads[i];
            char name[256] = {0};
            pthread_t pt;
            if (pthread_from_mach_thread_np(t) && pthread_getname_np(pthread_from_mach_thread_np(t), name, sizeof(name)) == 0) {
                for (int j = 0; j < 4; j++) {
                    if (strstr(name, fridaThreads[j])) {
                        vm_deallocate(mach_task_self(), (vm_address_t)threads, count * sizeof(thread_t));
                        return YES;
                    }
                }
            }
        }
        vm_deallocate(mach_task_self(), (vm_address_t)threads, count * sizeof(thread_t));
    }

    // 检查 Frida 的 dylib
    const char *fridaDylibs[] = {
        "FridaGadget", "frida-agent", "libfrida", "gum-ios"
    };
    uint32_t cnt = _dyld_image_count();
    for (uint32_t i = 0; i < cnt; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        for (int j = 0; j < 4; j++) {
            if (strstr(name, fridaDylibs[j])) return YES;
        }
    }
    return NO;
}

// ==================== 核心防护：拦截定位功能 ====================

// 检查授权，未授权时让定位功能失效
static BOOL KamiShouldBlockFeature(void) {
    // 未授权 → 拦截
    if (!gAuthorized) {
        return YES;
    }
    // 授权了但被 Frida 调试 → 也拦截
    if (KamiCheckFrida()) {
        return YES;
    }
    return NO;
}

// ==================== Hook LocationSimulation ====================

typedef void (*SimulateFunc)(id, SEL, double, double);

static SimulateFunc orig_simulate = NULL;

static void kami_simulate(id self, SEL _cmd, double lat, double lon) {
    if (KamiShouldBlockFeature()) {
        NSLog(@"[Kami] 未授权，拦截定位调用");
        return;
    }
    if (orig_simulate) {
        orig_simulate(self, _cmd, lat, lon);
    }
}

// 也 hook 带更多参数的重载
typedef void (*SimulateFullFunc)(id, SEL, double, double, double, double);

static SimulateFullFunc orig_simulateFull = NULL;

static void kami_simulateFull(id self, SEL _cmd, double lat, double lon, double alt, double hacc) {
    if (KamiShouldBlockFeature()) {
        NSLog(@"[Kami] 未授权，拦截定位调用(完整)");
        return;
    }
    if (orig_simulateFull) {
        orig_simulateFull(self, _cmd, lat, lon, alt, hacc);
    }
}

// ==================== 安装 Hook ====================

static BOOL KamiInstallLocationHook(void) {
    Class cls = NSClassFromString(@"LocationSimulation");
    if (!cls) {
        NSLog(@"[Kami] LocationSimulation 类不存在，跳过 hook");
        return NO;
    }

    NSLog(@"[Kami] 找到 LocationSimulation，开始 hook");

    // hook simulateLocationWithLatitude:longitude:
    SEL sel1 = NSSelectorFromString(@"simulateLocationWithLatitude:longitude:");
    Method m1 = class_getInstanceMethod(cls, sel1);
    if (m1) {
        orig_simulate = (SimulateFunc)method_getImplementation(m1);
        method_setImplementation(m1, (IMP)kami_simulate);
        NSLog(@"[Kami] ✅ Hook 成功: simulateLocationWithLatitude:longitude:");
    } else {
        NSLog(@"[Kami] ⚠️ 没找到 simulateLocationWithLatitude:longitude:");
    }

    // hook 带 4 参数的版本
    SEL sel2 = NSSelectorFromString(@"simulateLocationWithLatitude:longitude:altitude:horizontalAccuracy:");
    Method m2 = class_getInstanceMethod(cls, sel2);
    if (m2) {
        orig_simulateFull = (SimulateFullFunc)method_getImplementation(m2);
        method_setImplementation(m2, (IMP)kami_simulateFull);
        NSLog(@"[Kami] ✅ Hook 成功: simulateLocationWithLatitude:longitude:altitude:horizontalAccuracy:");
    }

    // 列出所有方法（调试用）
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    NSLog(@"[Kami] LocationSimulation 共有 %u 个方法", count);
    for (unsigned int i = 0; i < count; i++) {
        NSLog(@"[Kami]   - %s", sel_getName(method_getName(methods[i])));
    }
    free(methods);

    return (m1 != NULL);
}

// ==================== 启动防护 ====================

void KamiGuardStart(void) {
    NSLog(@"[Kami] ===== 启动防护 =====");

    // 反调试
    KamiAntiDebug();

    // 检测 Frida
    if (KamiCheckFrida()) {
        NSLog(@"[Kami] 检测到 Frida，闪退");
        exit(0);
    }

    // 安装定位 hook
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KamiInstallLocationHook();
    });

    NSLog(@"[Kami] 防护已启动");
}
