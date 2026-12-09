// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// Watches the configured macOS Hyper modifier chord (default: Command+Control+
// Option+Shift, or the modifier list passed as argv[2] such as OmniWM's
// hyperKeyModifiers = "Control+Option+Command") AND OmniWM's system Hyper
// trigger key (F18, virtual keyCode 79, which OmniWM maps Caps Lock to via
// hidutil). Publishes its held state to OmniShell via:
//   omniwmctl shell set mullion.hyper '{"hyper":true|false}'
//
// The 80 ms hold delay avoids flashing shortcut numbers on fast muscle-memory
// taps (e.g. Hyper+2), while pausing on Hyper smoothly reveals them.
// Uses a listen-only head CGEventTap (0% CPU at rest, seeing F18 before
// OmniWM consumes it) and falls back to polling CGEventSourceFlagsState +
// CGEventSourceKeyState if the tap cannot be created.
//
// Usage: watch-hyper <path-to-omniwmctl> [modifiers]
// Built on demand by widgets/helper/provider.zsh.

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static const CGEventFlags DEFAULT_HYPER_MASK =
    kCGEventFlagMaskCommand | kCGEventFlagMaskControl |
    kCGEventFlagMaskAlternate | kCGEventFlagMaskShift;

static CGEventFlags hyper_mask = DEFAULT_HYPER_MASK;

// OmniWM's systemHyperTrigger remaps Caps Lock (0x700000039) to F18 (0x70000006D,
// macOS virtual keyCode 79 / kVK_F18) via hidutil and swallows it in its own tap.
static const CGKeyCode HYPER_TRIGGER_KEY = 79;

static const double HOLD_DELAY_SEC = 0.08;
static const double POLL_INTERVAL_SEC = 0.025;

static bool contains_ci(const char *haystack, const char *needle) {
    size_t nlen = strlen(needle);
    if (nlen == 0) return false;
    for (const char *p = haystack; *p; p++) {
        size_t i = 0;
        while (i < nlen && p[i] && tolower((unsigned char)p[i]) == tolower((unsigned char)needle[i])) {
            i++;
        }
        if (i == nlen) return true;
    }
    return false;
}

static CGEventFlags parse_modifiers(const char *spec) {
    if (!spec || spec[0] == '\0') return DEFAULT_HYPER_MASK;
    CGEventFlags mask = 0;
    if (contains_ci(spec, "command") || contains_ci(spec, "cmd")) mask |= kCGEventFlagMaskCommand;
    if (contains_ci(spec, "control") || contains_ci(spec, "ctrl")) mask |= kCGEventFlagMaskControl;
    if (contains_ci(spec, "option") || contains_ci(spec, "opt") || contains_ci(spec, "alt")) mask |= kCGEventFlagMaskAlternate;
    if (contains_ci(spec, "shift")) mask |= kCGEventFlagMaskShift;
    return mask ? mask : DEFAULT_HYPER_MASK;
}

static const char *ctl_path = NULL;
static volatile sig_atomic_t running = 1;
static pid_t parent_pid = 0;

static CFMachPortRef event_tap = NULL;
static CFRunLoopTimerRef hold_timer = NULL;
static bool mods_held = false;
static bool trigger_held = false;
static bool hyper_held = false;
static bool published = false;

// One omniwmctl at a time, never waited on: a wedged one must not stall the
// event tap or the watchdog. A state asked for while one is running waits
// in pending_state and goes out when it ends, so the latest state always
// lands last. A child still running after CHILD_TIMEOUT_SEC is killed.
static const double CHILD_TIMEOUT_SEC = 1.0;
static const double PUMP_INTERVAL_SEC = 0.02;
static pid_t child_pid = 0;
static CFAbsoluteTime child_started = 0;
static bool child_killed = false;
static bool has_pending = false;
static bool pending_state = false;
static bool use_run_loop = false;
static CFRunLoopTimerRef pump_timer = NULL;

