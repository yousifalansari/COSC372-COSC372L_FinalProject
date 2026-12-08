#!/bin/bash
# our server tests: fifo order, sff order, equal sizes, capacity one (full queue),
# and an empty queue with idle workers at shutdown.
# each test runs ./wserver with TRACE=1, which prints a TAKE line every time a worker
# picks a request. we check the order of those lines (the order requests were picked),
# not the order the downloads finished.
# run from the project root after make wserver (or just: make test)

out=student_implementation/tests/outputs
port=8013
failures=0

if [ ! -x ./wserver ]; then
    echo "build the server first: make wserver" >&2
    exit 1
fi

# only one test run at a time. two runs would share port 8013 and the output files,
# so each server would get the other run's requests and both runs would fail.
# mkdir fails if the folder already exists, so only one run can get the lock
lock=${TMPDIR:-/tmp}/cosc372-run-tests.lock
if ! mkdir "$lock" 2>/dev/null; then
    echo "another test run is already going, wait for it to finish and try again" >&2
    echo "(if none is running, remove $lock)" >&2
    exit 1
fi
trap 'rm -rf "$lock"' EXIT

mkdir -p "$out"
: > "$out/summary.txt"

# test files with known sizes, made like make_fixtures.sh does.
# a100, b10, c50, d10 are the handout example (A=100, B=10, C=50, D=10)
files=$(mktemp -d)
trap 'rm -rf "$files" "$lock"' EXIT
dd if=/dev/zero of="$files/a100.txt" bs=100 count=1 2>/dev/null
dd if=/dev/zero of="$files/b10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$files/c50.txt" bs=50 count=1 2>/dev/null
dd if=/dev/zero of="$files/d10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$files/e10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$files/f10.txt" bs=10 count=1 2>/dev/null
# 4 MB downloaded slowly keeps a worker busy while the other requests pile up
dd if=/dev/zero of="$files/busy.bin" bs=1048576 count=4 2>/dev/null
busy=4194304

pass() {
    echo "PASS: $1" | tee -a "$out/summary.txt"
}

fail() {
    echo "FAIL: $1" | tee -a "$out/summary.txt"
    failures=$((failures + 1))
}

# start_server NAME OPTIONS
# the csv (stdout) goes to NAME.csv and the TAKE lines (stderr) go to NAME.trace
start_server() {
    name=$1
    TRACE=1 ./wserver -d "$files" -p $port $2 > "$out/$name.csv" 2> "$out/$name.trace" &
    server=$!
    : > "$out/$name.http"

    # wait until it answers. a missing file gets a 404 and doesn't count towards -n
    for try in $(seq 1 50); do
        if ! kill -0 $server 2>/dev/null; then
            break  # the server already quit, no point waiting
        fi
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 "http://127.0.0.1:$port/not_there")
        if [ "$code" = 404 ]; then
            return
        fi
        sleep 0.1
    done

    # it never answered, so none of the other tests can work either
    echo "FAIL: $name: the server never answered on port $port, see $out/$name.trace" | tee -a "$out/summary.txt" >&2
    kill $server 2>/dev/null
    exit 1
}

# get FILE [CURL OPTIONS]: download a file and save its http code in NAME.http
get() {
    curl -s -o /dev/null -w '%{http_code}\n' "${@:2}" "http://127.0.0.1:$port/$1" >> "$out/$name.http"
}

# send_while_busy FILE...: keep the only worker busy, then send the files one by one
# so they arrive in this order and have to wait in the queue
send_while_busy() {
    get busy.bin --limit-rate 1M &
    clients=$!
    sleep 0.5
    for file in "$@"; do
        get "$file" &
        clients="$clients $!"
        sleep 0.2
    done
    for pid in $clients; do
        wait $pid
    done
}

# the server has to stop on its own after -n requests. give it 5 seconds
wait_for_server() {
    for try in $(seq 1 50); do
        if ! kill -0 $server 2>/dev/null; then
            wait $server
            status=$?
            return
        fi
        sleep 0.1
    done
    kill $server
    wait $server 2>/dev/null
    status=1
}

# server exited by itself with 0, every download got a 200, and the stats csv has its header
finished_ok() {
    [ $status -eq 0 ] &&
        ! grep -qv '^200$' "$out/$1.http" &&
        [ "$(head -n 1 "$out/$1.csv")" = "completed,failed,mean_queue_seconds,mean_service_seconds" ]
}

