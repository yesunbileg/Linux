#define _POSIX_C_SOURCE 200809L

#include "hyprland_ipc.h"

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <pwd.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <sys/types.h>
#include <unistd.h>

#define YESKO_IPC_TIMEOUT_US 100000
#define YESKO_RESPONSE_SIZE 65536

static void set_error(char *error, size_t size, const char *format, ...) {
    if (error == NULL || size == 0) {
        return;
    }
    va_list arguments;
    va_start(arguments, format);
    (void)vsnprintf(error, size, format, arguments);
    va_end(arguments);
}

static bool safe_token(const char *value) {
    if (value == NULL || value[0] == '\0') {
        return false;
    }
    for (const unsigned char *cursor = (const unsigned char *)value; *cursor; cursor++) {
        if (!isalnum(*cursor) && *cursor != '_' && *cursor != '-' && *cursor != '.') {
            return false;
        }
    }
    return true;
}

static bool socket_ready(const char *path) {
    struct stat status;
    return path != NULL && path[0] != '\0' && stat(path, &status) == 0 &&
        S_ISSOCK(status.st_mode);
}

static YeskoHyprProvider provider_from_string(const char *value) {
    if (value != NULL && strcmp(value, "lua") == 0) {
        return YESKO_HYPR_PROVIDER_LUA;
    }
    if (value != NULL && strcmp(value, "plain") == 0) {
        return YESKO_HYPR_PROVIDER_PLAIN;
    }
    return YESKO_HYPR_PROVIDER_UNKNOWN;
}

static int copy_text(
    char *target,
    size_t target_size,
    const char *value,
    char *error,
    size_t error_size
) {
    if (value == NULL || snprintf(target, target_size, "%s", value) >= (int)target_size) {
        set_error(error, error_size, "Hyprland session value is too long");
        return -1;
    }
    return 0;
}

static int runtime_directory(
    char *target,
    size_t target_size,
    char *error,
    size_t error_size
) {
    const char *runtime = getenv("XDG_RUNTIME_DIR");
    char fallback[64];
    if (runtime == NULL || runtime[0] == '\0') {
        if (snprintf(fallback, sizeof(fallback), "/run/user/%u", (unsigned)getuid()) >=
            (int)sizeof(fallback)) {
            set_error(error, error_size, "Could not construct XDG_RUNTIME_DIR");
            return -1;
        }
        runtime = fallback;
    }
    if (runtime[0] != '/') {
        set_error(error, error_size, "XDG_RUNTIME_DIR is not absolute");
        return -1;
    }
    return copy_text(target, target_size, runtime, error, error_size);
}

static int candidate_socket_path(
    const char *runtime,
    const char *signature,
    char *target,
    size_t target_size,
    char *error,
    size_t error_size
) {
    const char *override = getenv("YESKO_HYPRLAND_SOCKET");
    const int written = override != NULL && override[0] != '\0'
        ? snprintf(target, target_size, "%s", override)
        : snprintf(target, target_size, "%s/hypr/%s/.socket.sock", runtime, signature);
    if (written < 0 || written >= (int)target_size) {
        set_error(error, error_size, "Hyprland IPC socket path is too long");
        return -1;
    }
    return 0;
}

static int use_candidate(
    YeskoHyprSession *session,
    const char *signature,
    const char *display,
    char *error,
    size_t error_size
) {
    char socket_path[PATH_MAX];
    if (!safe_token(signature) ||
        (display != NULL && display[0] != '\0' && !safe_token(display))) {
        return -1;
    }
    if (candidate_socket_path(
            session->runtime_dir,
            signature,
            socket_path,
            sizeof(socket_path),
            error,
            error_size
        ) != 0 || !socket_ready(socket_path)) {
        return -1;
    }
    if (copy_text(
            session->signature,
            sizeof(session->signature),
            signature,
            error,
            error_size
        ) != 0 ||
        copy_text(
            session->wayland_display,
            sizeof(session->wayland_display),
            display == NULL ? "" : display,
            error,
            error_size
        ) != 0 ||
        copy_text(
            session->socket_path,
            sizeof(session->socket_path),
            socket_path,
            error,
            error_size
        ) != 0) {
        return -1;
    }
    session->provider = provider_from_string(getenv("YESKO_HYPRLAND_CONFIG_PROVIDER"));
    return 0;
}

