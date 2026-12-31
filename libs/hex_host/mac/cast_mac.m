// Thin macOS host shims for Cast: off-main AX window raise, zero-Screen-Recording
// running-app/window target discovery, and power/clamshell/lock/idle state.
// Compiled under -fobjc-arc -O3 -Wall -Wextra -Werror.

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <stdatomic.h>
#import <stdio.h>
#import <string.h>
#import <unistd.h>
#import "hex_host.h"

// Private AppKit/Accessibility SPI mapping an AXUIElement window to its CGWindowID.
// No public API exists on macOS 15 for correlating AX windows to CGWindowList entries.
extern AXError _AXUIElementGetWindow(AXUIElementRef element, CGWindowID *outWindowID);

// Pause bitmask values must match src/cast/focus.blood.
static const uint64_t kCastPauseLid = 2ULL;
static const uint64_t kCastPauseScreenSleep = 4ULL;
static const uint64_t kCastPauseLock = 8ULL;
static const uint64_t kCastPauseResigned = 16ULL;
static const uint64_t kCastPauseSystemSleep = 64ULL;

static _Atomic uint64_t g_cast_ws_mask = 0;

static dispatch_queue_t cast_ax_queue(void) {
    static dispatch_queue_t q = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(
            DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0
        );
        q = dispatch_queue_create("com.kitlangton.blood-hex.cast-ax", attr);
    });
    return q;
}

// Requires a running main NSRunLoop/CFRunLoop to deliver NSWorkspace notifications.
// Headless callers without a run loop still receive active lock, lid, and idle polling.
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
    AXUIElementSetMessagingTimeout(app_el, 0.05f);
    CFArrayRef wins = NULL;
    AXError err = AXUIElementCopyAttributeValue(app_el, kAXWindowsAttribute, (CFTypeRef *)&wins);
    bool raised = false;
    if (err == kAXErrorSuccess && wins) {
        CFIndex n = CFArrayGetCount(wins);
        for (CFIndex i = 0; i < n; i++) {
            AXUIElementRef w = (AXUIElementRef)CFArrayGetValueAtIndex(wins, i);
            AXUIElementSetMessagingTimeout(w, 0.05f);
            CGWindowID wid = 0;
            if (_AXUIElementGetWindow(w, &wid) == kAXErrorSuccess && (uint64_t)wid == target_wid) {
                CFTypeRef min_val = NULL;
                if (AXUIElementCopyAttributeValue(w, kAXMinimizedAttribute, &min_val) == kAXErrorSuccess && min_val) {
                    if (CFGetTypeID(min_val) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)min_val)) {
                        AXUIElementSetAttributeValue(w, kAXMinimizedAttribute, kCFBooleanFalse);
                    }
                    CFRelease(min_val);
                }
                AXUIElementSetAttributeValue(w, kAXMainAttribute, kCFBooleanTrue);
                raised = (AXUIElementPerformAction(w, kAXRaiseAction) == kAXErrorSuccess);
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
        if (wid > 0) {
            // Never block the main event loop on cross-process AX IPC.
            dispatch_async(cast_ax_queue(), ^{
                (void)cast_ax_raise_wid(resolved_pid, wid);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!app.terminated) {
                        [app activateWithOptions:0];
                    }
                });
            });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!app.terminated) {
                    [app unhide];
                    [app activateWithOptions:NSApplicationActivateAllWindows];
                }
            });
        }
        return 1;
    }
}

