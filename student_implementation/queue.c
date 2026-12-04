#include "queue.h"
#include "support.h"
#include "compat_sem.h"
#include <pthread.h>
#include <stdlib.h>

static int count = 0;
static int sff = 0;

static pthread_mutex_t lock;
static sem_t free_slots;  /* empty spaces left in the queue */
static sem_t waiting;     /* requests ready for a worker */

void queue_init(int capacity, int use_sff) {
    sff = use_sff;
    count = 0;
    if (pthread_mutex_init(&lock, NULL) != 0)
        exit(1);
    /* queue starts empty so every space is free */
    if (sem_init(&free_slots, 0, capacity) == -1)
        exit(1);
    if (sem_init(&waiting, 0, 0) == -1)
        exit(1);
}

void queue_add(request_t request) {
    (void)request;
    /* TODO: wait for space and admit the request with its entry time. */
    abort();
}

int queue_take(request_t *out) {
    (void)out;
    /* TODO: wait for work or closure; remove the next request if present. */
    abort();
}

void queue_close(void) {
    /* TODO: end arrivals and allow all workers to finish. */
    abort();
}