static int cache_path(
    const char *runtime,
    char *target,
    size_t target_size,
    char *error,
    size_t error_size
) {
    const char *override = getenv("YESKO_HYPRLAND_ENV_FILE");
    const int written = override != NULL && override[0] != '\0'
        ? snprintf(target, target_size, "%s", override)
        : snprintf(target, target_size, "%s/yesko/hyprland-session.env", runtime);
    if (written < 0 || written >= (int)target_size) {
        set_error(error, error_size, "Hyprland session cache path is too long");
        return -1;
    }
    return 0;
}

static int load_cache(
    YeskoHyprSession *session,
    char *error,
    size_t error_size
) {
    char path[PATH_MAX];
    if (cache_path(session->runtime_dir, path, sizeof(path), error, error_size) != 0) {
        return -1;
    }
    FILE *file = fopen(path, "r");
    if (file == NULL) {
        return -1;
    }

    char signature[sizeof(session->signature)] = {0};
    char display[sizeof(session->wayland_display)] = {0};
    char provider[16] = {0};
    char line[PATH_MAX + 64];
    while (fgets(line, sizeof(line), file) != NULL) {
        char *newline = strchr(line, '\n');
        if (newline != NULL) {
            *newline = '\0';
        }
        char *equals = strchr(line, '=');
        if (equals == NULL) {
            continue;
        }
        *equals = '\0';
        const char *value = equals + 1;
        if (strcmp(line, "HYPRLAND_INSTANCE_SIGNATURE") == 0) {
            (void)snprintf(signature, sizeof(signature), "%s", value);
        } else if (strcmp(line, "WAYLAND_DISPLAY") == 0) {
            (void)snprintf(display, sizeof(display), "%s", value);
        } else if (strcmp(line, "YESKO_HYPRLAND_CONFIG_PROVIDER") == 0) {
            (void)snprintf(provider, sizeof(provider), "%s", value);
        }
    }
    fclose(file);
    if (use_candidate(session, signature, display, error, error_size) != 0) {
        return -1;
    }
    session->provider = provider_from_string(provider);
    return 0;
}

static int discover_socket(
    YeskoHyprSession *session,
    char *error,
    size_t error_size
) {
    char directory_path[PATH_MAX];
    if (snprintf(
            directory_path,
            sizeof(directory_path),
            "%s/hypr",
            session->runtime_dir
        ) >= (int)sizeof(directory_path)) {
        set_error(error, error_size, "Hyprland runtime directory path is too long");
        return -1;
    }

    DIR *directory = opendir(directory_path);
    if (directory == NULL) {
        set_error(error, error_size, "Could not open %s: %s", directory_path, strerror(errno));
        return -1;
    }
    char selected[sizeof(session->signature)] = {0};
    int matches = 0;
    struct dirent *entry;
    while ((entry = readdir(directory)) != NULL) {
        if (entry->d_name[0] == '.' || !safe_token(entry->d_name)) {
            continue;
        }
        char path[PATH_MAX];
        if (snprintf(
                path,
                sizeof(path),
                "%s/%s/.socket.sock",
                directory_path,
                entry->d_name
            ) >= (int)sizeof(path) || !socket_ready(path)) {
            continue;
        }
        matches++;
        if (matches == 1) {
            (void)snprintf(selected, sizeof(selected), "%s", entry->d_name);
        }
    }
    closedir(directory);
    if (matches != 1) {
        set_error(error, error_size, "Expected one active Hyprland IPC socket, found %d", matches);
        return -1;
    }
    return use_candidate(session, selected, "", error, error_size);
}

int yesko_hypr_session_resolve(
    YeskoHyprSession *session,
    bool refresh,
    char *error,
    size_t error_size
) {
    if (session == NULL) {
        set_error(error, error_size, "Hyprland session output is missing");
        return -1;
    }
    YeskoHyprSession candidate = {0};
    if (runtime_directory(
            candidate.runtime_dir,
            sizeof(candidate.runtime_dir),
            error,
            error_size
        ) != 0) {
        return -1;
    }

    if (!refresh) {
        const char *signature = getenv("HYPRLAND_INSTANCE_SIGNATURE");
        const char *display = getenv("WAYLAND_DISPLAY");
        if (use_candidate(&candidate, signature, display, error, error_size) == 0) {
            if (candidate.provider == YESKO_HYPR_PROVIDER_UNKNOWN) {
                YeskoHyprSession cached = {0};
                char cache_error[256] = {0};
                (void)copy_text(
                    cached.runtime_dir,
                    sizeof(cached.runtime_dir),
                    candidate.runtime_dir,
                    cache_error,
                    sizeof(cache_error)
                );
                if (load_cache(&cached, cache_error, sizeof(cache_error)) == 0 &&
                    strcmp(cached.socket_path, candidate.socket_path) == 0) {
                    candidate.provider = cached.provider;
                }
            }
            *session = candidate;
            return 0;
        }
    }
    if (load_cache(&candidate, error, error_size) == 0) {
        *session = candidate;
        return 0;
    }
    if (discover_socket(&candidate, error, error_size) == 0) {
        *session = candidate;
        return 0;
    }
    return -1;
}

