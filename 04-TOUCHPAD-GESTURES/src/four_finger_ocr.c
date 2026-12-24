#define _POSIX_C_SOURCE 200809L
#define _XOPEN_SOURCE 700

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define MAX_SLOTS 16
#define MIN_TAP_NS 30000000LL
#define DEFAULT_MAX_TAP_MS 250
#define DEFAULT_MOVEMENT_PERCENT 4.0

typedef struct {
    int max_tap_ms;
    double movement_percent;
    char shortcut[64];
} Settings;

typedef struct {
    bool active;
    bool has_x;
    bool has_y;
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
    int64_t started_at;
    bool session;
    bool moved;
    bool discard;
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
    char directory[PATH_MAX];
    if (snprintf(directory, sizeof(directory), "%s", resolved) >= (int)sizeof(directory)) {
        return -1;
    }
    char *bin = dirname(directory);
    char project_directory[PATH_MAX];
    if (snprintf(project_directory, sizeof(project_directory), "%s", bin) >=
        (int)sizeof(project_directory)) {
        return -1;
    }
    const char *project = dirname(project_directory);
    const int written = snprintf(
        output,
        output_size,
        "%s/config/four-finger-ocr.conf",
        project
    );
    return written >= 0 && written < (int)output_size ? 0 : -1;
}

static void load_settings(const char *program, Settings *settings) {
    settings->max_tap_ms = DEFAULT_MAX_TAP_MS;
    settings->movement_percent = DEFAULT_MOVEMENT_PERCENT;
    snprintf(settings->shortcut, sizeof(settings->shortcut), "SUPER+SHIFT+T");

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
            if (end != value && *end == '\0' && parsed >= 100 && parsed <= 650) {
                settings->max_tap_ms = (int)parsed;
            }
        } else if (strcmp(key, "movement_percent") == 0) {
            char *end = NULL;
            const double parsed = strtod(value, &end);
            if (end != value && *end == '\0' && parsed >= 0.5 && parsed <= 8.0) {
                settings->movement_percent = parsed;
            }
        } else if (strcmp(key, "shortcut") == 0 && strlen(value) < sizeof(settings->shortcut)) {
            snprintf(settings->shortcut, sizeof(settings->shortcut), "%s", value);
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
    detector->started_at = 0;
    detector->session = false;
    detector->moved = false;
    detector->discard = false;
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
    int *start = is_x ? &contact->start_x : &contact->start_y;
    bool *has_value = is_x ? &contact->has_x : &contact->has_y;
    if (!*has_value) {
        *start = value;
        *has_value = true;
        return;
    }

    const int distance = abs(value - *start);
    int *maximum = is_x ? &detector->max_distance_x : &detector->max_distance_y;
    const int limit = is_x ? detector->movement_x : detector->movement_y;
    if (distance > *maximum) {
        *maximum = distance;
    }
    if (distance > limit) {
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
        } else if (code == ABS_MT_POSITION_X) {
            record_position(detector, true, value);
        } else if (code == ABS_MT_POSITION_Y) {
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
    return limit < 12 ? 12 : limit;
}

static int touchpad_path(char *output, size_t output_size) {
    const char *override = getenv("TOUCHPAD_DEVICE");
    if (override != NULL && override[0] != '\0') {
        const int written = snprintf(output, output_size, "%s", override);
        return written >= 0 && written < (int)output_size ? 0 : -1;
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
        } else if (strncmp(line, "N: Name=", 8) == 0) {
            touchpad = strstr(line, "Touchpad") != NULL;
        } else if (touchpad && strncmp(line, "H: Handlers=", 12) == 0) {
            char *token = strtok(line + 12, " \t\n");
            while (token != NULL) {
                if (strncmp(token, "event", 5) == 0 && token[5] != '\0') {
                    bool valid = true;
                    for (char *digit = token + 5; *digit != '\0'; digit++) {
                        if (!isdigit((unsigned char)*digit)) {
                            valid = false;
                            break;
                        }
                    }
                    if (valid) {
                        const int written = snprintf(output, output_size, "/dev/input/%s", token);
                        fclose(devices);
                        return written >= 0 && written < (int)output_size ? 0 : -1;
                    }
                }
                token = strtok(NULL, " \t\n");
            }
        }
    }
    fclose(devices);
    return -1;
}