static void spawn_publish(bool active) {
    char *const argv[] = {
        (char *)ctl_path,
        "shell",
        "set",
        "mullion.hyper",
        active ? "{\"enabled\":true,\"hyper\":true}" : "{\"enabled\":true,\"hyper\":false}",
        NULL,
    };
    posix_spawn_file_actions_t actions;
    if (posix_spawn_file_actions_init(&actions) != 0) return;
    posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);

    pid_t pid = 0;
    if (posix_spawn(&pid, ctl_path, &actions, NULL, argv, environ) == 0 && pid > 0) {
        child_pid = pid;
        child_started = CFAbsoluteTimeGetCurrent();
        child_killed = false;
    }
    posix_spawn_file_actions_destroy(&actions);
}

// Reap the running child without blocking (killing it once it is overdue),
// then start the pending state if there is one. True while work is left.
static bool pump(void) {
    if (child_pid > 0) {
        int status = 0;
        pid_t r = waitpid(child_pid, &status, WNOHANG);
        if (r == child_pid || (r < 0 && errno == ECHILD)) {
            child_pid = 0;
        } else if (!child_killed && CFAbsoluteTimeGetCurrent() - child_started > CHILD_TIMEOUT_SEC) {
            kill(child_pid, SIGKILL);
            child_killed = true;
        }
    }
    if (child_pid == 0 && has_pending) {
        has_pending = false;
        spawn_publish(pending_state);
    }
    return child_pid > 0 || has_pending;
}

static void on_pump_timer(CFRunLoopTimerRef timer, void *info) {
    (void)timer;
    (void)info;
    if (!pump() && pump_timer) {
        CFRunLoopTimerInvalidate(pump_timer);
        CFRelease(pump_timer);
        pump_timer = NULL;
    }
}

static void publish_state(bool active) {
    pending_state = active;
    has_pending = true;
    if (pump() && use_run_loop && !pump_timer) {
        pump_timer = CFRunLoopTimerCreate(kCFAllocatorDefault,
            CFAbsoluteTimeGetCurrent() + PUMP_INTERVAL_SEC, PUMP_INTERVAL_SEC, 0, 0, on_pump_timer, NULL);
        if (pump_timer) CFRunLoopAddTimer(CFRunLoopGetMain(), pump_timer, kCFRunLoopCommonModes);
    }
}

// At exit: let the last state go out, for at most two child timeouts.
static void drain(void) {
    CFAbsoluteTime until = CFAbsoluteTimeGetCurrent() + 2 * CHILD_TIMEOUT_SEC + 0.1;
    while (pump() && CFAbsoluteTimeGetCurrent() < until) {
        usleep(10000);
    }
}

static void cancel_hold_timer(void) {
    if (hold_timer) {
        CFRunLoopTimerInvalidate(hold_timer);
        CFRelease(hold_timer);
        hold_timer = NULL;
    }
}

static void on_hold_timer(CFRunLoopTimerRef timer, void *info) {
    (void)timer;
    (void)info;
    cancel_hold_timer();
    if (hyper_held && !published) {
        published = true;
        publish_state(true);
    }
}

static void update_tap_state(bool held) {
    if (held && !hyper_held) {
        hyper_held = true;
        cancel_hold_timer();
        CFAbsoluteTime fire_at = CFAbsoluteTimeGetCurrent() + HOLD_DELAY_SEC;
        hold_timer = CFRunLoopTimerCreate(kCFAllocatorDefault, fire_at, 0, 0, 0, on_hold_timer, NULL);
        if (hold_timer) {
            CFRunLoopAddTimer(CFRunLoopGetMain(), hold_timer, kCFRunLoopCommonModes);
        }
    } else if (!held && hyper_held) {
        hyper_held = false;
        cancel_hold_timer();
        if (published) {
            published = false;
            publish_state(false);
        }
    }
}

