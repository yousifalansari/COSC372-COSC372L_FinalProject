#!/bin/bash
# runs one configuration 3 times with the supplied helper
# run from the project root:
#   bash student_implementation/benchmark.sh WORKERS POLICY NEW_RESULTS_DIRECTORY
# allowed: seq FIFO, 2 FIFO, 4 FIFO, 2 SFF, 4 SFF

# no tracing during measurements, and new files/folders are private
unset TRACE
umask 077

# need exactly 3 arguments
if [ "$#" -ne 3 ]; then
    echo "Usage: bash $0 WORKERS POLICY NEW_RESULTS_DIRECTORY" >&2
    exit 1
fi
WORKERS=$1
POLICY=$2
RESULTS_DIR=$3

# only the five configurations
case "$WORKERS $POLICY" in
    "seq FIFO" | "2 FIFO" | "4 FIFO" | "2 SFF" | "4 SFF") ;;
    *)
        echo "Error: '$WORKERS $POLICY' is not allowed." >&2
        echo "Allowed: seq FIFO, 2 FIFO, 4 FIFO, 2 SFF, 4 SFF" >&2
        exit 1
        ;;
esac

# the helper finds its tools through TOOLS_DIR, export it so it can see it
if [ -d supplied_do_not_modify/tools ]; then
    TOOLS_DIR=supplied_do_not_modify/tools
else
    TOOLS_DIR=tools  # if everything is in one folder
fi
export TOOLS_DIR

# check the server and test files exist before making the results folder,
# so a failed start doesn't leave a folder behind
if [ "$WORKERS" = "seq" ]; then
    PROGRAM=./wserver-sequential
else
    PROGRAM=./wserver
fi
if [ ! -x "$PROGRAM" ]; then
    echo "Error: $PROGRAM not found. Run 'make' / 'make wserver' first." >&2
    exit 1
fi
if [ ! -d www ]; then
    echo "Error: www not found. Run 'make fixtures' first." >&2
    exit 1
fi

# never reuse an existing results folder
if [ -e "$RESULTS_DIR" ]; then
    echo "Error: $RESULTS_DIR already exists. Choose a new directory." >&2
    exit 1
fi

# make it private, only the owner can use it (700)
if ! mkdir -p "$RESULTS_DIR"; then
    echo "Error: could not create $RESULTS_DIR" >&2
    exit 1
fi
chmod 700 "$RESULTS_DIR"

# 3 runs, the helper makes run-1, run-2 and run-3 itself.
# stop at the first one that fails
for run in 1 2 3; do
    echo "=== $WORKERS $POLICY: run $run of 3 ==="
    if ! bash "$TOOLS_DIR/run_case.sh" "$WORKERS" "$POLICY" "$RESULTS_DIR/run-$run"; then
        echo "Error: run $run failed (see $RESULTS_DIR/run-$run/server.log)." >&2
        exit 1
    fi
done

# show the folder's permissions (-d for the folder itself, not what's inside)
echo "All 3 runs succeeded. Permissions of the results directory:"
ls -ld "$RESULTS_DIR"