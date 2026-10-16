// Disposable kernel keyboard for explicit live validation; not a runtime daemon.
#include <linux/uinput.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>

static int emit(int fd, unsigned short type, unsigned short code, int value) {
    struct input_event event = {.type = type, .code = code, .value = value};
    return write(fd, &event, sizeof(event)) == sizeof(event) ? 0 : -1;
}
int main(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("uinput"); return 1; }
    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) < 0 || ioctl(fd, UI_SET_EVBIT, EV_LED) < 0 || ioctl(fd, UI_SET_LEDBIT, LED_CAPSL) < 0) return 2;
    for (int code = 1; code < 128; ++code)
        if (ioctl(fd, UI_SET_KEYBIT, code) < 0) return 2;
    struct uinput_setup setup = {.id = {.bustype = BUS_USB, .vendor = 0xfeed, .product = 0xca05}};
    snprintf(setup.name, sizeof(setup.name), "yesko-caps-validation");
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) return 3;
    usleep(500000);
    puts("ready"); fflush(stdout);
    unsigned code, value;
    while (scanf("%u %u", &code, &value) == 2) {
        if (code == 0) { usleep(value * 1000); continue; }
        if (code >= 128 || value > 2 || emit(fd, EV_KEY, code, value) || emit(fd, EV_SYN, SYN_REPORT, 0)) break;
        usleep(30000);
        puts("sent"); fflush(stdout);
    }
    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
}
