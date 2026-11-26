// Supervised measurement. Read the target's process and tap states without installing a tap.
#include <ApplicationServices/ApplicationServices.h>
#include <errno.h>
#include <limits.h>
#include <mach/mach_time.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/sysctl.h>
#include <unistd.h>

static double milliseconds(void) {
    static mach_timebase_info_data_t unit;
    if (!unit.denom) mach_timebase_info(&unit);
    return mach_absolute_time() * (double)unit.numer / unit.denom / 1e6;
}

static int stopped(pid_t pid) {
    struct kinfo_proc proc;
    size_t size = sizeof(proc);
    int request[] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (sysctl(request, 4, &proc, &size, NULL, 0) || size != sizeof(proc)) return -1;
    return proc.kp_proc.p_stat == SSTOP;
}

static int enabled(pid_t pid) {
    CGEventTapInformation taps[128];
    uint32_t count = 0;
    if (CGGetEventTapList(128, taps, &count) != kCGErrorSuccess || count > 128) return -1;
    for (uint32_t i = 0; i < count; ++i) {
        if (taps[i].tappingProcess == pid && taps[i].options == kCGEventTapOptionDefault &&
            (taps[i].eventsOfInterest & CGEventMaskBit(kCGEventKeyDown))) return taps[i].enabled;
    }
    return -1;
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    char *end = NULL;
    long parsed = strtol(argv[1], &end, 10);
    if (errno || !end || *end || parsed <= 1 || parsed > INT_MAX) return 2;
    pid_t pid = (pid_t)parsed;
    if (enabled(pid) != 1 || stopped(pid) != 0) {
        fputs("Expected one enabled switcher tap in a running process.\n", stderr);
        return 1;
    }
    fputs("Ready for the supervised stop. Sampling every 10 ms for up to 45 seconds.\n", stderr);
    const double start = milliseconds();
    double suspended = -1, firstKey = -1, disabled = -1, resumed = -1, recovered = -1;
    uint32_t baseline = 0;
    while (milliseconds() - start < 45000) {
        double t = milliseconds();
        int state = stopped(pid), tap = enabled(pid);
        if (state < 0) break;
        if (state && suspended < 0) {
            suspended = t;
            baseline = CGEventSourceCounterForEventType(kCGEventSourceStateHIDSystemState, kCGEventKeyDown);
        }
        if (state && firstKey < 0 && CGEventSourceCounterForEventType(kCGEventSourceStateHIDSystemState, kCGEventKeyDown) != baseline) firstKey = t;
        if (state && tap == 0 && disabled < 0) disabled = t;
        if (!state && suspended >= 0 && resumed < 0) resumed = t;
        if (resumed >= 0 && tap == 1) { recovered = t; break; }
        usleep(10000);
    }
    // -1 means that the corresponding transition could not be observed.
    printf("{\"stopToDisableMs\":%.1f,\"firstSampledKeyDownToDisableMs\":%.1f,\"resumeToEnabledMs\":%.1f}\n",
        disabled >= 0 ? disabled - suspended : -1,
        disabled >= firstKey && firstKey >= 0 ? disabled - firstKey : -1,
        recovered >= 0 ? recovered - resumed : -1);
    return 0;
}
