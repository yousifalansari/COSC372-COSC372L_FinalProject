/* main thread accepts requests and adds them to the queue,
   the workers in pool.c take them and serve them */
#define _DEFAULT_SOURCE
#define _DARWIN_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#include "support.h"
#include "request.h"
#include "queue.h"
#include "pool.h"
#include "stats.h"
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* same as number() in baseline.c: whole numbers in the range only */
static int number(const char *text, int minimum, int maximum) {
    char *end;
    errno = 0;
    long value = strtol(text, &end, 10);
    if (errno || !*text || *end || value < minimum || value > maximum) {
        fprintf(stderr, "Invalid setting: %s (allowed %d..%d)\n",
                text, minimum, maximum);
        exit(EXIT_FAILURE);
    }
    return (int)value;
}

static void usage(const char *program) {
    fprintf(stderr,
            "Usage: %s [-d directory] [-p port] [-t workers] [-b capacity] "
            "[-s FIFO|SFF] [-n requests]\n", program);
}

int main(int argc, char **argv) {
    /* defaults */
    const char *directory = "www";
    const char *policy = "FIFO";
    int port = 8003, workers = 2, capacity = 8, limit = 0, option;

    /* check every setting before starting anything */
    while ((option = getopt(argc, argv, "d:p:t:b:s:n:")) != -1) {
        switch (option) {
            case 'd': directory = optarg; break;
            case 'p': port = number(optarg, 1, 65535); break;
            case 't': workers = number(optarg, 1, MAX_WORKERS); break;
            case 'b': capacity = number(optarg, 1, MAX_WAITING); break;
            case 's':
                if (strcmp(optarg, "FIFO") != 0 && strcmp(optarg, "SFF") != 0) {
                    fprintf(stderr, "Invalid policy: %s (use FIFO or SFF)\n", optarg);
                    return EXIT_FAILURE;
                }
                policy = optarg;
                break;
            case 'n': limit = number(optarg, 0, MAX_REQUESTS); break;
            default: /* unknown option or missing value */
                usage(argv[0]);
                return EXIT_FAILURE;
        }
    }
    if (optind != argc) { /* extra arguments */
        fprintf(stderr, "Unexpected argument: %s\n", argv[optind]);
        usage(argv[0]);
        return EXIT_FAILURE;
    }
    int use_sff = strcmp(policy, "SFF") == 0; /* 0 = fifo, 1 = sff */

    /* queue, stats and server have to be ready before the workers start */
    queue_init(capacity, use_sff);
    stats_init();
    server_start(directory, port);
    pool_start(workers);

    fprintf(stderr, "LISTEN port=%d mode=concurrent workers=%d capacity=%d "
            "policy=%s limit=%d\n", port, workers, capacity, policy, limit);

    /* limit 0 means keep going until ctrl+c */
    for (int count = 0; limit == 0 || count < limit; ++count) {
        request_t request;
        request.request_id = accept_request();
        request.file_size = request_size(request.request_id);
        request.queued_at = 0; /* queue_add sets the real time */
        queue_add(request);
    }

    /* no more requests coming, let the workers finish what's left,
       wait for all of them, then print the stats and close */
    queue_close();
    pool_join();
    stats_print();
    server_stop();
    return EXIT_SUCCESS;
}