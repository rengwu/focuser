#pragma once
#include <ApplicationServices/ApplicationServices.h>

CGWindowID FSWindowID(AXUIElementRef _Nonnull element);
CFArrayRef _Nullable FSCopyDisplaysAndSpaces(void) CF_RETURNS_RETAINED;
CFArrayRef _Nullable FSCopyWindowSpaces(CGWindowID window) CF_RETURNS_RETAINED;
bool FSFrontWindow(pid_t pid, CGWindowID window, bool makeKey);
