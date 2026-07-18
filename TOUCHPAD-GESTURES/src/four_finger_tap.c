#define _POSIX_C_SOURCE 200809L
#define _XOPEN_SOURCE 700

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define MAX_SLOTS 16
#define MIN_TAP_NS 30000000LL
#define DEFAULT_MAX_TAP_MS 450
#define DEFAULT_MAX_TAP_NS (DEFAULT_MAX_TAP_MS * 1000000LL)
#define DEFAULT_MOVEMENT_PERCENT 2.0

typedef struct {
    int max_tap_ms;
    double movement_percent;
} Settings;

typedef struct {
    bool active;
    bool has_start_x;
    bool has_start_y;
    int start_x;
    int start_y;
} Contact;

typedef struct {
    int slot;
    int contact_count;
    int max_contacts;
    int movement_x;
    int movement_y;
    int max_distance_x;
    int max_distance_y;
    int64_t max_tap_ns;
    bool session;
    bool moved;
    bool discard;
    int64_t started_at;
    Contact contacts[MAX_SLOTS];
} Detector;

typedef struct {
    bool completed;
    bool trigger;
    int max_contacts;
    int64_t elapsed_ns;
    int movement_x;
    int movement_y;
} TapResult;

static volatile sig_atomic_t stop_requested = 0;

static void request_stop(int signal_number) {
    (void)signal_number;
    stop_requested = 1;
}

static int64_t monotonic_ns(void) {
    struct timespec current;
    if (clock_gettime(CLOCK_MONOTONIC, &current) != 0) {
        return 0;
    }
    return (int64_t)current.tv_sec * 1000000000LL + current.tv_nsec;
}

static void settings_defaults(Settings *settings) {
    settings->max_tap_ms = DEFAULT_MAX_TAP_MS;
    settings->movement_percent = DEFAULT_MOVEMENT_PERCENT;
}

static void trim(char *text) {
    char *start = text;
    while (*start != '\0' && isspace((unsigned char)*start)) {
        start++;
    }
    if (start != text) {
        memmove(text, start, strlen(start) + 1);
    }
    size_t length = strlen(text);
    while (length > 0 && isspace((unsigned char)text[length - 1])) {
        text[--length] = '\0';
    }
}

static int settings_path(const char *program, char *output, size_t output_size) {
    char resolved[PATH_MAX];
    if (realpath(program, resolved) == NULL) {
        return -1;
    }
    char bin_directory[PATH_MAX];
    if (snprintf(bin_directory, sizeof(bin_directory), "%s", resolved) >=
        (int)sizeof(bin_directory)) {
        return -1;
    }
    char *bin = dirname(bin_directory);
    char project_directory[PATH_MAX];
    if (snprintf(project_directory, sizeof(project_directory), "%s", bin) >=
        (int)sizeof(project_directory)) {
        return -1;
    }
    char *project = dirname(project_directory);
    const int written = snprintf(
        output,
        output_size,
        "%s/config/runtime/four-finger-tap.conf",
        project
    );
    return written >= 0 && written < (int)output_size ? 0 : -1;
}

static void load_settings(const char *program, Settings *settings) {
    settings_defaults(settings);

    char path[PATH_MAX];
    if (settings_path(program, path, sizeof(path)) != 0) {
        return;
    }
    FILE *file = fopen(path, "r");
    if (file == NULL) {
        return;
    }

    char line[256];
    while (fgets(line, sizeof(line), file) != NULL) {
        char *equals = strchr(line, '=');
        if (equals == NULL) {
            continue;
        }
        *equals = '\0';
        char *key = line;
        char *value = equals + 1;
        trim(key);
        trim(value);
        if (strcmp(key, "max_tap_ms") == 0) {
            char *end = NULL;
            const long parsed = strtol(value, &end, 10);
            if (end != value && *end == '\0' && parsed >= 250 && parsed <= 650) {
                settings->max_tap_ms = (int)parsed;
            }
        } else if (strcmp(key, "movement_percent") == 0) {
            char *end = NULL;
            const double parsed = strtod(value, &end);
            if (end != value && *end == '\0' && parsed >= 0.5 && parsed <= 5.0) {
                settings->movement_percent = parsed;
            }
        }
    }
    fclose(file);
}

