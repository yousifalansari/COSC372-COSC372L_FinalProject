#!/bin/bash
# Our own tests, as the README asks: selection order (FIFO and SFF),
# equal-size ties, full and empty queues, and shutdown with idle workers.
#
# Run from the project root after building the server:
#   make wserver
#   bash student_implementation/tests/run_tests.sh
#
# Each test starts the real server with TRACE=1, sends requests with curl,
# and checks the "TAKE id=... bytes=... waiting=..." lines that
# record_selection() prints to stderr. TAKE lines follow selection order,
# not response order, which is what the README says to check.
# Every test's output is saved in student_implementation/tests/outputs/.

set -u
export LC_ALL=C

server=./wserver
port=${PORT:-8013}
outputs=student_implementation/tests/outputs
header="completed,failed,mean_queue_seconds,mean_service_seconds"
failures=0

[ -x "$server" ] || { echo "Build the server first with make wserver" >&2; exit 1; }
mkdir -p "$outputs"
: > "$outputs/summary.txt"

# Test files with known sizes, made the same way as make_fixtures.sh.
# a100, b10, c50, d10 are the README's SFF example (A=100, B=10, C=50, D=10).
root=$(mktemp -d "${TMPDIR:-/tmp}/cosc372-tests.XXXXXX")
trap 'rm -rf "$root"' EXIT
dd if=/dev/zero of="$root/a100.txt" bs=100 count=1 2>/dev/null
dd if=/dev/zero of="$root/b10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$root/c50.txt" bs=50 count=1 2>/dev/null
dd if=/dev/zero of="$root/d10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$root/e10.txt" bs=10 count=1 2>/dev/null
dd if=/dev/zero of="$root/f10.txt" bs=10 count=1 2>/dev/null
# A large file downloaded slowly keeps a worker busy so other requests queue up.
dd if=/dev/zero of="$root/busy.bin" bs=1048576 count=4 2>/dev/null
busy_bytes=4194304

pass() { echo "PASS: $1" | tee -a "$outputs/summary.txt"; }
fail() { echo "FAIL: $1" | tee -a "$outputs/summary.txt"; failures=$((failures + 1)); }

# start_server NAME OPTIONS...
# Runs the server in the background with tracing on and waits until it answers.
# stdout (the CSV) goes to NAME.csv and stderr (the TAKE lines) to NAME.trace.
start_server() {
    name=$1
    shift
    TRACE=1 "$server" -d "$root" -p "$port" "$@" > "$outputs/$name.csv" 2> "$outputs/$name.trace" &
    server_pid=$!
    : > "$outputs/$name.http"
    for attempt in $(seq 1 40); do
        # A missing file gets a 404 and does not count towards -n (same probe as run_case.sh).
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 \
            "http://127.0.0.1:$port/__test_ready_probe__" 2>/dev/null)
        [ "$code" = 404 ] && return 0
        sleep 0.1
    done
    kill "$server_pid" 2>/dev/null
    wait "$server_pid" 2>/dev/null
    return 1
}

# get FILE [CURL OPTIONS...]: request one file and log its HTTP status.
get() {
    file=$1
    shift
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 "$@" "http://127.0.0.1:$port/$file")
    echo "$file $code" >> "$outputs/$name.http"
}

# send_while_busy FILE...: occupy the only worker with a slow download,
# then send FILE... one at a time so they arrive in this order and queue up.
send_while_busy() {
    get busy.bin --limit-rate 1M &
    client_pids=$!
    sleep 0.5
    for file in "$@"; do
        get "$file" &
        client_pids="$client_pids $!"
        sleep 0.2
    done
    for pid in $client_pids; do wait "$pid"; done
}

# finish_server: the server must exit on its own after -n requests.
# Returns the server's exit status, or 1 if it had to be killed.
finish_server() {
    for attempt in $(seq 1 50); do
        kill -0 "$server_pid" 2>/dev/null || break
        sleep 0.1
    done
    if kill -0 "$server_pid" 2>/dev/null; then
        kill "$server_pid" 2>/dev/null
        wait "$server_pid" 2>/dev/null
        return 1
    fi
    wait "$server_pid"
}

# Sizes of the selected requests, in selection order, e.g. "4194304 10 10 50 100".
taken_sizes() { grep '^TAKE' "$outputs/$1.trace" | sed 's/.*bytes=\([0-9]*\).*/\1/' | tr '\n' ' ' | sed 's/ $//'; }

# Requests of the same size must be selected in arrival order (increasing IDs).
ties_in_arrival_order() {
    grep '^TAKE' "$outputs/$1.trace" | sed 's/TAKE id=\([0-9]*\) bytes=\([0-9]*\).*/\1 \2/' |
        awk '$2 == size && $1 < id { bad = 1 } { id = $1; size = $2 } END { exit bad }'
}

# The request selected right after the busy one must see all others waiting.
# If not, the worker was not kept busy long enough and the order test proves nothing.
queue_was_full_of() {
    second=$(grep '^TAKE' "$outputs/$1.trace" | sed -n 2p)
    case "$second" in *"waiting=$2") return 0 ;; *) return 1 ;; esac
}

