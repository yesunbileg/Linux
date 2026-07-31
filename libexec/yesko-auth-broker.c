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

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_IGN);
    if (argc != 3) {
        fputs("authentication broker: expected module and action\n", stderr);
        return 64;
    }

    const char *tool = NULL;
    const char *arg1 = NULL;
    const char *arg2 = NULL;
    const char *env1 = NULL;
    char user_env[160] = {0};
    struct passwd *pw = getpwuid(getuid());
    const char *user = pw && valid_user(pw->pw_name) ? pw->pw_name : NULL;
    if (!user) {
        fputs("authentication broker: invalid invoking user\n", stderr);
        return 65;
    }

    if (strcmp(argv[1], "battery") == 0) {
        tool = "/mnt/work/PROJECTS/TERMINAL-DASHBOARD/BATTERY-CONTROL/bin/bat";
        snprintf(user_env, sizeof(user_env), "YESKO_BATTERY_USER=%s", user);
        env1 = user_env;
        if (strcmp(argv[2], "full") == 0) arg1 = "on";
        else if (strcmp(argv[2], "safe") == 0) arg1 = "off";
        else if (strcmp(argv[2], "auto") == 0) arg1 = "auto";
        else if (strcmp(argv[2], "install_timer") == 0) arg1 = "install-auto-switch";
        else tool = NULL;
    } else if (strcmp(argv[1], "network") == 0 && strncmp(argv[2], "dns_", 4) == 0) {
        tool = "/mnt/work/PROJECTS/TERMINAL-DASHBOARD/DNS-NETWORK-CONTROL/bin/dnsctl";
        if (strcmp(argv[2], "dns_on") == 0) arg1 = "on";
        else if (strcmp(argv[2], "dns_off") == 0) arg1 = "off";
        else if (strcmp(argv[2], "dns_rollback") == 0) arg1 = "rollback";
        else tool = NULL;
    } else if (strcmp(argv[1], "network") == 0 && strncmp(argv[2], "sudo_", 5) == 0) {
        tool = "/mnt/work/PROJECTS/TERMINAL-DASHBOARD/SUDO-SESSION-CONTROL/bin/sudo-session";
        snprintf(user_env, sizeof(user_env), "SUDO_SESSION_USER=%s", user);
        env1 = user_env;
        if (strcmp(argv[2], "sudo_5") == 0) { arg1 = "set"; arg2 = "5"; }
        else if (strcmp(argv[2], "sudo_15") == 0) { arg1 = "set"; arg2 = "15"; }
        else if (strcmp(argv[2], "sudo_30") == 0) { arg1 = "set"; arg2 = "30"; }
        else if (strcmp(argv[2], "sudo_lock") == 0) arg1 = "lock";
        else if (strcmp(argv[2], "sudo_reset") == 0) arg1 = "reset";
        else tool = NULL;
    } else if (strcmp(argv[1], "updates") == 0 && strcmp(argv[2], "authorize") == 0) {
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
    /* Keep the authenticated ticket for timeout choices: the user explicitly
       selected a window during which subsequent sudo commands should work
       without another prompt. Other policy mutations invalidate the ticket. */
    bool keep_ticket = strcmp(argv[1], "network") == 0 &&
        (strcmp(argv[2], "sudo_5") == 0 || strcmp(argv[2], "sudo_15") == 0 || strcmp(argv[2], "sudo_30") == 0);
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
