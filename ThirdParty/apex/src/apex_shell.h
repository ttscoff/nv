#ifndef APEX_SHELL_H
#define APEX_SHELL_H

#include <stdlib.h>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

/* system() is marked unavailable on iOS, tvOS, and watchOS. Plugin install
 * and external highlighters need a shell, so those calls report failure there. */
#if defined(TARGET_OS_IPHONE) && TARGET_OS_IPHONE && !(defined(TARGET_OS_MACCATALYST) && TARGET_OS_MACCATALYST)
#define APEX_SHELL_AVAILABLE 0
#else
#define APEX_SHELL_AVAILABLE 1
#endif

static inline int apex_run_shell(const char *cmd) {
#if APEX_SHELL_AVAILABLE
    return system(cmd);
#else
    (void)cmd;
    return -1;
#endif
}

#endif