all_ok() { ! grep -qv ' 200$' "$outputs/$1.http"; }

stats_header_ok() { [ "$(head -n 1 "$outputs/$1.csv")" = "$header" ]; }

# check_run NAME STATUS COUNT: common checks after every test.
check_run() {
    if [ "$2" -eq 0 ]; then pass "$1: server exited on its own with status 0"
    else fail "$1: server did not exit cleanly (status $2)"; fi
    if all_ok "$1"; then pass "$1: every request returned 200"
    else fail "$1: a request did not return 200 (see $1.http)"; fi
    if [ "$(grep -c '^TAKE' "$outputs/$1.trace")" -eq "$3" ]; then pass "$1: $3 requests selected"
    else fail "$1: expected $3 TAKE lines (see $1.trace)"; fi
    if stats_header_ok "$1"; then pass "$1: statistics CSV header"
    else fail "$1: wrong or missing statistics CSV header (see $1.csv)"; fi
}

# ---------------------------------------------------------------------------
echo "== FIFO selection order"
if start_server fifo -t 1 -b 8 -s FIFO -n 5; then
    send_while_busy a100.txt b10.txt c50.txt d10.txt
    finish_server; status=$?
    check_run fifo "$status" 5
    if queue_was_full_of fifo 3; then pass "fifo: the other 4 requests queued behind the busy one"
    else fail "fifo: requests did not queue up, so the order was not tested (see fifo.trace)"; fi
    if [ "$(taken_sizes fifo)" = "$busy_bytes 100 10 50 10" ]; then pass "fifo: arrival order A, B, C, D"
    else fail "fifo: expected sizes $busy_bytes 100 10 50 10, got $(taken_sizes fifo)"; fi
else
    fail "fifo: server did not start (see fifo.trace)"
fi

# ---------------------------------------------------------------------------
echo "== SFF selection order (README example)"
if start_server sff -t 1 -b 8 -s SFF -n 5; then
    send_while_busy a100.txt b10.txt c50.txt d10.txt
    finish_server; status=$?
    check_run sff "$status" 5
    if queue_was_full_of sff 3; then pass "sff: the other 4 requests queued behind the busy one"
    else fail "sff: requests did not queue up, so the order was not tested (see sff.trace)"; fi
    if [ "$(taken_sizes sff)" = "$busy_bytes 10 10 50 100" ] && ties_in_arrival_order sff; then
        pass "sff: smallest first, B before D: B, D, C, A"
    else fail "sff: expected B, D, C, A, got sizes $(taken_sizes sff) (see sff.trace)"; fi
else
    fail "sff: server did not start (see sff.trace)"
fi

# ---------------------------------------------------------------------------
echo "== SFF with equal sizes keeps arrival order"
if start_server ties -t 1 -b 8 -s SFF -n 5; then
    send_while_busy b10.txt d10.txt e10.txt f10.txt
    finish_server; status=$?
    check_run ties "$status" 5
    if queue_was_full_of ties 3; then pass "ties: the other 4 requests queued behind the busy one"
    else fail "ties: requests did not queue up, so the order was not tested (see ties.trace)"; fi
    if ties_in_arrival_order ties; then pass "ties: equal sizes selected in arrival order"
    else fail "ties: equal sizes were not selected in arrival order (see ties.trace)"; fi
else
    fail "ties: server did not start (see ties.trace)"
fi

# ---------------------------------------------------------------------------
echo "== Full queue (capacity 1)"
if start_server full -t 1 -b 1 -s FIFO -n 5; then
    send_while_busy a100.txt b10.txt c50.txt d10.txt
    finish_server; status=$?
    check_run full "$status" 5
    # With capacity 1, nothing can be left waiting after a selection.
    if ! grep '^TAKE' "$outputs/full.trace" | grep -qv 'waiting=0$'; then
        pass "full: never more than 1 request waiting"
    else fail "full: more than 1 request was waiting with -b 1 (see full.trace)"; fi
    if [ "$(taken_sizes full)" = "$busy_bytes 100 10 50 10" ]; then pass "full: still served in arrival order"
    else fail "full: expected sizes $busy_bytes 100 10 50 10, got $(taken_sizes full)"; fi
else
    fail "full: server did not start (see full.trace)"
fi

# ---------------------------------------------------------------------------
echo "== Empty queue: shutdown with idle workers"
if start_server idle -t 8 -b 8 -s FIFO -n 1; then
    get b10.txt
    finish_server; status=$?
    check_run idle "$status" 1
    # 7 workers never got work and were waiting on an empty queue; they must all exit.
    if [ "$(sed -n 2p "$outputs/idle.csv" | cut -d, -f1,2)" = "1,0" ]; then
        pass "idle: statistics show 1 completed, 0 failed"
    else fail "idle: expected 1 completed and 0 failed (see idle.csv)"; fi
else
    fail "idle: server did not start (see idle.trace)"
fi

# ---------------------------------------------------------------------------
echo
if [ "$failures" -eq 0 ]; then
    echo "All tests passed. Outputs are in $outputs/"
else
    echo "$failures check(s) failed. Outputs are in $outputs/" >&2
    exit 1
fi
