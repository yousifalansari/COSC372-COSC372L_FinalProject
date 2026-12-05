
#include "stats.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

/* Request counts and timings. */
static int completed = 0;
static int failed = 0;
static double total_queue_seconds = 0.0;
static double total_service_seconds = 0.0;

static pthread_mutex_t stats_mutex;

void stats_init(void) {
    completed = 0;
    failed = 0;
    total_queue_seconds = 0.0;
    total_service_seconds = 0.0;

    if (pthread_mutex_init(&stats_mutex, NULL) != 0) {
        fprintf(stderr, "stats_init: mutex initialization failed\n");
        exit(1);
    }
}

void stats_record(double queue_seconds, double service_seconds, int success) {
    if (pthread_mutex_lock(&stats_mutex) != 0) {
        fprintf(stderr, "stats_record: mutex lock failed\n");
        exit(1);
    }

    completed++;

    if (success == 0) {
        failed++;
    }

    total_queue_seconds += queue_seconds;
    total_service_seconds += service_seconds;

    if (pthread_mutex_unlock(&stats_mutex) != 0) {
        fprintf(stderr, "stats_record: mutex unlock failed\n");
        exit(1);
    }
}

void stats_print(void) {
    double mean_queue_seconds = 0.0;
    double mean_service_seconds = 0.0;

    if (completed > 0) {
        mean_queue_seconds = total_queue_seconds / completed;
        mean_service_seconds = total_service_seconds / completed;
    }

    printf("completed,failed,mean_queue_seconds,mean_service_seconds\n");
    printf("%d,%d,%.6f,%.6f\n",
           completed,
           failed,
           mean_queue_seconds,
           mean_service_seconds);

    if (pthread_mutex_destroy(&stats_mutex) != 0) {
        fprintf(stderr, "stats_print: mutex destruction failed\n");
        exit(1);
    }
}
