#!/bin/bash
# Repeat the supplied performance test three times for ONE configuration.
# Usage (run it from the project root, where wserver, wserver-sequential and www are):
#     bash student_implementation/benchmark.sh WORKERS POLICY NEW_RESULTS_DIRECTORY
# Example:
#     bash student_implementation/benchmark.sh 2 FIFO results/fifo2
# Allowed cases: seq FIFO, 2 FIFO, 4 FIFO, 2 SFF, 4 SFF.

# no tracing during measurements, and new files/folders are private
unset TRACE
umask 077

# 1. There must be exactly three arguments ($# is the number of arguments).
if [ "$#" -ne 3 ]; then
    echo "Usage: bash $0 WORKERS POLICY NEW_RESULTS_DIRECTORY" >&2
    exit 1
fi
WORKERS=$1
POLICY=$2
RESULTS_DIR=$3

# 2. Accept only the five configurations (case matches the pair of words).
case "$WORKERS $POLICY" in
    "seq FIFO" | "2 FIFO" | "4 FIFO" | "2 SFF" | "4 SFF") ;;
    *)
        echo "Error: '$WORKERS $POLICY' is not allowed." >&2
        echo "Allowed: seq FIFO, 2 FIFO, 4 FIFO, 2 SFF, 4 SFF" >&2
        exit 1
        ;;
esac

# 3. The helper script looks for the tools in TOOLS_DIR (exported so that the
#    helper, which is a separate process, can see it).
if [ -d supplied_do_not_modify/tools ]; then
    TOOLS_DIR=supplied_do_not_modify/tools
else
    TOOLS_DIR=tools      # flat layout (everything in one folder)
fi
export TOOLS_DIR

# 4. Check that the programs and test files exist BEFORE creating the results
#    directory, otherwise a failed start would leave a directory behind that
#    blocks the next attempt.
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


# 5. Never reuse an existing results directory.
if [ -e "$RESULTS_DIR" ]; then
    echo "Error: $RESULTS_DIR already exists. Choose a new directory." >&2
    exit 1
fi

# 6. Create it and make it private: 700 = rwx for the owner, nothing for
#    the group or others.
if ! mkdir -p "$RESULTS_DIR"; then
    echo "Error: could not create $RESULTS_DIR" >&2
    exit 1
fi
chmod 700 "$RESULTS_DIR"

# 7. Three repetitions. The helper creates run-1, run-2 and run-3 itself.
#    The first failure is reported and stops the whole script.
for run in 1 2 3; do
    echo "=== $WORKERS $POLICY: run $run of 3 ==="
    if ! bash "$TOOLS_DIR/run_case.sh" "$WORKERS" "$POLICY" "$RESULTS_DIR/run-$run"; then
        echo "Error: run $run failed (see $RESULTS_DIR/run-$run/server.log)." >&2
        exit 1
    fi
done

# 8. Show the permissions of the results directory (-l long format,
#    -d the directory itself, not its contents).
echo "All 3 runs succeeded. Permissions of the results directory:"
ls -ld "$RESULTS_DIR"