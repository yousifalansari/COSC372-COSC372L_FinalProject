#include "queue.h"
#include "support.h"
#include "compat_sem.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

/* requests waiting to be served, oldest first */
static request_t requests[MAX_WAITING];
static int count = 0;
static int sff = 0;

static pthread_mutex_t lock;
static sem_t free_slots;  /* empty spaces left in the queue */
static sem_t waiting;     /* requests ready for a worker */

void queue_init(int capacity, int use_sff) {
    sff = use_sff;
    count = 0;
    if (pthread_mutex_init(&lock, NULL) != 0) {
        fprintf(stderr, "queue_init: mutex initialization failed\n");
        exit(1);
    }
    /* queue starts empty so every space is free */
    if (sem_init(&free_slots, 0, capacity) == -1) {
        fprintf(stderr, "queue_init: semaphore initialization failed\n");
        exit(1);
    }
    if (sem_init(&waiting, 0, 0) == -1) {
        fprintf(stderr, "queue_init: semaphore initialization failed\n");
        exit(1);
    }
}

void queue_add(request_t request) {
    /* blocks if the queue is full */
    if (sem_wait(&free_slots) == -1) {
        fprintf(stderr, "queue_add: semaphore wait failed\n");
        exit(1);
    }

    if (pthread_mutex_lock(&lock) != 0) {
        fprintf(stderr, "queue_add: mutex lock failed\n");
        exit(1);
    }
    request.queued_at = now_seconds();
    requests[count] = request;
    count++;
    if (pthread_mutex_unlock(&lock) != 0) {
        fprintf(stderr, "queue_add: mutex unlock failed\n");
        exit(1);
    }

    /* wake up a worker */
    if (sem_post(&waiting) == -1) {
        fprintf(stderr, "queue_add: semaphore post failed\n");
        exit(1);
    }
}

int queue_take(request_t *out) {
    /* blocks until there's a request or the queue is closed */
    if (sem_wait(&waiting) == -1) {
        fprintf(stderr, "queue_take: semaphore wait failed\n");
        exit(1);
    }

    if (pthread_mutex_lock(&lock) != 0) {
        fprintf(stderr, "queue_take: mutex lock failed\n");
        exit(1);
    }

    /* closed and empty: wake the next worker so it stops too, then stop this one */
    if (count == 0) {
        if (pthread_mutex_unlock(&lock) != 0) {
            fprintf(stderr, "queue_take: mutex unlock failed\n");
            exit(1);
        }
        if (sem_post(&waiting) == -1) {
            fprintf(stderr, "queue_take: semaphore post failed\n");
            exit(1);
        }
        return 0;
    }

    /* fifo takes the oldest, sff takes the smallest file (oldest first on ties) */
    int chosen = 0;
    if (sff) {
        for (int i = 1; i < count; i++) {
            if (requests[i].file_size < requests[chosen].file_size)
                chosen = i;
        }
    }
    request_t next = requests[chosen];

    /* shift everything after it up one */
    for (int i = chosen; i < count - 1; i++)
        requests[i] = requests[i + 1];
    count--;

    record_selection(next.request_id, count);
    *out = next;  /* hand it to the worker */

    if (pthread_mutex_unlock(&lock) != 0) {
        fprintf(stderr, "queue_take: mutex unlock failed\n");
        exit(1);
    }

    /* free up a space */
    if (sem_post(&free_slots) == -1) {
        fprintf(stderr, "queue_take: semaphore post failed\n");
        exit(1);
    }
    return 1;
}

void queue_close(void) {
    /* wake one worker. once the queue is empty each worker
       wakes the next one before it stops */
    if (sem_post(&waiting) == -1) {
        fprintf(stderr, "queue_close: semaphore post failed\n");
        exit(1);
    }
}
