//
//  KamiGuard.m
//  防护模块：定位拦截 + 反调试 + 反Frida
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
#import <CoreLocation/CoreLocation.h>

// 反调试：iOS 没有 sys/ptrace.h，手动声明
#define PT_DENY_ATTACH 31
extern int ptrace(int request, pid_t pid, caddr_t addr, int data);

// ==================== 全局授权状态 ====================
static BOOL gAuthorized = NO;

void KamiGuardSetAuthorized(BOOL ok) {
    gAuthorized = ok;
    NSLog(@"[Kami] authorized = %d", ok);
}

BOOL KamiGuardIsAuthorized(void) {
    return gAuthorized;
}

// ==================== 反调试 ====================
static void KamiAntiDebug(void) {
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    struct kinfo_proc info;
    memset(&info, 0, sizeof(info));
    size_t size = sizeof(info);
    if (sysctl(mib, 4, &info, &size, NULL, 0) == 0) {
        if (info.kp_proc.p_flag & P_TRACED) {
            NSLog(@"[Kami] 检测到调试器");
            // 可选：exit(0)  —— 默认只记录，避免误杀
        }
    }
}

// ==================== 检测 Frida ====================
static BOOL KamiCheckFrida(void) {
    const char *fridaThreads[] = {"frida", "gum-js-loop", "gmain", "gdbus"};
    thread_act_array_t threads;
    mach_msg_type_number_t count;
    if (task_threads(mach_task_self(), &threads, &count) == KERN_SUCCESS) {
        for (mach_msg_type_number_t i = 0; i < count; i++) {
            thread_t t = threads[i];
            pthread_t pt = pthread_from_mach_thread_np(t);
            char name[256] = {0};
            if (pt && pthread_getname_np(pt, name, sizeof(name)) == 0) {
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

    const char *fridaDylibs[] = {"FridaGadget", "frida-agent", "libfrida", "gum-ios", "Cyberduck", "SSLKillSwitch"};
    uint32_t cnt = _dyld_image_count();
    for (uint32_t i = 0; i < cnt; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        for (int j = 0; j < 6; j++) {
            if (strstr(name, fridaDylibs[j])) return YES;
        }
    }
    return NO;
}

// ==================== 核心：CLLocationManager 拦截 ====================
// 任何 App 的定位最终都走 CLLocationManager，hook 这里最底层

static IMP orig_startUpdatingLocation = NULL;
static IMP orig_startUpdatingHeading = NULL;
static IMP orig_requestLocation = NULL;
static IMP orig_startMonitoring = NULL;

// -[CLLocationManager startUpdatingLocation]
static void kami_startUpdatingLocation(id self, SEL _cmd) {
    if (!gAuthorized) {
        NSLog(@"[Kami] 🚫 拦截 startUpdatingLocation（未授权）");
        return;   // 什么都不做，定位不会启动
    }
    if (orig_startUpdatingLocation) {
        ((void (*)(id, SEL))orig_startUpdatingLocation)(self, _cmd);
    }
}

// -[CLLocationManager requestLocation]
static void kami_requestLocation(id self, SEL _cmd) {
    if (!gAuthorized) {
        NSLog(@"[Kami] 🚫 拦截 requestLocation（未授权）");
        return;
    }
    if (orig_requestLocation) {
        ((void (*)(id, SEL))orig_requestLocation)(self, _cmd);
    }
}

// -[CLLocationManager startMonitoringSignificantLocationChanges]
static void kami_startMonitoring(id self, SEL _cmd) {
    if (!gAuthorized) {
        NSLog(@"[Kami] 🚫 拦截 startMonitoring（未授权）");
        return;
    }
    if (orig_startMonitoring) {
        ((void (*)(id, SEL))orig_startMonitoring)(self, _cmd);
    }
}

// -[CLLocationManager startUpdatingHeading]
static void kami_startUpdatingHeading(id self, SEL _cmd) {
    if (!gAuthorized) {
        NSLog(@"[Kami] 🚫 拦截 startUpdatingHeading（未授权）");
        return;
    }
    if (orig_startUpdatingHeading) {
        ((void (*)(id, SEL))orig_startUpdatingHeading)(self, _cmd);
    }
}

// 也 hook LocationSimulation（系统私有类，部分 App 用它）
typedef void (*SimulateFunc)(id, SEL, double, double);
static SimulateFunc orig_simulate = NULL;

static void kami_simulate(id self, SEL _cmd, double lat, double lon) {
    if (!gAuthorized) {
        NSLog(@"[Kami] 🚫 拦截 simulateLocation（未授权）");
        return;
    }
    if (orig_simulate) orig_simulate(self, _cmd, lat, lon);
}

// ==================== 安装 Hook ====================
static void KamiInstallLocationHooks(void) {
    Class cls = NSClassFromString(@"CLLocationManager");
    if (cls) {
        SEL s1 = NSSelectorFromString(@"startUpdatingLocation");
        Method m1 = class_getInstanceMethod(cls, s1);
        if (m1) {
            orig_startUpdatingLocation = method_getImplementation(m1);
            method_setImplementation(m1, (IMP)kami_startUpdatingLocation);
            NSLog(@"[Kami] ✅ Hook CLLocationManager startUpdatingLocation");
        }

        SEL s2 = NSSelectorFromString(@"requestLocation");
        Method m2 = class_getInstanceMethod(cls, s2);
        if (m2) {
            orig_requestLocation = method_getImplementation(m2);
            method_setImplementation(m2, (IMP)kami_requestLocation);
            NSLog(@"[Kami] ✅ Hook CLLocationManager requestLocation");
        }

        SEL s3 = NSSelectorFromString(@"startMonitoringSignificantLocationChanges");
        Method m3 = class_getInstanceMethod(cls, s3);
        if (m3) {
            orig_startMonitoring = method_getImplementation(m3);
            method_setImplementation(m3, (IMP)kami_startMonitoring);
            NSLog(@"[Kami] ✅ Hook CLLocationManager startMonitoringSignificantLocationChanges");
        }

        SEL s4 = NSSelectorFromString(@"startUpdatingHeading");
        Method m4 = class_getInstanceMethod(cls, s4);
        if (m4) {
            orig_startUpdatingHeading = method_getImplementation(m4);
            method_setImplementation(m4, (IMP)kami_startUpdatingHeading);
            NSLog(@"[Kami] ✅ Hook CLLocationManager startUpdatingHeading");
        }
    } else {
        NSLog(@"[Kami] ⚠️ CLLocationManager 不存在");
    }

    // LocationSimulation（系统私有）
    Class simCls = NSClassFromString(@"LocationSimulation");
    if (simCls) {
        SEL sel1 = NSSelectorFromString(@"simulateLocationWithLatitude:longitude:");
        Method sm = class_getInstanceMethod(simCls, sel1);
        if (sm) {
            orig_simulate = (SimulateFunc)method_getImplementation(sm);
            method_setImplementation(sm, (IMP)kami_simulate);
            NSLog(@"[Kami] ✅ Hook LocationSimulation simulateLocation");
        }
    }
}

// ==================== 启动防护 ====================
void KamiGuardStart(void) {
    NSLog(@"[Kami] ===== 启动防护 =====");

    KamiAntiDebug();

    if (KamiCheckFrida()) {
        NSLog(@"[Kami] ⚠️ 检测到 Frida（仅记录）");
    }

    // 立即 hook（不等 dispatch），确保 App 首次定位前已拦截
    KamiInstallLocationHooks();

    NSLog(@"[Kami] 防护已启动（current authorized=%d）", gAuthorized);
}