static int hypr_request_with_status(
    const YeskoHyprSession *session,
    const char *request,
    char *response,
    size_t response_size,
    char *error,
    size_t error_size,
    bool *request_sent
) {
    if (request_sent != NULL) {
        *request_sent = false;
    }
    if (session == NULL || request == NULL || response == NULL || response_size < 2) {
        set_error(error, error_size, "Invalid Hyprland IPC request arguments");
        return -1;
    }
    const int socket_fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (socket_fd < 0) {
        set_error(error, error_size, "Could not create Hyprland IPC socket: %s", strerror(errno));
        return -1;
    }
    struct timeval timeout = {
        .tv_sec = 0,
        .tv_usec = YESKO_IPC_TIMEOUT_US,
    };
    (void)setsockopt(socket_fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    (void)setsockopt(socket_fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));

    struct sockaddr_un address = {0};
    address.sun_family = AF_UNIX;
    if (snprintf(
            address.sun_path,
            sizeof(address.sun_path),
            "%s",
            session->socket_path
        ) >= (int)sizeof(address.sun_path)) {
        set_error(error, error_size, "Hyprland IPC socket path exceeds sockaddr_un");
        close(socket_fd);
        return -1;
    }
    if (connect(socket_fd, (struct sockaddr *)&address, sizeof(address)) != 0) {
        set_error(error, error_size, "Could not connect to Hyprland IPC: %s", strerror(errno));
        close(socket_fd);
        return -1;
    }

    size_t sent = 0;
    const size_t request_size = strlen(request);
    while (sent < request_size) {
        const ssize_t count = send(socket_fd, request + sent, request_size - sent, MSG_NOSIGNAL);
        if (count <= 0) {
            set_error(error, error_size, "Could not write Hyprland IPC request: %s", strerror(errno));
            close(socket_fd);
            return -1;
        }
        sent += (size_t)count;
    }
    (void)shutdown(socket_fd, SHUT_WR);
    if (request_sent != NULL) {
        *request_sent = true;
    }

    size_t used = 0;
    while (used + 1 < response_size) {
        const ssize_t count = recv(socket_fd, response + used, response_size - used - 1, 0);
        if (count == 0) {
            break;
        }
        if (count < 0) {
            set_error(error, error_size, "Could not read Hyprland IPC response: %s", strerror(errno));
            close(socket_fd);
            return -1;
        }
        used += (size_t)count;
    }
    close(socket_fd);
    response[used] = '\0';
    if (used + 1 == response_size) {
        set_error(error, error_size, "Hyprland IPC response exceeded the buffer");
        return -1;
    }
    return 0;
}

int yesko_hypr_request(
    const YeskoHyprSession *session,
    const char *request,
    char *response,
    size_t response_size,
    char *error,
    size_t error_size
) {
    return hypr_request_with_status(
        session,
        request,
        response,
        response_size,
        error,
        error_size,
        NULL
    );
}

static int detect_provider(
    YeskoHyprSession *session,
    char *error,
    size_t error_size
) {
    if (session->provider != YESKO_HYPR_PROVIDER_UNKNOWN) {
        return 0;
    }
    char response[YESKO_RESPONSE_SIZE];
    if (yesko_hypr_request(
            session,
            "/systeminfo",
            response,
            sizeof(response),
            error,
            error_size
        ) != 0) {
        return -1;
    }
    session->provider = strstr(response, "configProvider: lua") != NULL
        ? YESKO_HYPR_PROVIDER_LUA
        : YESKO_HYPR_PROVIDER_PLAIN;
    return 0;
}

