/* tests for queue.c on its own, without the server.
   each test runs in its own child process (fork) so it starts with a fresh queue,
   and the parent checks if the child passed.
   run from the project root with: make test-queue */
#define _DEFAULT_SOURCE
#define _DARWIN_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#include "queue.h"
#include "support.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

/* stop this test if something is wrong */
static void check(int ok, const char *what) {
    if (!ok) {
        printf("  failed: %s\n", what);
        exit(1);
    }
}

static void add(int id, long long size) {
    request_t request;
    request.request_id = id;
    request.file_size = size;
    request.queued_at = 0;
    queue_add(request);
}

/* take the next request and return its id */
static int take(void) {
    request_t request;
    check(queue_take(&request) == 1, "queue_take should return 1 while there's work");
    return request.request_id;
}

void test_fifo(void) {
    /* handout example: A=100, B=10, C=50, D=10 arrive in that order */
    queue_init(8, 0);
    add(1, 100);
    add(2, 10);
    add(3, 50);
    add(4, 10);
    check(take() == 1 && take() == 2 && take() == 3 && take() == 4, "fifo should give A, B, C, D");
}

void test_sff(void) {
    queue_init(8, 1);
    add(1, 100);
    add(2, 10);
    add(3, 50);
    add(4, 10);
    check(take() == 2 && take() == 4 && take() == 3 && take() == 1, "sff should give B, D, C, A");
}

void test_ties(void) {
    /* all the same size, so sff should keep arrival order */
    queue_init(8, 1);
    for (int id = 1; id <= 5; id++)
        add(id, 20);
    for (int id = 1; id <= 5; id++)
        check(take() == id, "equal sizes should come out in arrival order");
}

/* used by the capacity one test: this add has to wait for a free space */
void *add_second(void *arg) {
    (void)arg;
    add(2, 10);
    return NULL;
}

void test_capacity_one(void) {
    queue_init(1, 0);
    add(1, 10);

    /* the queue is full, so this thread gets stuck in queue_add */
    pthread_t thread;
    check(pthread_create(&thread, NULL, add_second, NULL) == 0, "pthread_create");
    sleep(1);

    /* taking one frees the space, so the waiting add can finish */
    double freed = now_seconds();
    check(take() == 1, "should take request 1 first");
    check(pthread_join(thread, NULL) == 0, "pthread_join");

    /* request 2 only got in after the space was freed, and its queue time starts then */
    request_t request;
    check(queue_take(&request) == 1 && request.request_id == 2, "should take request 2 next");
    check(request.queued_at >= freed, "add should have waited for the free space");
}

/* used by the empty queue test: this take has to wait for a request */
int taken_id = 0;
double taken_at = 0;

void *take_one(void *arg) {
    (void)arg;
    taken_id = take();
    taken_at = now_seconds();
    return NULL;
}

void test_empty_queue(void) {
    queue_init(4, 0);

    /* nothing in the queue, so this thread gets stuck in queue_take */
    pthread_t thread;
    check(pthread_create(&thread, NULL, take_one, NULL) == 0, "pthread_create");
    sleep(1);

    double added = now_seconds();
    add(7, 10);
    check(pthread_join(thread, NULL) == 0, "pthread_join");
    check(taken_id == 7, "the waiting take should get request 7");
    check(taken_at >= added, "take should have waited until the add");
}

void test_close_with_work_left(void) {
    queue_init(4, 0);
    add(1, 10);
    add(2, 10);
    add(3, 10);
    queue_close();

    /* what's already queued still comes out, then 0 to tell the worker to stop */
    check(take() == 1 && take() == 2 && take() == 3, "queued requests should still come out after close");
    request_t request;
    check(queue_take(&request) == 0, "should return 0 once closed and empty");
    check(queue_take(&request) == 0, "should keep returning 0");
}

/* used by the idle workers test */
void *idle_worker(void *arg) {
    request_t request;
    int *result = arg;
    *result = queue_take(&request);
    return NULL;
}

void test_close_wakes_idle_workers(void) {
    queue_init(4, 0);
    pthread_t threads[8];
    int results[8];

    /* 8 workers all waiting on an empty queue */
    for (int i = 0; i < 8; i++)
        check(pthread_create(&threads[i], NULL, idle_worker, &results[i]) == 0, "pthread_create");
    sleep(1);

    /* closing should wake every one of them, and each gets 0 */
    queue_close();
    for (int i = 0; i < 8; i++) {
        check(pthread_join(threads[i], NULL) == 0, "pthread_join");
        check(results[i] == 0, "every idle worker should get 0 and stop");
    }
}

/* used by the last test: how many times each request was taken */
#define MANY 10000
int times_taken[MANY + 1];
pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

void *busy_worker(void *arg) {
    (void)arg;
    request_t request;
    while (queue_take(&request) == 1) {
        pthread_mutex_lock(&lock);
        times_taken[request.request_id]++;
        pthread_mutex_unlock(&lock);
    }
    return NULL;
}

void test_many_requests(void) {
    /* small queue and 4 workers, so adds and takes keep waiting on each other */
    queue_init(2, 1);
    pthread_t threads[4];
    for (int i = 0; i < 4; i++)
        check(pthread_create(&threads[i], NULL, busy_worker, NULL) == 0, "pthread_create");

    for (int id = 1; id <= MANY; id++)
        add(id, id % 7);
    queue_close();

    for (int i = 0; i < 4; i++)
        check(pthread_join(threads[i], NULL) == 0, "pthread_join");

    /* nothing lost and nothing taken twice */
    for (int id = 1; id <= MANY; id++)
        check(times_taken[id] == 1, "every request should be taken exactly once");
}

/* run one test in a child process, return 1 if it failed */
int run(const char *name, void (*test)(void)) {
    fflush(stdout);
    pid_t pid = fork();
    if (pid == -1) {
        perror("fork");
        exit(1);
    }
    if (pid == 0) {
        alarm(10);  /* if the test gets stuck, SIGALRM kills it after 10 seconds */
        test();
        exit(0);
    }

    int status;
    waitpid(pid, &status, 0);
    if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        printf("PASS: %s\n", name);
        return 0;
    }
    if (WIFSIGNALED(status))
        printf("FAIL: %s (got stuck)\n", name);
    else
        printf("FAIL: %s\n", name);
    return 1;
}

int main(void) {
    int failures = 0;
    failures += run("fifo takes requests in arrival order", test_fifo);
    failures += run("sff takes B, D, C, A for the handout example", test_sff);
    failures += run("sff keeps arrival order for equal sizes", test_ties);
    failures += run("capacity one: add waits until a take frees the space", test_capacity_one);
    failures += run("empty queue: take waits until a request is added", test_empty_queue);
    failures += run("close: queued requests still come out, then 0", test_close_with_work_left);
    failures += run("close: 8 idle workers all wake up and stop", test_close_wakes_idle_workers);
    failures += run("10000 requests, 4 workers: each taken exactly once", test_many_requests);

    if (failures == 0)
        printf("All queue tests passed.\n");
    else
        printf("%d queue test(s) failed.\n", failures);
    return failures != 0;
}
