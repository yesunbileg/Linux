/* Fixed-command sudo broker. Password bytes only cross stdin and are wiped. */
#include <errno.h>
#include <pwd.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

#ifndef YESKO_BATTERY_TOOL
#error "YESKO_BATTERY_TOOL must be defined at build time"
#endif

#ifndef YESKO_DNS_TOOL
#error "YESKO_DNS_TOOL must be defined at build time"
#endif

static pid_t child_pid = -1;

static void wipe(void *data, size_t length) {
    volatile unsigned char *cursor = (volatile unsigned char *)data;
    while (length-- > 0) *cursor++ = 0;
}

static void forward_signal(int signal_number) {
    if (child_pid > 0) kill(child_pid, signal_number);
}

static bool valid_user(const char *value) {
    if (!value || !*value) return false;
    for (const char *p = value; *p; ++p) {
        if (!((*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z') ||
              (*p >= '0' && *p <= '9') || *p == '_' || *p == '-')) return false;
    }
    return true;
}

static bool valid_duration(const char *value) {
    if (!value || !*value) return false;
    size_t length = 0;
    for (const char *p = value; *p; ++p) {
        if (*p < '0' || *p > '9' || ++length > 4) return false;
    }
    return value[0] != '0';
}

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_IGN);
    if (argc < 3 || argc > 4) {
        fputs("authentication broker: expected module, action, and optional value\n", stderr);
        return 64;
    }

    const char *tool = NULL;
    const char *arg1 = NULL;
    const char *arg2 = NULL;
    const char *arg3 = NULL;
    const char *env1 = NULL;
    char user_env[160] = {0};
    struct passwd *pw = getpwuid(getuid());
    const char *user = pw && valid_user(pw->pw_name) ? pw->pw_name : NULL;
    if (!user) {
        fputs("authentication broker: invalid invoking user\n", stderr);
        return 65;
    }

    if (strcmp(argv[1], "battery") == 0) {
        tool = YESKO_BATTERY_TOOL;
        snprintf(user_env, sizeof(user_env), "YESKO_BATTERY_USER=%s", user);
        env1 = user_env;
        if (argc == 3 && strcmp(argv[2], "full") == 0) arg1 = "on";
        else if (argc == 3 && strcmp(argv[2], "safe") == 0) arg1 = "off";
        else if (argc == 3 && strcmp(argv[2], "auto") == 0) arg1 = "auto";
        else if (argc == 3 && strcmp(argv[2], "install_timer") == 0) arg1 = "install-auto-switch";
        else if (argc == 4 && strcmp(argv[2], "full_timer") == 0 && valid_duration(argv[3])) {
            arg1 = "timed";
            arg3 = argv[3];
        }
        else if (argc == 3 && strcmp(argv[2], "full_timer_cancel") == 0) arg1 = "cancel-timer";
        else tool = NULL;
    } else if (argc == 3 && strcmp(argv[1], "network") == 0 && strncmp(argv[2], "dns_", 4) == 0) {
        tool = YESKO_DNS_TOOL;
        if (strcmp(argv[2], "dns_on") == 0) arg1 = "on";
        else if (strcmp(argv[2], "dns_off") == 0) arg1 = "off";
        else if (strcmp(argv[2], "dns_rollback") == 0) arg1 = "rollback";
        else if (strcmp(argv[2], "dns_fallback_on") == 0) arg1 = "fallback-on";
        else if (strcmp(argv[2], "dns_fallback_off") == 0) arg1 = "fallback-off";
        else tool = NULL;
    } else if (argc == 3 && strcmp(argv[1], "updates") == 0 && strcmp(argv[2], "authorize") == 0) {
        tool = "/usr/bin/true";
    }
    if (!tool) {
        fputs("authentication broker: action is not allowlisted\n", stderr);
        return 64;
    }

    char password[512];
    size_t used = 0;
    while (used + 1 < sizeof(password)) {
        ssize_t count = read(STDIN_FILENO, password + used, 1);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        if (password[used++] == '\n') break;
    }
    if (used == 0 || password[used - 1] != '\n') {
        wipe(password, sizeof(password));
        fputs("authentication broker: password input was empty or too long\n", stderr);
        return 65;
    }

    int input_pipe[2];
    if (pipe(input_pipe) != 0) {
        wipe(password, sizeof(password));
        perror("authentication broker: pipe");
        return 71;
    }
    child_pid = fork();
    if (child_pid < 0) {
        wipe(password, sizeof(password));
        perror("authentication broker: fork");
        return 71;
    }
    if (child_pid == 0) {
        close(input_pipe[1]);
        if (dup2(input_pipe[0], STDIN_FILENO) < 0) _exit(71);
        close(input_pipe[0]);
        char *command[16];
        size_t i = 0;
        command[i++] = "/usr/bin/sudo";
        command[i++] = "-S";
        command[i++] = "-p";
        command[i++] = "";
        command[i++] = "--";
        if (env1) {
            command[i++] = "/usr/bin/env";
            command[i++] = (char *)env1;
        }
        command[i++] = (char *)tool;
        if (arg1) command[i++] = (char *)arg1;
        if (arg2) command[i++] = (char *)arg2;
        if (arg3) command[i++] = (char *)arg3;
        command[i] = NULL;
        execv(command[0], command);
        _exit(127);
    }

    close(input_pipe[0]);
    struct sigaction handler = {0};
    handler.sa_handler = forward_signal;
    sigemptyset(&handler.sa_mask);
    sigaction(SIGTERM, &handler, NULL);
    sigaction(SIGINT, &handler, NULL);
    sigaction(SIGHUP, &handler, NULL);
    size_t offset = 0;
    while (offset < used) {
        ssize_t count = write(input_pipe[1], password + offset, used - offset);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        offset += (size_t)count;
    }
    wipe(password, sizeof(password));
    close(input_pipe[1]);
    int status = 0;
    while (waitpid(child_pid, &status, 0) < 0 && errno == EINTR) {}
    child_pid = -1;
    /* Each YESKO privileged action is isolated; do not leave a sudo ticket behind. */
    bool keep_ticket = false;
    if (!keep_ticket && !(strcmp(argv[1], "updates") == 0 && strcmp(argv[2], "authorize") == 0)) {
        pid_t invalidator = fork();
        if (invalidator == 0) {
            execl("/usr/bin/sudo", "/usr/bin/sudo", "-k", (char *)NULL);
            _exit(127);
        }
        if (invalidator > 0) while (waitpid(invalidator, NULL, 0) < 0 && errno == EINTR) {}
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 1;
}
