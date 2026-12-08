# Project layout

We moved the starter files into two folders so it's clear what we wrote and what we didn't touch.
Run everything from this top folder.

```
supplied_do_not_modify/   starter files, not changed (baseline.c, support.c/.h, compat_sem.h,
                          make_fixtures.sh, tools/)
student_implementation/   our files (main.c, queue, pool, stats, benchmark.sh,
                          average_results.sh, sff_experiment.sh, tests/)
results/                  our benchmark results and the extra SFF experiment
```

## How to run

```
make              build the sequential server
make wserver      build our server
make fixtures     make the test files in www/ (same as bash supplied_do_not_modify/make_fixtures.sh)
make check        supplied tests
make test         our queue and server tests

bash student_implementation/benchmark.sh 2 FIFO results/fifo2     run one configuration 3 times
bash student_implementation/average_results.sh                    average all 5 configurations
bash student_implementation/sff_experiment.sh results/sff_new     extra FIFO vs SFF experiment
```

The README uses `bash tools/run_case.sh`, but our tools are in `supplied_do_not_modify/tools`,
so `benchmark.sh` sets `TOOLS_DIR` to that folder before it calls `run_case.sh`.