static void detector_reset(Detector *detector) {
    memset(detector->contacts, 0, sizeof(detector->contacts));
    detector->slot = 0;
    detector->contact_count = 0;
    detector->max_contacts = 0;
    detector->max_distance_x = 0;
    detector->max_distance_y = 0;
    detector->session = false;
    detector->moved = false;
    detector->discard = false;
    detector->started_at = 0;
}

static void detector_init(
    Detector *detector,
    int movement_x,
    int movement_y,
    int64_t max_tap_ns
) {
    memset(detector, 0, sizeof(*detector));
    detector->movement_x = movement_x;
    detector->movement_y = movement_y;
    detector->max_tap_ns = max_tap_ns;
}

static bool slot_is_valid(const Detector *detector) {
    return detector->slot >= 0 && detector->slot < MAX_SLOTS;
}

static void record_position(Detector *detector, bool is_x, int value) {
    if (!slot_is_valid(detector)) {
        return;
    }
    Contact *contact = &detector->contacts[detector->slot];
    if (!contact->active) {
        return;
    }
    if (is_x) {
        if (!contact->has_start_x) {
            contact->start_x = value;
            contact->has_start_x = true;
            return;
        }
        const int distance = abs(value - contact->start_x);
        if (distance > detector->max_distance_x) {
            detector->max_distance_x = distance;
        }
        if (distance > detector->movement_x) {
            detector->moved = true;
        }
        return;
    }

    if (!contact->has_start_y) {
        contact->start_y = value;
        contact->has_start_y = true;
        return;
    }
    const int distance = abs(value - contact->start_y);
    if (distance > detector->max_distance_y) {
        detector->max_distance_y = distance;
    }
    if (distance > detector->movement_y) {
        detector->moved = true;
    }
}

static TapResult detector_feed(
    Detector *detector,
    unsigned short event_type,
    unsigned short code,
    int value,
    int64_t now
) {
    TapResult result = {0};
    if (event_type == EV_SYN && code == SYN_DROPPED) {
        detector_reset(detector);
        return result;
    }

    if (event_type == EV_ABS) {
        if (code == ABS_MT_SLOT) {
            detector->slot = value;
        } else if (code == ABS_MT_TRACKING_ID && slot_is_valid(detector)) {
            Contact *contact = &detector->contacts[detector->slot];
            if (value < 0) {
                if (contact->active) {
                    contact->active = false;
                    detector->contact_count--;
                }
            } else {
                if (!contact->active) {
                    detector->contact_count++;
                }
                memset(contact, 0, sizeof(*contact));
                contact->active = true;
            }
        } else if (code == ABS_MT_POSITION_X || code == ABS_X) {
            record_position(detector, true, value);
        } else if (code == ABS_MT_POSITION_Y || code == ABS_Y) {
            record_position(detector, false, value);
        }
    }

    if (event_type != EV_SYN || code != SYN_REPORT) {
        return result;
    }

    if (!detector->session && detector->contact_count > 0) {
        detector->session = true;
        detector->started_at = now;
    }
    if (!detector->session) {
        return result;
    }

    if (detector->contact_count > detector->max_contacts) {
        detector->max_contacts = detector->contact_count;
    }
    if (detector->contact_count > 4) {
        detector->discard = true;
    }
    if (detector->contact_count > 0) {
        return result;
    }

    result.max_contacts = detector->max_contacts;
    result.elapsed_ns = now - detector->started_at;
    result.movement_x = detector->max_distance_x;
    result.movement_y = detector->max_distance_y;
    result.completed = !detector->discard && detector->max_contacts == 4;
    result.trigger =
        result.completed && !detector->moved && result.elapsed_ns >= MIN_TAP_NS &&
        result.elapsed_ns <= detector->max_tap_ns;
    detector_reset(detector);
    return result;
}

static int movement_limit(const struct input_absinfo *axis, double percentage) {
    const int range = axis->maximum - axis->minimum;
    int limit = (int)(((double)range * percentage / 100.0) + 0.5);
    if (limit < 12) {
        limit = 12;
    }
    return limit;
}

