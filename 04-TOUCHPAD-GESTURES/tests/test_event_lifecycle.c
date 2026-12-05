#define main daemon_main
#include "../src/four_finger_ocr.c"
#undef main
#include <assert.h>
#include <stdarg.h>

static short poll_flags;
static int polls;
static int writes;
static int fail_write;
static bool held[KEY_MAX + 1];

int __wrap_open(const char *path, int flags, ...) {
    (void)flags;
    assert(strcmp(path, "/synthetic/touchpad") == 0);
    return 41;
}

int __wrap_ioctl(int fd, unsigned long request, ...) {
    assert(fd == 41);
    assert(request == EVIOCGABS(ABS_MT_POSITION_X) || request == EVIOCGABS(ABS_MT_POSITION_Y));
    va_list args;
    va_start(args, request);
    struct input_absinfo *axis = va_arg(args, struct input_absinfo *);
    *axis = (struct input_absinfo){.maximum = 1000};
    va_end(args);
    return 0;
}

int __wrap_close(int fd) {
    assert(fd == 41);
    return 0;
}

int __wrap_poll(struct pollfd *fds, nfds_t nfds, int timeout) {
    assert(nfds == 1 && timeout == -1 && fds[0].fd == 41);
    if (++polls == 1) {
        fds[0].revents = poll_flags;
        return 1;
    }
    errno = EIO;
    return -1;
}

ssize_t __wrap_write(int fd, const void *buffer, size_t bytes) {
    assert(fd == 42 && bytes == sizeof(struct input_event));
    const struct input_event *event = buffer;
    if (++writes == fail_write) {
        errno = EIO;
        return -1;
    }
    if (event->type == EV_KEY) held[event->code] = event->value != 0;
    return (ssize_t)bytes;
}

int main(int argc, char **argv) {
    assert(argc == 2);
    assert(setenv("TOUCHPAD_DEVICE", "/synthetic/touchpad", 1) == 0);
    assert(setenv("YESKO_FOUR_FINGER_CONFIG", "/synthetic/unavailable", 1) == 0);
    if (strcmp(argv[1], "poll") == 0) {
        const short cases[] = {POLLERR, POLLHUP, POLLNVAL, POLLHUP | POLLIN};
        for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
            polls = 0;
            poll_flags = cases[i];
            assert(run("/synthetic/daemon", true, false) == 1);
            assert(polls == 1);
        }
    } else {
        assert(strcmp(argv[1], "release") == 0);
        const int cases[] = {2, 4, 7, 8};
        for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
            memset(held, 0, sizeof(held));
            writes = 0;
            fail_write = cases[i];
            assert(launch_shortcut("/synthetic/daemon", 42, false) == -1);
            for (int key = 0; key <= KEY_MAX; key++) assert(!held[key]);
        }
    }
    return 0;
}