static int active_window_class(
    YeskoHyprSession *session,
    const char *expected_window,
    char *window_class,
    size_t window_class_size,
    char *error,
    size_t error_size
) {
    char response[YESKO_RESPONSE_SIZE];
    if (yesko_hypr_request(
            session,
            "/activewindow",
            response,
            sizeof(response),
            error,
            error_size
        ) != 0) {
        return -1;
    }
    if (expected_window && *expected_window) {
        const char *address = response;
        if (strncmp(address, "Window ", 7) != 0) {
            set_error(error, error_size, "Target window is no longer active"); return -1;
        }
        address += 7;
        if (strncmp(address, "0x", 2) == 0) address += 2;
        size_t length = strspn(address, "0123456789abcdefABCDEF");
        if (strlen(expected_window + 2) != length ||
            strncasecmp(address, expected_window + 2, length) != 0 ||
            !isspace((unsigned char)address[length])) {
            set_error(error, error_size, "Target window is no longer active"); return -1;
        }
    }
    char *save = NULL;
    for (char *line = strtok_r(response, "\n", &save); line != NULL;
         line = strtok_r(NULL, "\n", &save)) {
        while (isspace((unsigned char)*line)) {
            line++;
        }
        const char *prefix = NULL;
        if (strncmp(line, "class:", 6) == 0) {
            prefix = line + 6;
        } else if (strncmp(line, "initialClass:", 13) == 0) {
            prefix = line + 13;
        }
        if (prefix == NULL) {
            continue;
        }
        while (isspace((unsigned char)*prefix)) {
            prefix++;
        }
        if (prefix[0] != '\0') {
            return copy_text(window_class, window_class_size, prefix, error, error_size);
        }
    }
    set_error(error, error_size, "Active Hyprland window class is unavailable");
    return -1;
}

static bool terminal_class(const char *window_class) {
    static const char *classes[] = {
        "kitty",
        "foot",
        "alacritty",
        "org.wezfurlong.wezterm",
        "com.mitchellh.ghostty",
    };
    for (size_t index = 0; index < sizeof(classes) / sizeof(classes[0]); index++) {
        if (strcasecmp(window_class, classes[index]) == 0) {
            return true;
        }
    }
    return false;
}

typedef struct {
    const char *mods;
    const char *key;
    bool terminal_aware;
} ActionMapping;

static int action_mapping(
    const char *action,
    ActionMapping *mapping,
    char *error,
    size_t error_size
) {
    if (strcmp(action, "back") == 0) {
        *mapping = (ActionMapping){.mods = "ALT", .key = "Left", .terminal_aware = false};
    } else if (strcmp(action, "forward") == 0) {
        *mapping = (ActionMapping){.mods = "ALT", .key = "Right", .terminal_aware = false};
    } else if (strcmp(action, "enter") == 0) {
        *mapping = (ActionMapping){.mods = "", .key = "Return", .terminal_aware = false};
    } else if (strcmp(action, "copy") == 0) {
        *mapping = (ActionMapping){.mods = "CTRL", .key = "C", .terminal_aware = true};
    } else if (strcmp(action, "paste-image") == 0) {
        /* Image-aware terminal applications read binary clipboard data themselves. */
        *mapping = (ActionMapping){.mods = "CTRL", .key = "V", .terminal_aware = false};
    } else if (strcmp(action, "paste") == 0) {
        *mapping = (ActionMapping){.mods = "CTRL", .key = "V", .terminal_aware = true};
    } else {
        set_error(error, error_size, "Unknown shortcut action: %s", action);
        return -1;
    }
    return 0;
}

