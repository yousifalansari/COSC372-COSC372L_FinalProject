#!/bin/bash
# Repeat the supplied performance test three times for ONE configuration.
# Usage (run it from the project root, where wserver, wserver-sequential and www are):
#     bash student_implementation/benchmark.sh WORKERS POLICY NEW_RESULTS_DIRECTORY
# Example:
#     bash student_implementation/benchmark.sh 2 FIFO results/fifo2
# Allowed cases: seq FIFO, 2 FIFO, 4 FIFO, 2 SFF, 4 SFF.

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
    echo "Error: www not found. Run 'bash make_fixtures.sh' first." >&2
    exit 1
fi