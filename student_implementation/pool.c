#include "pool.h"
#include "queue.h"
#include "stats.h"
#include "support.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

/* thread ids so we can join them at the end */
static pthread_t workers[MAX_WORKERS];
static int worker_count = 0;

static void *worker_main(void *arg) {
    request_t request;
    (void)arg;

    /* keep taking requests until the queue is closed and empty */
    while (queue_take(&request) == 1) {
        /* time only the serve_request call */
        double service_start = now_seconds();

        int success = serve_request(request.request_id);

        double service_end = now_seconds();

        /* queue time is from when it got into the queue until we started on it */
        double queue_seconds = service_start - request.queued_at;
        double service_seconds = service_end - service_start;

        stats_record(queue_seconds, service_seconds, success);
    }

    return NULL;
}

void pool_start(int count) {
    worker_count = count;

    /* create all the workers once, they get reused for every request */
    for (int i = 0; i < worker_count; i++) {
        if (pthread_create(&workers[i], NULL, worker_main, NULL) != 0) {
            fprintf(stderr, "pool_start: pthread_create failed\n");
            exit(1);
        }
    }
}

void pool_join(void) {
    /* wait for every worker to finish */
    for (int i = 0; i < worker_count; i++) {
        if (pthread_join(workers[i], NULL) != 0) {
            fprintf(stderr, "pool_join: pthread_join failed\n");
            exit(1);
        }
    }
}
