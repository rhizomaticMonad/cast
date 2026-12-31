// Thin macOS host shims for Cast: AX window raise and power/clamshell/lock/idle state.
// Compiled under -fobjc-arc -O3 -Wall -Wextra -Werror.

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <stdatomic.h>
#import "hex_host.h"

extern AXError _AXUIElementGetWindow(AXUIElementRef element, CGWindowID *outWindowID);

// Pause bitmask values must match src/cast/focus.blood.
static const uint64_t kCastPauseLid = 2ULL;
static const uint64_t kCastPauseScreenSleep = 4ULL;
static const uint64_t kCastPauseLock = 8ULL;
static const uint64_t kCastPauseResigned = 16ULL;
static const uint64_t kCastPauseSystemSleep = 64ULL;

static _Atomic uint64_t g_cast_ws_mask = 0;

static void cast_ensure_power_observers(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNotificationCenter *nc = [[NSWorkspace sharedWorkspace] notificationCenter];
        [nc addObserverForName:NSWorkspaceWillSleepNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_or(&g_cast_ws_mask, kCastPauseSystemSleep);
                    }];
        [nc addObserverForName:NSWorkspaceDidWakeNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_and(&g_cast_ws_mask, ~kCastPauseSystemSleep);
                    }];
        [nc addObserverForName:NSWorkspaceScreensDidSleepNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_or(&g_cast_ws_mask, kCastPauseScreenSleep);
                    }];
        [nc addObserverForName:NSWorkspaceScreensDidWakeNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_and(&g_cast_ws_mask, ~kCastPauseScreenSleep);
                    }];
        [nc addObserverForName:NSWorkspaceSessionDidResignActiveNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_or(&g_cast_ws_mask, kCastPauseResigned);
                    }];
        [nc addObserverForName:NSWorkspaceSessionDidBecomeActiveNotification
                        object:nil
                         queue:nil
                    usingBlock:^(__unused NSNotification *note) {
                        atomic_fetch_and(&g_cast_ws_mask, ~kCastPauseResigned);
                    }];
    });
}

static bool cast_screen_is_locked(void) {
    CFDictionaryRef dict = CGSessionCopyCurrentDictionary();
    if (!dict) return false;
    bool locked = false;
    CFTypeRef val = CFDictionaryGetValue(dict, CFSTR("CGSSessionScreenIsLocked"));
    if (val && CFGetTypeID(val) == CFBooleanGetTypeID()) {
        locked = CFBooleanGetValue((CFBooleanRef)val);
    }
    CFRelease(dict);
    return locked;
}

static bool cast_lid_closed_without_external_display(void) {
    bool clamshell_closed = false;
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if (root != IO_OBJECT_NULL) {
        CFTypeRef prop = IORegistryEntryCreateCFProperty(root, CFSTR("AppleClamshellState"), kCFAllocatorDefault, 0);
        if (prop) {
            if (CFGetTypeID(prop) == CFBooleanGetTypeID()) {
                clamshell_closed = CFBooleanGetValue((CFBooleanRef)prop);
            }
            CFRelease(prop);
        }
        IOObjectRelease(root);
    }
    if (!clamshell_closed) return false;

    uint32_t display_count = 0;
    CGDirectDisplayID displays[16];
    if (CGGetActiveDisplayList(16, displays, &display_count) == kCGErrorSuccess) {
        for (uint32_t i = 0; i < display_count; i++) {
            if (!CGDisplayIsBuiltin(displays[i])) {
                return false;
            }
        }
    }
    return true;
}

static bool cast_ax_raise_wid(pid_t pid, uint64_t target_wid) {
    if (pid <= 0 || target_wid == 0 || !AXIsProcessTrusted()) return false;
    AXUIElementRef app_el = AXUIElementCreateApplication(pid);
    if (!app_el) return false;
    CFArrayRef wins = NULL;
    AXError err = AXUIElementCopyAttributeValue(app_el, kAXWindowsAttribute, (CFTypeRef *)&wins);
    bool raised = false;
    if (err == kAXErrorSuccess && wins) {
        CFIndex n = CFArrayGetCount(wins);
        for (CFIndex i = 0; i < n; i++) {
            AXUIElementRef w = (AXUIElementRef)CFArrayGetValueAtIndex(wins, i);
            CGWindowID wid = 0;
            if (_AXUIElementGetWindow(w, &wid) == kAXErrorSuccess && (uint64_t)wid == target_wid) {
                AXUIElementSetAttributeValue(w, kAXMainAttribute, kCFBooleanTrue);
                AXUIElementPerformAction(w, kAXRaiseAction);
                raised = true;
                break;
            }
        }
        CFRelease(wins);
    }
    CFRelease(app_el);
    return raised;
}

uint64_t hex_mac_cast_raise_window(int64_t pid, uint64_t wid, const uint8_t *bundle, uint64_t bundle_len) {
    @autoreleasepool {
        NSRunningApplication *app = nil;
        if (pid > 0) {
            app = [NSRunningApplication runningApplicationWithProcessIdentifier:(pid_t)pid];
        }
        if (!app && bundle && bundle_len > 0 && bundle_len <= 255) {
            NSString *bid = [[NSString alloc] initWithBytes:bundle length:(NSUInteger)bundle_len encoding:NSUTF8StringEncoding];
            if (bid) {
                NSArray<NSRunningApplication *> *list = [NSRunningApplication runningApplicationsWithBundleIdentifier:bid];
                for (NSRunningApplication *cand in list) {
                    if (!cand.terminated) {
                        app = cand;
                        break;
                    }
                }
            }
        }
        if (!app || app.terminated) return 0;
        pid_t resolved_pid = app.processIdentifier;
        dispatch_block_t work = ^{
            if (wid > 0) {
                (void)cast_ax_raise_wid(resolved_pid, wid);
            }
            [app activateWithOptions:NSApplicationActivateAllWindows];
        };
        if ([NSThread isMainThread]) {
            work();
        } else {
            dispatch_sync(dispatch_get_main_queue(), work);
        }
        return 1;
    }
}

uint64_t hex_mac_cast_power_state(uint64_t *out_idle_ms, uint64_t out_cap) {
    @autoreleasepool {
        cast_ensure_power_observers();
        uint64_t mask = atomic_load(&g_cast_ws_mask);
        if (cast_screen_is_locked()) mask |= kCastPauseLock;
        if (cast_lid_closed_without_external_display()) mask |= kCastPauseLid;
        if (out_idle_ms && out_cap > 0) {
            double idle_s = CGEventSourceSecondsSinceLastEventType(
                kCGEventSourceStateCombinedSessionState,
                kCGAnyInputEventType
            );
            out_idle_ms[0] = (idle_s > 0.0) ? (uint64_t)(idle_s * 1000.0) : 0ULL;
        }
        return mask;
    }
}