static CGEventRef on_event(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *info) {
    (void)proxy;
    (void)info;
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        if (event_tap) CGEventTapEnable(event_tap, true);
        // Events missed while disabled (a key-up, say) would leave Hyper
        // shown: read the keyboard's state now instead.
        CGEventFlags flags = CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState);
        mods_held = (flags & hyper_mask) == hyper_mask;
        trigger_held = CGEventSourceKeyState(kCGEventSourceStateCombinedSessionState, HYPER_TRIGGER_KEY);
        update_tap_state(mods_held || trigger_held);
        return event;
    }
    if (type == kCGEventFlagsChanged) {
        CGEventFlags flags = CGEventGetFlags(event);
        mods_held = (flags & hyper_mask) == hyper_mask;
        update_tap_state(mods_held || trigger_held);
    } else if (type == kCGEventKeyDown || type == kCGEventKeyUp) {
        CGKeyCode key = (CGKeyCode)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
        if (key == HYPER_TRIGGER_KEY) {
            trigger_held = (type == kCGEventKeyDown);
            update_tap_state(mods_held || trigger_held);
        }
    }
    return event;
}

static void on_watchdog(CFRunLoopTimerRef timer, void *info) {
    (void)timer;
    (void)info;
    if (!running || getppid() != parent_pid) {
        CFRunLoopStop(CFRunLoopGetMain());
    }
}

static void on_signal(int sig) {
    (void)sig;
    running = 0;
}

static void run_polling_fallback(void) {
    CFAbsoluteTime held_since = 0;
    while (running && getppid() == parent_pid) {
        pump();
        CGEventFlags flags = CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState);
        bool held = ((flags & hyper_mask) == hyper_mask)
            || CGEventSourceKeyState(kCGEventSourceStateCombinedSessionState, HYPER_TRIGGER_KEY);
        if (held) {
            CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
            if (held_since == 0) held_since = now;
            if (!published && now - held_since >= HOLD_DELAY_SEC) {
                published = true;
                publish_state(true);
            }
        } else {
            held_since = 0;
            if (published) {
                published = false;
                publish_state(false);
            }
        }
        usleep((useconds_t)(POLL_INTERVAL_SEC * 1e6));
    }
}

int main(int argc, char **argv) {
    if (argc < 2 || argv[1][0] == '\0') {
        fprintf(stderr, "usage: watch-hyper <path-to-omniwmctl> [modifiers]\n");
        return 64;
    }
    ctl_path = argv[1];
    if (argc >= 3) {
        hyper_mask = parse_modifiers(argv[2]);
    }
    parent_pid = getppid();

    // No SA_RESTART: a signal ends a sleep at once.
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sigemptyset(&sa.sa_mask);
    sa.sa_handler = on_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);
    sa.sa_handler = SIG_IGN;
    sigaction(SIGPIPE, &sa, NULL);

    event_tap = CGEventTapCreate(
        kCGSessionEventTap,
        kCGHeadInsertEventTap,
        kCGEventTapOptionListenOnly,
        CGEventMaskBit(kCGEventFlagsChanged) | CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventKeyUp),
        on_event,
        NULL);

    if (event_tap) {
        use_run_loop = true;
        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, event_tap, 0);
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CGEventTapEnable(event_tap, true);

        CFRunLoopTimerRef watchdog = CFRunLoopTimerCreate(
            kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 0.5, 0.5, 0, 0, on_watchdog, NULL);
        CFRunLoopAddTimer(CFRunLoopGetMain(), watchdog, kCFRunLoopCommonModes);

        CFRunLoopRun();

        CFRunLoopTimerInvalidate(watchdog);
        CFRelease(watchdog);
        cancel_hold_timer();
        if (pump_timer) {
            CFRunLoopTimerInvalidate(pump_timer);
            CFRelease(pump_timer);
            pump_timer = NULL;
        }
        use_run_loop = false;
        CFMachPortInvalidate(event_tap);
        CFRelease(source);
        CFRelease(event_tap);
        event_tap = NULL;
    } else {
        run_polling_fallback();
    }

    if (published) {
        publish_state(false);
    }
    drain();
    return 0;
}
