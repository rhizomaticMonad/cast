#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#import "hex_host.h"

static void test_raise_window_bounds(void) {
    assert(hex_mac_cast_raise_window(0, 0, NULL, 0) == 0);
    assert(hex_mac_cast_raise_window(-1, 0, NULL, 0) == 0);
    const uint8_t empty[] = "";
    assert(hex_mac_cast_raise_window(0, 0, empty, 0) == 0);
    uint8_t huge[300];
    memset(huge, 'a', sizeof(huge));
    assert(hex_mac_cast_raise_window(0, 0, huge, sizeof(huge)) == 0);
    const uint8_t fake[] = "com.example.definitely-not-running-cast-test";
    assert(hex_mac_cast_raise_window(0, 999999, fake, sizeof(fake) - 1) == 0);
}

static void test_power_state_bounds(void) {
    (void)hex_mac_cast_power_state(NULL, 0);
    uint64_t sentinel = 0xDEADBEEFULL;
    (void)hex_mac_cast_power_state(&sentinel, 0);
    assert(sentinel == 0xDEADBEEFULL);
    uint64_t idle_ms = 0;
    uint64_t m1 = hex_mac_cast_power_state(&idle_ms, 1);
    uint64_t m2 = hex_mac_cast_power_state(&idle_ms, 1);
    assert((m1 & ~0x7FULL) == 0);
    assert((m2 & ~0x7FULL) == 0);
}

static void test_list_targets_tsv(void) {
    assert(hex_mac_cast_list_targets(NULL, 0) == 0);
    assert(hex_mac_cast_list_targets(NULL, 1024) == 0);
    uint8_t one = 0x5Au;
    assert(hex_mac_cast_list_targets(&one, 0) == 0);
    assert(one == 0x5Au);
    uint8_t tiny[4] = { 0x5Au, 0x5Au, 0x5Au, 0x5Au };
    assert(hex_mac_cast_list_targets(tiny, sizeof(tiny)) == 0);
    assert(tiny[0] == 0x5Au);

    uint8_t buf[32768];
    memset(buf, 0xAB, sizeof(buf));
    uint64_t n = hex_mac_cast_list_targets(buf, sizeof(buf));
    assert(n <= sizeof(buf));
    assert(memchr(buf, 0, (size_t)n) == NULL);
    pid_t self_pid = getpid();
    uint64_t i = 0;
    while (i < n) {
        uint64_t start = i;
        int tabs = 0;
        while (i < n && buf[i] != '\n') {
            if (buf[i] == '\t') tabs++;
            assert(buf[i] != '\r');
            i++;
        }
        assert(i < n && buf[i] == '\n');
        assert(tabs == 4);
        // Verify self PID is never listed.
        uint64_t p0 = start;
        while (p0 < i && buf[p0] != '\t') p0++;
        p0++;
        char pid_buf[32];
        uint64_t plen = 0;
        while (p0 < i && buf[p0] != '\t' && plen + 1 < sizeof(pid_buf)) {
            pid_buf[plen++] = (char)buf[p0++];
        }
        pid_buf[plen] = '\0';
        assert(strtol(pid_buf, NULL, 10) != (long)self_pid);
        i++;
    }
}

int main(void) {
    @autoreleasepool {
        test_raise_window_bounds();
        test_power_state_bounds();
        test_list_targets_tsv();
    }
    printf("cast_host_tests: ok\n");
    return 0;
}
