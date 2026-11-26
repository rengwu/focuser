#include "PrivateWindowAPI.h"
#include <dlfcn.h>
#include <dispatch/dispatch.h>
#include <stddef.h>

typedef uint32_t (*Connection)(void);
typedef CFArrayRef (*Displays)(uint32_t);
typedef CFArrayRef (*Membership)(uint32_t, uint64_t, CFArrayRef);
typedef AXError (*WindowID)(AXUIElementRef, CGWindowID *);
typedef OSStatus (*FrontWindow)(ProcessSerialNumber *, CGWindowID, uint32_t);
typedef CGError (*PostEventRecord)(ProcessSerialNumber *, uint8_t *);
static Connection connection;
static Displays displays;
static Membership membership;
static WindowID windowID;
static FrontWindow front;
static PostEventRecord postRecord;

static void resolve(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY | RTLD_LOCAL);
        if (library) {
            connection = (Connection)dlsym(library, "CGSMainConnectionID");
            displays = (Displays)dlsym(library, "CGSCopyManagedDisplaySpaces");
            membership = (Membership)dlsym(library, "CGSCopySpacesForWindows");
            front = (FrontWindow)dlsym(library, "_SLPSSetFrontProcessWithOptions");
            postRecord = (PostEventRecord)dlsym(library, "SLPSPostEventRecordTo");
        }
        windowID = (WindowID)dlsym(RTLD_DEFAULT, "_AXUIElementGetWindow");
    });
}

CGWindowID FSWindowID(AXUIElementRef element) {
    resolve();
    CGWindowID id = 0;
    return windowID && windowID(element, &id) == kAXErrorSuccess ? id : 0;
}

CFArrayRef FSCopyDisplaysAndSpaces(void) {
    resolve();
    return connection && displays ? displays(connection()) : NULL;
}

CFArrayRef FSCopyWindowSpaces(CGWindowID window) {
    resolve();
    if (!connection || !membership || !window) return NULL;
    int64_t value = window;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberSInt64Type, &value);
    const void *entry = number;
    CFArrayRef windows = CFArrayCreate(NULL, &entry, 1, &kCFTypeArrayCallBacks);
    CFArrayRef result = membership(connection(), 7, windows);
    CFRelease(windows);
    CFRelease(number);
    return result;
}

// Only the fields needed for a window-directed activation click are set.
// Both locations lie outside the content so the click does not operate a control.
typedef struct {
    uint32_t reservedStart;
    uint32_t length;
    uint32_t mouseEvent;
    uint32_t reservedBeforeLocations;
    CGPoint displayLocation;
    CGPoint windowLocation;
    uint8_t reservedBeforeFlags[10];
    uint16_t flags;
    CGWindowID target;
    uint8_t reservedTail[192];
} WindowActivationRecord;

_Static_assert(sizeof(WindowActivationRecord) == 0x100, "private event record storage");
_Static_assert(offsetof(WindowActivationRecord, displayLocation) == 0x10, "display location offset");
_Static_assert(offsetof(WindowActivationRecord, windowLocation) == 0x20, "window location offset");
_Static_assert(offsetof(WindowActivationRecord, flags) == 0x3a, "event flags offset");
_Static_assert(offsetof(WindowActivationRecord, target) == 0x3c, "window ID offset");

static bool makeWindowKey(ProcessSerialNumber *process, CGWindowID window) {
    const CGPoint offContent = {-32768, -32768};
    WindowActivationRecord down = {
        .length = 0xf8, .mouseEvent = kCGEventLeftMouseDown, .flags = 0x10,
        .displayLocation = offContent, .windowLocation = offContent, .target = window
    };
    WindowActivationRecord up = down;
    up.mouseEvent = kCGEventLeftMouseUp;
    if (postRecord(process, (uint8_t *)&down) != kCGErrorSuccess) return false;
    return postRecord(process, (uint8_t *)&up) == kCGErrorSuccess;
}

bool FSFrontWindow(pid_t pid, CGWindowID window, bool makeKey) {
    resolve();
    ProcessSerialNumber process;
    if (!front || (makeKey && !postRecord) || !window || GetProcessForPID(pid, &process) != noErr) return false;
    // Request a user-initiated switch restricted to the selected window ID.
    if (front(&process, window, 0x200) != noErr) return false;
    return !makeKey || makeWindowKey(&process, window);
}
