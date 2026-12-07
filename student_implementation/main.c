/* main.c - reads and checks the settings, then connects the server, the queue,
 * the worker pool and the statistics. See README.md for the function contracts.
 *
 * Main thread  = the accepting thread: accept_request() -> queue_add().
 * Worker threads (pool.c) = queue_take() -> serve_request() -> stats_record().
 */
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

/* Same idea as number() in baseline.c: convert the text with strtol() and
 * reject anything that is not a whole number inside minimum..maximum.
 * Errors go to stderr (not stdout), so they never mix with the CSV. */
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
    /* Defaults from the README table. */
    const char *directory = "www";
    const char *policy = "FIFO";
    int port = 8003, workers = 2, capacity = 8, limit = 0, option;

    /* 1. Read and check every setting BEFORE anything is started. */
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
            default: /* unknown option or missing value: getopt already printed it */
                usage(argv[0]);
                return EXIT_FAILURE;
        }
    }
    if (optind != argc) { /* leftover words that are not options */
        fprintf(stderr, "Unexpected argument: %s\n", argv[optind]);
        usage(argv[0]);
        return EXIT_FAILURE;
    }
    int use_sff = strcmp(policy, "SFF") == 0; /* 0 = FIFO, 1 = SFF */

    /* 2. Initialize the queue and the statistics, then start the server and
     *    the workers (the order given in the project handout). */
    queue_init(capacity, use_sff);
    stats_init();
    server_start(directory, port);
    pool_start(workers);

        fprintf(stderr, "LISTEN port=%d mode=concurrent workers=%d capacity=%d "
            "policy=%s limit=%d\n", port, workers, capacity, policy, limit);

    /* 3. Accept loop. limit == 0 means "run until Ctrl+C". Every valid ID is
     *    queued exactly once; queue_add() sets queued_at and waits if full. */
    for (int count = 0; limit == 0 || count < limit; ++count) {
        request_t request;
        request.request_id = accept_request();
        request.file_size = request_size(request.request_id);
        request.queued_at = 0; /* the real value is set inside queue_add() */
        queue_add(request);
    }

    /* 4. Shutdown: no more arrivals, let the workers finish what is queued,
     *    wait for all of them, and only then print the CSV and close. */
    queue_close();
    pool_join();
    stats_print();
    server_stop();
    return EXIT_SUCCESS;
}