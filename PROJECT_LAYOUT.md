# Project layout

`README.md` is the original assignment handout and has been left as supplied.
This repo splits the files into two folders. Some of the README's commands
therefore have new paths, listed below.

```
.
├── README.md                    assignment handout (as supplied)
├── PROJECT_LAYOUT.md            this file
├── Makefile                     builds both servers; run make from the root
├── supplied_do_not_modify/      starter code we must keep unchanged
│   ├── baseline.c               sequential server (argument parsing can be reused)
│   ├── support.c, support.h     networking and file handling
│   ├── compat_sem.h             semaphore compatibility shim (macOS/Linux)
│   ├── make_fixtures.sh         creates www/small.txt and www/large.bin
│   └── tools/                   supplied test and benchmark helpers
│       ├── check_server.py
│       ├── run_case.sh
│       ├── clock.py
│       └── summarize.awk
└── student_implementation/      the files we write
    ├── main.c                   settings, wiring of server, queue, workers
    ├── request.h                request_t record
    ├── queue.c, queue.h         bounded FIFO/SFF queue + synchronization
    ├── pool.c, pool.h           worker threads
    ├── stats.c, stats.h         counts, timings, final CSV
    └── benchmark.sh             repeats run_case.sh three times
```

Run all commands from the project root. Build outputs (`wserver`,
`wserver-sequential`), the `www/` fixtures, and `results/` are created there.

## README commands with their new paths

| README says | Run instead |
| --- | --- |
| `make` | `make` (unchanged) |
| `bash make_fixtures.sh` | `bash supplied_do_not_modify/make_fixtures.sh` (or `make fixtures`) |
| `make wserver` / `make check` | unchanged |
| `bash benchmark.sh 2 FIFO results/fifo2` | `bash student_implementation/benchmark.sh 2 FIFO results/fifo2` |
| `bash tools/run_case.sh ...` | `TOOLS_DIR=supplied_do_not_modify/tools bash supplied_do_not_modify/tools/run_case.sh ...` |

`run_case.sh` looks for its helpers in `./tools` unless `TOOLS_DIR` is set,
so `benchmark.sh` must export `TOOLS_DIR=supplied_do_not_modify/tools`.
Its other defaults (`./wserver`, `./wserver-sequential`, `./www`) already work
from the root.
