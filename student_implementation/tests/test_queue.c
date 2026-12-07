/* tests for queue.c on its own, without the server.
 * each test runs in its own child process (fork) so it gets a fresh queue,
 * and the parent checks how the child exited.
 * build and run from the project root with: make test-queue */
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

/* stop the child with a message if a check fails */
#define CHECK(condition) \
    if (!(condition)) { \
        fprintf(stderr, "  failed: %s (line %d)\n", #condition, __LINE__); \
        exit(1); \
    }

static request_t make_request(int id, long long size) {
    request_t request;
    request.request_id = id;
    request.file_size = size;
    request.queued_at = 0;
    return request;
}

/* take the next request and check it's the one we expect */
static void expect_next(int id) {
    request_t request;
    CHECK(queue_take(&request) == 1);
    CHECK(request.request_id == id);
}

/* shared between the test and its helper threads */
static pthread_mutex_t flag_lock = PTHREAD_MUTEX_INITIALIZER;
static int finished = 0;
static int result = -1;

static void set_finished(int value) {
    pthread_mutex_lock(&flag_lock);
    finished = 1;
    result = value;
    pthread_mutex_unlock(&flag_lock);
}

static int is_finished(void) {
    pthread_mutex_lock(&flag_lock);
    int value = finished;
    pthread_mutex_unlock(&flag_lock);
    return value;
}

/* README example: A=100, B=10, C=50, D=10 arrive in that order */
static void add_example(void) {
    queue_add(make_request(1, 100));
    queue_add(make_request(2, 10));
    queue_add(make_request(3, 50));
    queue_add(make_request(4, 10));
}

static void test_fifo_order(void) {
    queue_init(8, 0);
    add_example();
    expect_next(1);
    expect_next(2);
    expect_next(3);
    expect_next(4);
}

static void test_sff_order(void) {
    queue_init(8, 1);
    add_example();
    expect_next(2);  /* B, smallest and first of the two 10s */
    expect_next(4);  /* D */
    expect_next(3);  /* C */
    expect_next(1);  /* A */
}

static void test_sff_ties(void) {
    queue_init(8, 1);
    for (int id = 1; id <= 5; id++)
        queue_add(make_request(id, 20));
    for (int id = 1; id <= 5; id++)
        expect_next(id);  /* same size, so arrival order */
}

static void *add_one(void *arg) {
    (void)arg;
    queue_add(make_request(2, 10));
    set_finished(1);
    return NULL;
}

static void test_capacity_one(void) {
    queue_init(1, 0);
    queue_add(make_request(1, 10));

    /* the queue is full, so this add has to wait */
    pthread_t thread;
    CHECK(pthread_create(&thread, NULL, add_one, NULL) == 0);
    usleep(200000);
    CHECK(!is_finished());

    /* taking one frees the space and lets the add finish */
    double freed_at = now_seconds();
    expect_next(1);
    CHECK(pthread_join(thread, NULL) == 0);
    CHECK(is_finished());

    /* queue time starts when it got in, not when it started waiting */
    request_t request;
    CHECK(queue_take(&request) == 1);
    CHECK(request.request_id == 2);
    CHECK(request.queued_at >= freed_at);
}

static void *take_one(void *arg) {
    (void)arg;
    request_t request;
    if (queue_take(&request) == 1)
        set_finished(request.request_id);
    else
        set_finished(0);
    return NULL;
}

static void test_empty_queue_waits(void) {
    queue_init(4, 0);

    /* nothing in the queue, so the take has to wait */
    pthread_t thread;
    CHECK(pthread_create(&thread, NULL, take_one, NULL) == 0);
    usleep(200000);
    CHECK(!is_finished());

    queue_add(make_request(7, 10));
    CHECK(pthread_join(thread, NULL) == 0);
    CHECK(result == 7);
}

static void test_close_finishes_queued_work(void) {
    queue_init(4, 0);
    queue_add(make_request(1, 10));
    queue_add(make_request(2, 10));
    queue_add(make_request(3, 10));
    queue_close();

    /* everything already queued still gets taken, then 0 */
    expect_next(1);
    expect_next(2);
    expect_next(3);
    request_t request;
    CHECK(queue_take(&request) == 0);
    CHECK(queue_take(&request) == 0);
}

static void *idle_worker(void *arg) {
    request_t request;
    *(int *)arg = queue_take(&request);
    return NULL;
}

static void test_close_wakes_idle_workers(void) {
    queue_init(4, 0);
    pthread_t threads[8];
    int results[8];

    /* 8 workers waiting on an empty queue */
    for (int i = 0; i < 8; i++) {
        results[i] = -1;
        CHECK(pthread_create(&threads[i], NULL, idle_worker, &results[i]) == 0);
    }
    usleep(200000);

    /* closing has to wake all of them, and each one gets 0 */
    queue_close();
    for (int i = 0; i < 8; i++) {
        CHECK(pthread_join(threads[i], NULL) == 0);
        CHECK(results[i] == 0);
    }
}

#define MANY 10000
static int times_taken[MANY + 1];
static pthread_mutex_t count_lock = PTHREAD_MUTEX_INITIALIZER;

static void *busy_worker(void *arg) {
    (void)arg;
    request_t request;
    while (queue_take(&request) == 1) {
        pthread_mutex_lock(&count_lock);
        times_taken[request.request_id]++;
        pthread_mutex_unlock(&count_lock);
    }
    return NULL;
}

static void test_many_requests_many_workers(void) {
    queue_init(2, 1);
    pthread_t threads[4];
    for (int i = 0; i < 4; i++)
        CHECK(pthread_create(&threads[i], NULL, busy_worker, NULL) == 0);

    /* small queue so adds and takes keep waiting on each other */
    for (int id = 1; id <= MANY; id++)
        queue_add(make_request(id, id % 7));
    queue_close();

    for (int i = 0; i < 4; i++)
        CHECK(pthread_join(threads[i], NULL) == 0);

    /* nothing lost and nothing taken twice */
    for (int id = 1; id <= MANY; id++)
        CHECK(times_taken[id] == 1);
}

/* run one test in a child process and report pass or fail */
static int run(const char *name, void (*test)(void)) {
    fflush(stdout);
    pid_t pid = fork();
    if (pid == -1) {
        perror("fork");
        exit(1);
    }
    if (pid == 0) {
        alarm(10);  /* a test that hangs gets killed instead of blocking forever */
        test();
        exit(0);
    }

    int status;
    if (waitpid(pid, &status, 0) == -1) {
        perror("waitpid");
        exit(1);
    }
    if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
        printf("PASS: %s\n", name);
        return 0;
    }
    if (WIFSIGNALED(status))
        printf("FAIL: %s (stopped by signal %d, probably hung)\n", name, WTERMSIG(status));
    else
        printf("FAIL: %s\n", name);
    return 1;
}

int main(void) {
    int failures = 0;
    failures += run("FIFO takes requests in arrival order", test_fifo_order);
    failures += run("SFF takes B, D, C, A for the README example", test_sff_order);
    failures += run("SFF keeps arrival order for equal sizes", test_sff_ties);
    failures += run("capacity one: add waits until a take frees the space", test_capacity_one);
    failures += run("empty queue: take waits until a request is added", test_empty_queue_waits);
    failures += run("close: queued requests are still taken, then 0", test_close_finishes_queued_work);
    failures += run("close: 8 idle workers all wake up and stop", test_close_wakes_idle_workers);
    failures += run("10000 requests, 4 workers: each taken exactly once", test_many_requests_many_workers);

    if (failures == 0)
        printf("All queue tests passed.\n");
    else
        printf("%d queue test(s) failed.\n", failures);
    return failures == 0 ? 0 : 1;
}
