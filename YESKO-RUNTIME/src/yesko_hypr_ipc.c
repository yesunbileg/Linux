#define _POSIX_C_SOURCE 200809L

#include "hyprland_ipc.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define LATENCY_SAMPLES 50

static void usage(FILE *stream) {
    fprintf(stream, "usage: yesko-hypr-ipc {probe|latency-probe|action ACTION|dry-run-action ACTION|--self-test}\n");
}

static int compare_latency(const void *left, const void *right) {
    const long long first = *(const long long *)left;
    const long long second = *(const long long *)right;
    return first < second ? -1 : first > second ? 1 : 0;
}

static long long monotonic_nanoseconds(void) {
    struct timespec now;
    return clock_gettime(CLOCK_MONOTONIC, &now) == 0
        ? (long long)now.tv_sec * 1000000000LL + now.tv_nsec
        : 0;
}

int main(int argc, char **argv) {
    YeskoHyprSession session = {0};
    char error[512] = {0};

    if (argc == 2 && strcmp(argv[1], "--self-test") == 0) {
        char output[64];
        if (yesko_hypr_action(
                &session,
                "copy",
                "foot",
                true,
                output,
                sizeof(output),
                error,
                sizeof(error)
            ) != 0 || strcmp(output, "CTRL SHIFT,C") != 0 ||
            yesko_hypr_action(
                &session,
                "paste",
                "google-chrome",
                true,
                output,
                sizeof(output),
                error,
                sizeof(error)
            ) != 0 || strcmp(output, "CTRL,V") != 0) {
            fprintf(stderr, "yesko-hypr-ipc: %s\n", error[0] ? error : "self-test failed");
            return 1;
        }
        puts("PASS: native Hyprland IPC shortcut mapping");
        return 0;
    }

    if (argc == 2 && strcmp(argv[1], "probe") == 0) {
        char window_class[256];
        if (yesko_hypr_probe(
                &session,
                window_class,
                sizeof(window_class),
                error,
                sizeof(error)
            ) != 0) {
            fprintf(stderr, "yesko-hypr-ipc: %s\n", error);
            return 69;
        }
        printf("PASS: native Hyprland IPC ready · active class: %s\n", window_class);
        return 0;
    }

    if (argc == 2 && strcmp(argv[1], "latency-probe") == 0) {
        if (yesko_hypr_session_resolve(
                &session,
                false,
                error,
                sizeof(error)
            ) != 0) {
            fprintf(stderr, "yesko-hypr-ipc: %s\n", error);
            return 69;
        }
        long long samples[LATENCY_SAMPLES];
        char response[4096];
        for (int index = 0; index < LATENCY_SAMPLES; index++) {
            const long long started = monotonic_nanoseconds();
            if (started == 0 || yesko_hypr_request(
                    &session,
                    "/version",
                    response,
                    sizeof(response),
                    error,
                    sizeof(error)
                ) != 0) {
                fprintf(stderr, "yesko-hypr-ipc: %s\n", error);
                return 69;
            }
            samples[index] = monotonic_nanoseconds() - started;
        }
        qsort(samples, LATENCY_SAMPLES, sizeof(samples[0]), compare_latency);
        const long long median = samples[LATENCY_SAMPLES / 2];
        const long long p95 = samples[(LATENCY_SAMPLES * 95) / 100 - 1];
        printf(
            "PASS: native Hyprland IPC latency · median %.3f ms · p95 %.3f ms\n",
            (double)median / 1000000.0,
            (double)p95 / 1000000.0
        );
        return 0;
    }

    const bool dry_run = argc == 3 && strcmp(argv[1], "dry-run-action") == 0;
    const bool action = argc == 3 && strcmp(argv[1], "action") == 0;
    if (!dry_run && !action) {
        usage(stderr);
        return 2;
    }
    char output[64] = {0};
    if (yesko_hypr_action(
            &session,
            argv[2],
            getenv("TOUCHPAD_ACTIVE_CLASS"),
            dry_run,
            output,
            sizeof(output),
            error,
            sizeof(error)
        ) != 0) {
        fprintf(stderr, "yesko-hypr-ipc: %s\n", error);
        return 69;
    }
    if (dry_run) {
        puts(output);
    }
    return 0;
}
