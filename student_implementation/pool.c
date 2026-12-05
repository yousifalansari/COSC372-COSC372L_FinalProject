#include "pool.h"
#include "queue.h"
#include "stats.h"
#include "support.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

static pthread_t workers[MAX_WORKERS];
static int worker_count = 0;

static void *worker_main(void *arg) {
    request_t request;
    (void)arg;

    while (queue_take(&request) == 1) {
        double service_start = now_seconds();

        int success = serve_request(request.request_id);

        double service_end = now_seconds();

        double queue_seconds = service_start - request.queued_at;
        double service_seconds = service_end - service_start;

        stats_record(queue_seconds, service_seconds, success);
    }

    return NULL;
}

void pool_start(int count) {
    worker_count = count;

    for (int i = 0; i < worker_count; i++) {
        if (pthread_create(&workers[i], NULL, worker_main, NULL) != 0) {
            fprintf(stderr, "pool_start: pthread_create failed\n");
            exit(1);
        }
    }
}

void pool_join(void) {
    for (int i = 0; i < worker_count; i++) {
        if (pthread_join(workers[i], NULL) != 0) {
            fprintf(stderr, "pool_join: pthread_join failed\n");
            exit(1);
        }
    }
}