static int key_code(const char *name) {
    static const struct { const char *name; int code; } keys[] = {
        {"A", KEY_A}, {"B", KEY_B}, {"C", KEY_C}, {"D", KEY_D}, {"E", KEY_E},
        {"F", KEY_F}, {"G", KEY_G}, {"H", KEY_H}, {"I", KEY_I}, {"J", KEY_J},
        {"K", KEY_K}, {"L", KEY_L}, {"M", KEY_M}, {"N", KEY_N}, {"O", KEY_O},
        {"P", KEY_P}, {"Q", KEY_Q}, {"R", KEY_R}, {"S", KEY_S}, {"T", KEY_T},
        {"U", KEY_U}, {"V", KEY_V}, {"W", KEY_W}, {"X", KEY_X}, {"Y", KEY_Y},
        {"Z", KEY_Z}, {"0", KEY_0}, {"1", KEY_1}, {"2", KEY_2}, {"3", KEY_3},
        {"4", KEY_4}, {"5", KEY_5}, {"6", KEY_6}, {"7", KEY_7}, {"8", KEY_8},
        {"9", KEY_9},
        {"ESCAPE", KEY_ESC}, {"BACKSPACE", KEY_BACKSPACE},
        {"TAB", KEY_TAB}, {"ENTER", KEY_ENTER}, {"SPACE", KEY_SPACE},
        {"HOME", KEY_HOME}, {"UP", KEY_UP}, {"PAGEUP", KEY_PAGEUP},
        {"LEFT", KEY_LEFT}, {"RIGHT", KEY_RIGHT}, {"END", KEY_END},
        {"DOWN", KEY_DOWN}, {"PAGEDOWN", KEY_PAGEDOWN}, {"INSERT", KEY_INSERT},
        {"DELETE", KEY_DELETE},
    };
    for (size_t index = 0; index < sizeof(keys) / sizeof(keys[0]); index++) {
        if (strcmp(name, keys[index].name) == 0) {
            return keys[index].code;
        }
    }
    return -1;
}

static int parse_shortcut(const char *shortcut, int *codes, size_t capacity) {
    char copy[64];
    if (snprintf(copy, sizeof(copy), "%s", shortcut) >= (int)sizeof(copy)) {
        return -1;
    }
    size_t count = 0;
    char *save = NULL;
    char *token = strtok_r(copy, "+", &save);
    while (token != NULL) {
        int code = -1;
        if (strcmp(token, "CTRL") == 0) code = KEY_LEFTCTRL;
        else if (strcmp(token, "ALT") == 0) code = KEY_LEFTALT;
        else if (strcmp(token, "SHIFT") == 0) code = KEY_LEFTSHIFT;
        else if (strcmp(token, "SUPER") == 0) code = KEY_LEFTMETA;
        else code = key_code(token);
        if (code < 0 || count >= capacity) {
            return -1;
        }
        codes[count++] = code;
        token = strtok_r(NULL, "+", &save);
    }
    return count >= 2 ? (int)count : -1;
}

static int setup_virtual_keyboard(void) {
    const int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "four-finger-ocr: could not open /dev/uinput: %s\n", strerror(errno));
        return -1;
    }
    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) != 0) {
        close(fd);
        return -1;
    }
    for (int code = 0; code <= KEY_MAX; code++) {
        if (ioctl(fd, UI_SET_KEYBIT, code) != 0) {
            close(fd);
            return -1;
        }
    }
    struct uinput_setup setup;
    memset(&setup, 0, sizeof(setup));
    setup.id.bustype = BUS_VIRTUAL;
    setup.id.vendor = 0x5943;
    setup.id.product = 0x0004;
    snprintf(setup.name, UINPUT_MAX_NAME_SIZE, "YESKO Four-Finger Shortcut");
    if (ioctl(fd, UI_DEV_SETUP, &setup) != 0 || ioctl(fd, UI_DEV_CREATE) != 0) {
        fprintf(stderr, "four-finger-ocr: could not create virtual keyboard: %s\n", strerror(errno));
        close(fd);
        return -1;
    }
    const struct timespec ready_delay = {.tv_sec = 0, .tv_nsec = 150000000L};
    (void)nanosleep(&ready_delay, NULL);
    return fd;
}