# file sizes in the order they were picked, e.g. "4194304 10 10 50 100"
sizes() {
    grep TAKE "$out/$1.trace" | sed 's/.*bytes=\([0-9]*\).*/\1/' | xargs
}

# request ids in the order they were picked
ids() {
    grep TAKE "$out/$1.trace" | sed 's/TAKE id=\([0-9]*\).*/\1/' | xargs
}

# right after the busy request, all 4 others should have been waiting.
# if not, the order test didn't really test anything
queue_filled() {
    grep TAKE "$out/$1.trace" | sed -n 2p | grep -q 'waiting=3$'
}

echo "== fifo order"
start_server fifo "-t 1 -b 8 -s FIFO -n 5"
send_while_busy a100.txt b10.txt c50.txt d10.txt
wait_for_server
if finished_ok fifo; then pass "fifo: served everything and stopped on its own"; else fail "fifo: see fifo.trace and fifo.http"; fi
if queue_filled fifo && [ "$(sizes fifo)" = "$busy 100 10 50 10" ]; then
    pass "fifo: picked A, B, C, D (arrival order)"
else
    fail "fifo: expected sizes $busy 100 10 50 10, got $(sizes fifo)"
fi
# the 4 small ones sat in the queue behind the slow download, and that download took a while
# to send, so both averages have to be well above 0 (make check only checks they're not negative)
if awk -F, 'NR == 2 { exit !($1 == 5 && $2 == 0 && $3 > 0.1 && $4 > 0.1) }' "$out/fifo.csv"; then
    pass "fifo: stats show 5 completed, 0 failed, and real queue and service times"
else
    fail "fifo: wrong stats, see fifo.csv"
fi

echo "== sff order (handout example)"
start_server sff "-t 1 -b 8 -s SFF -n 5"
send_while_busy a100.txt b10.txt c50.txt d10.txt
wait_for_server
if finished_ok sff; then pass "sff: served everything and stopped on its own"; else fail "sff: see sff.trace and sff.http"; fi
if queue_filled sff && [ "$(sizes sff)" = "$busy 10 10 50 100" ]; then
    pass "sff: picked smallest first (10, 10, 50, 100)"
else
    fail "sff: expected sizes $busy 10 10 50 100, got $(sizes sff)"
fi

echo "== sff with equal sizes"
start_server ties "-t 1 -b 8 -s SFF -n 5"
send_while_busy b10.txt d10.txt e10.txt f10.txt
wait_for_server
if finished_ok ties; then pass "ties: served everything and stopped on its own"; else fail "ties: see ties.trace and ties.http"; fi
# same sizes, so the ids should come out in increasing (arrival) order
sorted=$(ids ties | tr ' ' '\n' | sort -n | xargs)
if queue_filled ties && [ "$(ids ties)" = "$sorted" ]; then
    pass "ties: equal sizes picked in arrival order"
else
    fail "ties: ids picked in order $(ids ties)"
fi

echo "== capacity one (full queue)"
start_server full "-t 1 -b 1 -s FIFO -n 5"
send_while_busy a100.txt b10.txt c50.txt d10.txt
wait_for_server
if finished_ok full; then pass "full: served everything and stopped on its own"; else fail "full: see full.trace and full.http"; fi
# with room for 1, nothing can be left waiting after a worker takes one
if ! grep TAKE "$out/full.trace" | grep -qv 'waiting=0$' && [ "$(sizes full)" = "$busy 100 10 50 10" ]; then
    pass "full: never more than 1 waiting, still in arrival order"
else
    fail "full: see full.trace"
fi

echo "== empty queue, idle workers at shutdown"
# 8 workers but only 1 request, so 7 of them wait on an empty queue the whole time
start_server idle "-t 8 -b 8 -s FIFO -n 1"
get b10.txt
wait_for_server
if finished_ok idle; then pass "idle: all 8 workers stopped and the server exited on its own"; else fail "idle: see idle.trace"; fi
if [ "$(sed -n 2p "$out/idle.csv" | cut -d, -f1,2)" = "1,0" ]; then
    pass "idle: stats show 1 completed, 0 failed"
else
    fail "idle: wrong stats, see idle.csv"
fi

echo
if [ $failures -eq 0 ]; then
    echo "All server tests passed. Outputs are in $out/"
else
    echo "$failures server test(s) failed. Outputs are in $out/" >&2
    exit 1
fi