static int touchpad_path(char *output, size_t output_size) {
    const char *override = getenv("TOUCHPAD_DEVICE");
    if (override != NULL && override[0] != '\0') {
        if (snprintf(output, output_size, "%s", override) >= (int)output_size) {
            return -1;
        }
        return 0;
    }

    FILE *devices = fopen("/proc/bus/input/devices", "r");
    if (devices == NULL) {
        return -1;
    }

    char line[1024];
    bool touchpad = false;
    while (fgets(line, sizeof(line), devices) != NULL) {
        if (line[0] == '\n') {
            touchpad = false;
            continue;
        }
        if (strncmp(line, "N: Name=", 8) == 0) {
            touchpad = strstr(line, "Touchpad") != NULL;
            continue;
        }
        if (!touchpad || strncmp(line, "H: Handlers=", 12) != 0) {
            continue;
        }

        char *cursor = line + 12;
        char *token = strtok(cursor, " \t\n");
        while (token != NULL) {
            if (strncmp(token, "event", 5) == 0 && token[5] != '\0') {
                bool digits = true;
                for (char *digit = token + 5; *digit != '\0'; digit++) {
                    if (*digit < '0' || *digit > '9') {
                        digits = false;
                        break;
                    }
                }
                if (digits) {
                    const int written = snprintf(output, output_size, "/dev/input/%s", token);
                    fclose(devices);
                    return written >= 0 && written < (int)output_size ? 0 : -1;
                }
            }
            token = strtok(NULL, " \t\n");
        }
    }
    fclose(devices);
    return -1;
}

static int action_path(const char *program, char *output, size_t output_size) {
    char resolved[PATH_MAX];
    if (realpath(program, resolved) == NULL) {
        return -1;
    }
    char directory[PATH_MAX];
    if (snprintf(directory, sizeof(directory), "%s", resolved) >= (int)sizeof(directory)) {
        return -1;
    }
    char *bin = dirname(directory);
    const int written = snprintf(output, output_size, "%s/touchpad-action", bin);
    return written >= 0 && written < (int)output_size ? 0 : -1;
}

static void send_enter(const char *helper, bool dry_run) {
    if (dry_run) {
        puts("four-finger-tap");
        fflush(stdout);
        return;
    }
    pid_t child = fork();
    if (child == 0) {
        execl(helper, helper, "enter", (char *)NULL);
        _exit(127);
    }
    if (child > 0) {
        (void)waitpid(child, NULL, 0);
    }
}

static int run(const char *program, bool dry_run, bool capture) {
    char device[PATH_MAX];
    if (touchpad_path(device, sizeof(device)) != 0) {
        fprintf(stderr, "four-finger-tap: No touchpad event device was found.\n");
        return 1;
    }
    char helper[PATH_MAX] = {0};
    if (!capture && action_path(program, helper, sizeof(helper)) != 0) {
        fprintf(stderr, "four-finger-tap: Could not resolve touchpad-action.\n");
        return 1;
    }

    const int fd = open(device, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "four-finger-tap: Could not open %s: %s\n", device, strerror(errno));
        return 1;
    }

    struct input_absinfo axis_x;
    struct input_absinfo axis_y;
    if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_X), &axis_x) != 0 ||
        ioctl(fd, EVIOCGABS(ABS_MT_POSITION_Y), &axis_y) != 0) {
        fprintf(stderr, "four-finger-tap: Touchpad does not expose multi-touch positions.\n");
        close(fd);
        return 1;
    }

    Settings settings;
    load_settings(program, &settings);
    Detector detector;
    detector_init(
        &detector,
        movement_limit(&axis_x, settings.movement_percent),
        movement_limit(&axis_y, settings.movement_percent),
        (int64_t)settings.max_tap_ms * 1000000LL
    );
    struct pollfd poller = {.fd = fd, .events = POLLIN, .revents = 0};
    struct input_event events[64];
    while (!stop_requested) {
        const int ready = poll(&poller, 1, -1);
        if (ready < 0) {
            if (errno == EINTR) {
                continue;
            }
            fprintf(stderr, "four-finger-tap: poll failed: %s\n", strerror(errno));
            break;
        }
        if (ready == 0 || !(poller.revents & POLLIN)) {
            continue;
        }
        const ssize_t bytes = read(fd, events, sizeof(events));
        if (bytes < 0) {
            if (errno == EINTR) {
                continue;
            }
            fprintf(stderr, "four-finger-tap: read failed: %s\n", strerror(errno));
            break;
        }
        if (bytes == 0) {
            fprintf(stderr, "four-finger-tap: Touchpad device closed.\n");
            break;
        }
        const size_t count = (size_t)bytes / sizeof(events[0]);
        const int64_t now = monotonic_ns();
        for (size_t index = 0; index < count; index++) {
            const TapResult result = detector_feed(
                &detector,
                events[index].type,
                events[index].code,
                events[index].value,
                now
            );
            if (capture && result.completed) {
                printf(
                    "tap_ms=%lld movement_x=%d movement_y=%d range_x=%d range_y=%d\n",
                    (long long)(result.elapsed_ns / 1000000LL),
                    result.movement_x,
                    result.movement_y,
                    axis_x.maximum - axis_x.minimum,
                    axis_y.maximum - axis_y.minimum
                );
                fflush(stdout);
                close(fd);
                return 0;
            }
            if (!capture && result.trigger) {
                send_enter(helper, dry_run);
            }
        }
    }
    close(fd);
    return 0;
}