static int emit_key(int fd, int code, int value) {
    struct input_event event;
    memset(&event, 0, sizeof(event));
    event.type = EV_KEY;
    event.code = (unsigned short)code;
    event.value = value;
    if (write(fd, &event, sizeof(event)) != (ssize_t)sizeof(event)) return -1;
    memset(&event, 0, sizeof(event));
    event.type = EV_SYN;
    event.code = SYN_REPORT;
    return write(fd, &event, sizeof(event)) == (ssize_t)sizeof(event) ? 0 : -1;
}

static int launch_shortcut(const char *program, int keyboard_fd, bool dry_run) {
    Settings current;
    load_settings(program, &current);
    if (dry_run) {
        puts(current.shortcut);
        fflush(stdout);
        return 0;
    }
    int codes[6];
    const int count = parse_shortcut(current.shortcut, codes, sizeof(codes) / sizeof(codes[0]));
    if (count < 2) {
        fprintf(stderr, "four-finger-ocr: invalid saved shortcut: %s\n", current.shortcut);
        return 1; // A malformed saved setting does not require replacing the keyboard.
    }
    int pending = 0;
    while (pending < count) {
        // Even a failed emission may have written EV_KEY before SYN_REPORT failed.
        const int code = codes[pending++];
        if (emit_key(keyboard_fd, code, 1) != 0) goto release_after_failure;
    }
    while (pending > 0) {
        if (emit_key(keyboard_fd, codes[pending - 1], 0) != 0) goto release_after_failure;
        pending--;
    }
    return 0;

release_after_failure:
    while (pending > 0) {
        (void)emit_key(keyboard_fd, codes[--pending], 0);
    }
    return -1;
}

static int run(const char *program, bool dry_run, bool capture) {
    char device[PATH_MAX];
    if (touchpad_path(device, sizeof(device)) != 0) {
        fprintf(stderr, "four-finger-ocr: no touchpad event device found\n");
        return 1;
    }
    const int fd = open(device, O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "four-finger-ocr: could not open %s: %s\n", device, strerror(errno));
        return 1;
    }

    struct input_absinfo axis_x;
    struct input_absinfo axis_y;
    if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_X), &axis_x) != 0 ||
        ioctl(fd, EVIOCGABS(ABS_MT_POSITION_Y), &axis_y) != 0) {
        fprintf(stderr, "four-finger-ocr: touchpad has no multitouch positions\n");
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

    const int keyboard_fd = dry_run || capture ? -1 : setup_virtual_keyboard();
    if (!dry_run && !capture && keyboard_fd < 0) {
        close(fd);
        return 1;
    }

    struct pollfd poller = {.fd = fd, .events = POLLIN, .revents = 0};
    struct input_event events[64];
    int status = 0;
    while (!stop_requested && status == 0) {
        const int ready = poll(&poller, 1, -1);
        if (ready < 0) {
            if (errno == EINTR) {
                continue;
            }
            fprintf(stderr, "four-finger-ocr: poll failed: %s\n", strerror(errno));
            status = 1;
            break;
        }
        if (poller.revents & (POLLERR | POLLHUP | POLLNVAL)) {
            fprintf(stderr, "four-finger-ocr: touchpad device unavailable\n");
            status = 1;
            break;
        }
        if (!(poller.revents & POLLIN)) {
            continue;
        }
        const ssize_t bytes = read(fd, events, sizeof(events));
        if (bytes <= 0) {
            if (bytes < 0 && errno == EINTR) {
                continue;
            }
            fprintf(stderr, "four-finger-ocr: touchpad device closed\n");
            status = 1;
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
                close(fd);
                return 0;
            }
            if (!capture && result.trigger && launch_shortcut(program, keyboard_fd, dry_run) < 0) {
                fprintf(stderr, "four-finger-ocr: virtual keyboard write failed\n");
                status = 1;
                break;
            }
        }
    }
    if (keyboard_fd >= 0) {
        (void)ioctl(keyboard_fd, UI_DEV_DESTROY);
        close(keyboard_fd);
    }
    close(fd);
    return status;
}