static int dispatch_action_once(
    YeskoHyprSession *session,
    const char *action,
    const char *active_class_override,
    bool dry_run,
    char *dry_run_output,
    size_t dry_run_output_size,
    char *error,
    size_t error_size,
    bool *dispatch_sent
) {
    if (dispatch_sent != NULL) {
        *dispatch_sent = false;
    }
    ActionMapping mapping;
    if (action_mapping(action, &mapping, error, error_size) != 0) {
        return -1;
    }
    const char *mods = mapping.mods;
    const char *target = dry_run ? NULL : getenv("YESKO_HOTKEY_TARGET");
    if (target && !*target) target = NULL;
    if (target && (strncmp(target, "0x", 2) || strlen(target) < 3 || strlen(target) > 18 ||
        strspn(target + 2, "0123456789abcdefABCDEF") != strlen(target + 2) ||
        strcmp(target, "0x0") == 0)) {
        set_error(error, error_size, "Invalid target window"); return -1;
    }
    char discovered_class[256] = {0};
    if (target || (mapping.terminal_aware && (!active_class_override || !*active_class_override))) {
        if (active_window_class(session, target, discovered_class,
                sizeof(discovered_class), error, error_size) != 0) return -1;
    }
    if (mapping.terminal_aware) {
        const char *window_class = discovered_class[0] ? discovered_class : active_class_override;
        if (terminal_class(window_class)) mods = "CTRL SHIFT";
    }
    if (dry_run) {
        if (dry_run_output == NULL || dry_run_output_size == 0 ||
            snprintf(dry_run_output, dry_run_output_size, "%s,%s", mods, mapping.key) >=
                (int)dry_run_output_size) {
            set_error(error, error_size, "Dry-run action output buffer is too small");
            return -1;
        }
        return 0;
    }
    if (detect_provider(session, error, error_size) != 0) {
        return -1;
    }

    char request[512];
    // XKB physical C/V codes bypass the active-layout keysym resolver.
    const char *key = mapping.key;
    if (session->provider == YESKO_HYPR_PROVIDER_LUA) {
        if (strcmp(key, "C") == 0) key = "code:54";
        if (strcmp(key, "V") == 0) key = "code:55";
    }
    int written;
    if (session->provider == YESKO_HYPR_PROVIDER_LUA) {
        if (target) {
            written = snprintf(request, sizeof(request),
                "/dispatch hl.dsp.send_shortcut({ mods = \"%s\", key = \"%s\", window = \"address:%s\" })",
                mods, key, target);
        } else {
            written = snprintf(request, sizeof(request),
                "/dispatch hl.dsp.send_shortcut({ mods = \"%s\", key = \"%s\" })", mods, key);
        }
    } else if (target) {
        written = snprintf(request, sizeof(request), "/dispatch sendshortcut %s, %s, address:%s", mods, key, target);
    } else {
        written = snprintf(request, sizeof(request), "/dispatch sendshortcut %s, %s, activewindow", mods, key);
    }
    if (written < 0 || written >= (int)sizeof(request)) {
        set_error(error, error_size, "Hyprland dispatch request is too long");
        return -1;
    }
    char response[4096];
    bool request_sent = false;
    if (hypr_request_with_status(
            session,
            request,
            response,
            sizeof(response),
            error,
            error_size,
            &request_sent
        ) != 0) {
        if (dispatch_sent != NULL) {
            *dispatch_sent = request_sent;
        }
        if (request_sent) {
            /* The compositor received the full action request. A missing reply
             * is not permission to emit the shortcut a second time. */
            if (error != NULL && error_size > 0) {
                error[0] = '\0';
            }
            return 0;
        }
        return -1;
    }
    if (dispatch_sent != NULL) {
        *dispatch_sent = true;
    }
    if (strncmp(response, "ok", 2) != 0) {
        set_error(error, error_size, "Hyprland rejected shortcut dispatch: %.240s", response);
        return -1;
    }
    return 0;
}

int yesko_hypr_action(
    YeskoHyprSession *session,
    const char *action,
    const char *active_class_override,
    bool dry_run,
    char *dry_run_output,
    size_t dry_run_output_size,
    char *error,
    size_t error_size
) {
    if (session == NULL || action == NULL) {
        set_error(error, error_size, "Shortcut action arguments are missing");
        return -1;
    }
    ActionMapping mapping;
    if (action_mapping(action, &mapping, error, error_size) != 0) {
        return -1;
    }
    const bool needs_session = !dry_run ||
        (mapping.terminal_aware &&
         (active_class_override == NULL || active_class_override[0] == '\0'));
    if (needs_session && session->socket_path[0] == '\0' &&
        yesko_hypr_session_resolve(session, false, error, error_size) != 0) {
        return -1;
    }

    for (int attempt = 0; attempt < 2; attempt++) {
        bool dispatch_sent = false;
        if (dispatch_action_once(
                session,
                action,
                active_class_override,
                dry_run,
                dry_run_output,
                dry_run_output_size,
                error,
                error_size,
                &dispatch_sent
            ) == 0) {
            return 0;
        }
        if (dry_run || dispatch_sent ||
            yesko_hypr_session_resolve(session, true, error, error_size) != 0) {
            break;
        }
    }
    return -1;
}

int yesko_hypr_probe(
    YeskoHyprSession *session,
    char *window_class,
    size_t window_class_size,
    char *error,
    size_t error_size
) {
    if (yesko_hypr_session_resolve(session, false, error, error_size) != 0 ||
        detect_provider(session, error, error_size) != 0 ||
        active_window_class(session, NULL, window_class, window_class_size, error, error_size) != 0) {
        return -1;
    }
    return 0;
}
