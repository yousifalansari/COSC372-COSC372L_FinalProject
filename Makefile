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

fixtures:
	bash $(SUPPLIED_DIR)/make_fixtures.sh

clean:
	rm -f wserver wserver-sequential

.PHONY: all check fixtures clean