static TapResult simulate_tap(
    int fingers,
    int64_t duration_ns,
    int movement,
    bool legacy_axis_noise
) {
    Detector detector;
    detector_init(&detector, 20, 20, DEFAULT_MAX_TAP_MS * 1000000LL);
    int64_t now = 0;
    for (int slot = 0; slot < fingers; slot++) {
        (void)detector_feed(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        (void)detector_feed(&detector, EV_ABS, ABS_MT_TRACKING_ID, slot + 1, now);
        (void)detector_feed(&detector, EV_ABS, ABS_MT_POSITION_X, 100 + slot, now);
        (void)detector_feed(&detector, EV_ABS, ABS_MT_POSITION_Y, 200 + slot, now);
    }
    (void)detector_feed(&detector, EV_SYN, SYN_REPORT, 0, now);
    if (legacy_axis_noise) {
        (void)detector_feed(&detector, EV_ABS, ABS_X, 900, now);
        (void)detector_feed(&detector, EV_ABS, ABS_Y, 700, now);
    }
    if (movement != 0) {
        (void)detector_feed(&detector, EV_ABS, ABS_MT_SLOT, 0, now);
        (void)detector_feed(&detector, EV_ABS, ABS_MT_POSITION_X, 100 + movement, now);
    }
    now += duration_ns;
    for (int slot = 0; slot < fingers; slot++) {
        (void)detector_feed(&detector, EV_ABS, ABS_MT_SLOT, slot, now);
        (void)detector_feed(&detector, EV_ABS, ABS_MT_TRACKING_ID, -1, now);
    }
    return detector_feed(&detector, EV_SYN, SYN_REPORT, 0, now);
}

static int self_test(void) {
    const TapResult valid = simulate_tap(4, 180000000LL, 0, false);
    const TapResult legacy_noise = simulate_tap(4, 180000000LL, 0, true);
    const TapResult three = simulate_tap(3, 180000000LL, 0, false);
    const TapResult moved = simulate_tap(4, 180000000LL, 50, false);
    const TapResult slow = simulate_tap(4, 400000000LL, 0, false);
    const TapResult five = simulate_tap(5, 180000000LL, 0, false);
    if (!valid.trigger || !legacy_noise.trigger || three.trigger || moved.trigger ||
        slow.trigger || five.trigger) {
        fprintf(stderr, "FAIL: four-finger tap detector self-test\n");
        return 1;
    }
    int keys[6];
    if (parse_shortcut("SUPER+SHIFT+T", keys, 6) != 3 ||
        keys[0] != KEY_LEFTMETA || keys[1] != KEY_LEFTSHIFT || keys[2] != KEY_T) {
        fprintf(stderr, "FAIL: four-finger shortcut parser self-test\n");
        return 1;
    }
    puts("PASS: four-finger tap detector and shortcut parser self-test");
    return 0;
}

#ifndef YESKO_GESTURE_BUILD_ID
#define YESKO_GESTURE_BUILD_ID "untracked"
#endif

int main(int argc, char **argv) {
    if (argc == 2 && strcmp(argv[1], "--build-id") == 0) {
        puts(YESKO_GESTURE_BUILD_ID);
        return 0;
    }
    bool dry_run = false;
    bool capture = false;
    if (argc == 2 && strcmp(argv[1], "--self-test") == 0) {
        return self_test();
    }
    if (argc == 2 && strcmp(argv[1], "--show-shortcut") == 0) {
        Settings settings;
        load_settings(argv[0], &settings);
        puts(settings.shortcut);
        return 0;
    }
    if (argc == 2 && strcmp(argv[1], "--dry-run") == 0) {
        dry_run = true;
    } else if (argc == 2 && strcmp(argv[1], "--capture") == 0) {
        capture = true;
    } else if (argc != 1) {
        fprintf(stderr, "usage: %s [--capture|--dry-run|--self-test|--show-shortcut]\n", argv[0]);
        return 2;
    }

    signal(SIGINT, request_stop);
    signal(SIGTERM, request_stop);
    signal(SIGCHLD, SIG_IGN);
    return run(argv[0], dry_run, capture);
}
