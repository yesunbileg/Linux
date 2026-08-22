#ifndef YESKO_HYPRLAND_IPC_H
#define YESKO_HYPRLAND_IPC_H

#include <stdbool.h>
#include <stddef.h>
#include <limits.h>

typedef enum {
    YESKO_HYPR_PROVIDER_UNKNOWN = 0,
    YESKO_HYPR_PROVIDER_LUA,
    YESKO_HYPR_PROVIDER_PLAIN,
} YeskoHyprProvider;

typedef struct {
    char runtime_dir[PATH_MAX];
    char signature[256];
    char wayland_display[128];
    char socket_path[PATH_MAX];
    YeskoHyprProvider provider;
} YeskoHyprSession;

int yesko_hypr_session_resolve(
    YeskoHyprSession *session,
    bool refresh,
    char *error,
    size_t error_size
);

int yesko_hypr_request(
    const YeskoHyprSession *session,
    const char *request,
    char *response,
    size_t response_size,
    char *error,
    size_t error_size
);

int yesko_hypr_action(
    YeskoHyprSession *session,
    const char *action,
    const char *active_class_override,
    bool dry_run,
    char *dry_run_output,
    size_t dry_run_output_size,
    char *error,
    size_t error_size
);

int yesko_hypr_probe(
    YeskoHyprSession *session,
    char *active_class,
    size_t active_class_size,
    char *error,
    size_t error_size
);

#endif