static NSString *cast_sanitize_tsv(NSString *s) {
    if (!s || s.length == 0) return @"";
    NSString *clean = [s stringByReplacingOccurrencesOfString:@"\t" withString:@" "];
    clean = [clean stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    clean = [clean stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return clean;
}

static bool cast_append_line(uint8_t *out, uint64_t out_cap, uint64_t *written,
                             uint64_t wid, int64_t pid, NSString *bid, NSString *app_name, NSString *title) {
    const char *b = [cast_sanitize_tsv(bid) UTF8String] ?: "";
    const char *a = [cast_sanitize_tsv(app_name) UTF8String] ?: "";
    const char *t = [cast_sanitize_tsv(title) UTF8String] ?: "";
    char line[2048];
    int n = snprintf(line, sizeof(line), "%llu\t%lld\t%s\t%s\t%s\n",
                     (unsigned long long)wid, (long long)pid, b, a, t);
    if (n <= 0 || (size_t)n >= sizeof(line)) return true;
    if ((uint64_t)n > out_cap - *written) return false;
    memcpy(out + *written, line, (size_t)n);
    *written += (uint64_t)n;
    return true;
}

// Emits 5-column TSV: wid\tpid\tbundle_id\tapp_name\ttitle\n.
// Works with zero Screen Recording permission (titles are enriched only when already authorized).
uint64_t hex_mac_cast_list_targets(uint8_t *out, uint64_t out_cap) {
    if (!out || out_cap == 0) return 0;
    @autoreleasepool {
        pid_t self_pid = getpid();
        BOOL has_screen_cap = CGPreflightScreenCaptureAccess();
        NSMutableDictionary<NSNumber *, NSRunningApplication *> *apps_by_pid = [NSMutableDictionary dictionary];
        NSMutableArray<NSRunningApplication *> *regular_apps = [NSMutableArray array];
        for (NSRunningApplication *ra in [[NSWorkspace sharedWorkspace] runningApplications]) {
            if (ra.terminated || ra.processIdentifier <= 0 || ra.processIdentifier == self_pid) continue;
            if (ra.activationPolicy != NSApplicationActivationPolicyRegular) continue;
            apps_by_pid[@(ra.processIdentifier)] = ra;
            [regular_apps addObject:ra];
        }

        NSMutableSet<NSNumber *> *emitted_pids = [NSMutableSet set];
        uint64_t written = 0;
        CFArrayRef list = CGWindowListCopyWindowInfo(
            kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements,
            kCGNullWindowID
        );
        if (list) {
            CFIndex n = CFArrayGetCount(list);
            for (CFIndex i = 0; i < n; i++) {
                CFDictionaryRef d = (CFDictionaryRef)CFArrayGetValueAtIndex(list, i);
                if (!d || CFGetTypeID(d) != CFDictionaryGetTypeID()) continue;
                int layer = 0;
                CFNumberRef lnum = CFDictionaryGetValue(d, kCGWindowLayer);
                if (!lnum || !CFNumberGetValue(lnum, kCFNumberIntType, &layer) || layer != 0) continue;
                int64_t pid = 0;
                CFNumberRef pnum = CFDictionaryGetValue(d, kCGWindowOwnerPID);
                if (!pnum || !CFNumberGetValue(pnum, kCFNumberSInt64Type, &pid) || pid <= 0 || (pid_t)pid == self_pid) continue;
                int64_t wid = 0;
                CFNumberRef wnum = CFDictionaryGetValue(d, kCGWindowNumber);
                if (!wnum || !CFNumberGetValue(wnum, kCFNumberSInt64Type, &wid) || wid <= 0) continue;
                CFDictionaryRef bounds = CFDictionaryGetValue(d, kCGWindowBounds);
                CGRect rc = CGRectZero;
                if (!bounds || !CGRectMakeWithDictionaryRepresentation(bounds, &rc) || rc.size.width < 20.0 || rc.size.height < 20.0) continue;

                NSNumber *p_key = @((pid_t)pid);
                NSRunningApplication *ra = apps_by_pid[p_key];
                if (!ra) continue;
                NSString *bid = ra.bundleIdentifier ?: @"";
                NSString *owner = ra.localizedName ?: @"";
                if (owner.length == 0) {
                    CFStringRef ow = CFDictionaryGetValue(d, kCGWindowOwnerName);
                    if (ow && CFGetTypeID(ow) == CFStringGetTypeID()) owner = (__bridge NSString *)ow;
                }
                if (owner.length == 0) continue;
                NSString *title = @"";
                if (has_screen_cap) {
                    CFStringRef tw = CFDictionaryGetValue(d, kCGWindowName);
                    if (tw && CFGetTypeID(tw) == CFStringGetTypeID()) title = (__bridge NSString *)tw;
                }
                if (!cast_append_line(out, out_cap, &written, (uint64_t)wid, pid, bid, owner, title)) {
                    CFRelease(list);
                    return written;
                }
                [emitted_pids addObject:p_key];
            }
            CFRelease(list);
        }

        // Append regular running apps without a visible layer-0 window (hidden, minimized, other Space).
        for (NSRunningApplication *ra in regular_apps) {
            NSNumber *p_key = @(ra.processIdentifier);
            if ([emitted_pids containsObject:p_key]) continue;
            NSString *name = ra.localizedName ?: @"";
            if (name.length == 0) continue;
            NSString *bid = ra.bundleIdentifier ?: @"";
            if (!cast_append_line(out, out_cap, &written, 0ULL, (int64_t)ra.processIdentifier, bid, name, @"")) {
                break;
            }
        }
        return written;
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
