#!/bin/bash
# runs one configuration 3 times with the supplied helper and keeps the results together
# run from the project root:
#   bash student_implementation/benchmark.sh WORKERS POLICY NEW_RESULTS_DIRECTORY

# need all 3 arguments
if [ "$#" -ne 3 ]; then
    echo "usage: bash $0 WORKERS POLICY NEW_RESULTS_DIRECTORY" >&2
    exit 1
fi
workers=$1
policy=$2
dir=$3

# only these five configurations
case "$workers $policy" in
    "seq FIFO" | "2 FIFO" | "4 FIFO" | "2 SFF" | "4 SFF") ;;
    *)
        echo "error: '$workers $policy' not allowed, use seq FIFO, 2 FIFO, 4 FIFO, 2 SFF or 4 SFF" >&2
        exit 1
        ;;
esac

# never reuse an old results folder
if [ -e "$dir" ]; then
    echo "error: $dir already exists, pick a new folder" >&2
    exit 1
fi

# new folder that only the owner can use (700 = rwx for the owner, nothing for anyone else)
mkdir -p "$dir" || exit 1
chmod 700 "$dir"

# no tracing while measuring, and tell the helper where its tools are
unset TRACE
export TOOLS_DIR=supplied_do_not_modify/tools

# 3 runs, the helper makes run-1, run-2 and run-3 itself. stop at the first one that fails
for run in 1 2 3; do
    echo "run $run of 3: $workers $policy"
    if ! bash "$TOOLS_DIR/run_case.sh" "$workers" "$policy" "$dir/run-$run"; then
        echo "error: run $run failed, see $dir/run-$run/server.log" >&2
        exit 1
    fi
done

# show the folder's permissions (-d so it shows the folder itself, not what's inside)
ls -ld "$dir"
