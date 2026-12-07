CC = cc

# Project layout:
#   supplied_do_not_modify/  starter code, fixtures script, and test tools (leave unchanged)
#   student_implementation/  the files we write (server modules + benchmark.sh)
# Run every command (make, scripts, tools) from this top-level folder.
SUPPLIED_DIR = supplied_do_not_modify
STUDENT_DIR = student_implementation

CFLAGS = -std=c11 -O2 -Wall -Wextra -Werror -pthread -I$(STUDENT_DIR) -I$(SUPPLIED_DIR)

# Change these lists if you choose a different file layout.
STUDENT_SOURCES = $(addprefix $(STUDENT_DIR)/,main.c queue.c pool.c stats.c)
STUDENT_HEADERS = $(wildcard $(STUDENT_DIR)/*.h) $(wildcard $(SUPPLIED_DIR)/*.h)

all: wserver-sequential

wserver-sequential: $(SUPPLIED_DIR)/baseline.c $(SUPPLIED_DIR)/support.c $(SUPPLIED_DIR)/support.h
	$(CC) $(CFLAGS) $(SUPPLIED_DIR)/baseline.c $(SUPPLIED_DIR)/support.c -o $@

wserver: $(STUDENT_SOURCES) $(SUPPLIED_DIR)/support.c $(STUDENT_HEADERS)
	$(CC) $(CFLAGS) $(STUDENT_SOURCES) $(SUPPLIED_DIR)/support.c -o $@

check: wserver
	python3 $(SUPPLIED_DIR)/tools/check_server.py

# Our own tests: queue functions on their own, then the whole server.
# Outputs are saved in student_implementation/tests/outputs/.
TEST_DIR = $(STUDENT_DIR)/tests

test_queue: $(TEST_DIR)/test_queue.c $(STUDENT_DIR)/queue.c $(SUPPLIED_DIR)/support.c $(STUDENT_HEADERS)
	$(CC) $(CFLAGS) $(TEST_DIR)/test_queue.c $(STUDENT_DIR)/queue.c $(SUPPLIED_DIR)/support.c -o $@

test-queue: test_queue
	mkdir -p $(TEST_DIR)/outputs
	./test_queue > $(TEST_DIR)/outputs/queue_tests.txt; status=$$?; cat $(TEST_DIR)/outputs/queue_tests.txt; exit $$status

test: test-queue wserver
	bash $(TEST_DIR)/run_tests.sh

fixtures:
	bash $(SUPPLIED_DIR)/make_fixtures.sh

clean:
	rm -f wserver wserver-sequential test_queue

.PHONY: all check fixtures test test-queue clean