static TapResult test_event(
    Detector *detector,
    unsigned short type,
    unsigned short code,
    int value,
    int64_t now
) {
    return detector_feed(detector, type, code, value, now);
}

static int self_test(void) {
    Detector detector;
    detector_init(&detector, 20, 20, DEFAULT_MAX_TAP_NS);
    int64_t now = 0;
    for (int slot = 0; slot < 4; slot++) {
        test_event(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        test_event(&detector, EV_ABS, ABS_MT_TRACKING_ID, slot + 1, now);
        test_event(&detector, EV_ABS, ABS_MT_POSITION_X, 100 + slot, now);
        test_event(&detector, EV_ABS, ABS_MT_POSITION_Y, 200 + slot, now);
    }
    if (test_event(&detector, EV_SYN, SYN_REPORT, 0, now).trigger) {
        return 1;
    }
    now += 180000000LL;
    TapResult result = {0};
    for (int slot = 0; slot < 4; slot++) {
        test_event(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        test_event(&detector, EV_ABS, ABS_MT_TRACKING_ID, -1, now);
    }
    result = test_event(&detector, EV_SYN, SYN_REPORT, 0, now);
    if (!result.completed || !result.trigger || result.elapsed_ns != 180000000LL) {
        return 1;
    }

    for (int slot = 0; slot < 4; slot++) {
        test_event(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        test_event(&detector, EV_ABS, ABS_MT_TRACKING_ID, slot + 1, now);
        test_event(&detector, EV_ABS, ABS_MT_POSITION_X, 100, now);
        test_event(&detector, EV_ABS, ABS_MT_POSITION_Y, 200, now);
    }
    test_event(&detector, EV_SYN, SYN_REPORT, 0, now);
    test_event(&detector, EV_ABS, ABS_MT_SLOT, 0, now);
    test_event(&detector, EV_ABS, ABS_MT_POSITION_X, 150, now);
    now += 180000000LL;
    for (int slot = 0; slot < 4; slot++) {
        test_event(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        test_event(&detector, EV_ABS, ABS_MT_TRACKING_ID, -1, now);
    }
    result = test_event(&detector, EV_SYN, SYN_REPORT, 0, now);
    if (!result.completed || result.trigger || result.movement_x != 50) {
        return 1;
    }
    puts("PASS: four-finger tap detector self-test");
    return 0;
}

int main(int argc, char **argv) {
    bool dry_run = false;
    bool capture = false;
    if (argc == 2 && strcmp(argv[1], "--self-test") == 0) {
        return self_test();
    }
    if (argc == 2 && strcmp(argv[1], "--dry-run") == 0) {
        dry_run = true;
    } else if (argc == 2 && strcmp(argv[1], "--capture") == 0) {
        capture = true;
    } else if (argc != 1) {
        fprintf(stderr, "usage: %s [--capture|--dry-run|--self-test]\n", argv[0]);
        return 2;
    }
    signal(SIGINT, request_stop);
    signal(SIGTERM, request_stop);
    return run(argv[0], dry_run, capture);
}
