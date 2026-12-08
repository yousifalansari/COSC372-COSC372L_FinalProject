# Project layout

We split the starter into two folders: the files we were told not to change, and the files we wrote.
`README.md` is the original one we were given. Run every command from this top folder.

```
.
├── README.md                    original project README
├── PROJECT_LAYOUT.md            this file
├── Makefile                     builds the servers and runs the tests
├── supplied_do_not_modify/      starter files, unchanged
│   ├── baseline.c               sequential server
│   ├── support.c, support.h     networking and file handling
│   ├── compat_sem.h             makes semaphores work on macOS
│   ├── make_fixtures.sh         creates www/small.txt and www/large.bin
│   └── tools/                   check_server.py, run_case.sh, clock.py, summarize.awk
├── student_implementation/      our files
│   ├── main.c                   reads the settings, accepts requests, shuts down
│   ├── request.h                request_t
│   ├── queue.c, queue.h         the queue (FIFO and SFF)
│   ├── pool.c, pool.h           worker threads
│   ├── stats.c, stats.h         counts, times and the final CSV
│   ├── benchmark.sh             runs one configuration 3 times
│   ├── average_results.sh       averages the 3 runs of every configuration
│   ├── sff_experiment.sh        extra FIFO vs SFF experiment with a full queue
│   └── tests/
│       ├── test_queue.c         queue tests (queue functions on their own)
│       ├── run_tests.sh         server tests (whole server, TRACE=1)
│       └── outputs/             output of our last test run
└── results/                     benchmark results (5 configurations x 3 runs), averages.csv,
                                 and sff_experiment/ (the extra experiment)
```

## Commands

| What | Command |
| --- | --- |
| build the sequential server | `make` |
| build our server | `make wserver` |
| make the test files in `www/` | `make fixtures` (same as `bash supplied_do_not_modify/make_fixtures.sh`) |
| supplied checks | `make check` |
| our queue and server tests | `make test` |
| one benchmark configuration | `bash student_implementation/benchmark.sh 2 FIFO results/fifo2` |
| averages of all 5 | `bash student_implementation/average_results.sh` |
| extra FIFO vs SFF experiment | `bash student_implementation/sff_experiment.sh results/sff_new` |

The README runs `bash tools/run_case.sh`. Here the tools are in `supplied_do_not_modify/tools`,
so `benchmark.sh` sets `TOOLS_DIR=supplied_do_not_modify/tools` before calling
`supplied_do_not_modify/tools/run_case.sh`.
