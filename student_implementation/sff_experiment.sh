#!/bin/bash
# extra experiment, not one of the 5 required configurations.
# in the required benchmark the queue is almost always empty, so fifo and sff look the same.
# here we make the queue fill up: one worker, one slow download keeps it busy, then
# 4 large and 4 small requests arrive in the order L S L S L S L S and all have to wait.
# large downloads are read at about 1 MB/s (like slow clients) so each one keeps the worker busy.
# fifo serves them in arrival order, sff should serve the 4 small ones first.
# run from the project root after make wserver and make fixtures:
#   bash student_implementation/sff_experiment.sh NEW_RESULTS_DIRECTORY

if [ "$#" -ne 1 ]; then
    echo "usage: bash $0 NEW_RESULTS_DIRECTORY" >&2
    exit 1
fi
dir=$1
port=8014

if [ -e "$dir" ]; then
    echo "error: $dir already exists, pick a new folder" >&2
    exit 1
fi
if [ ! -x ./wserver ] || [ ! -f www/large.bin ]; then
    echo "error: run make wserver and make fixtures first" >&2
    exit 1
fi
mkdir -p "$dir" || exit 1
chmod 700 "$dir"

# slow_large: download large.bin at a steady ~1 MB/s and print the seconds it took.
# curl --limit-rate averages over the whole request, including time spent waiting in our
# queue, so after a wait it reads the start at full speed and the server finishes instantly.
# this reader takes 16 KB every 16 ms from the start, like a slow client really would.
slow_large() {
    python3 - "$port" <<'EOF'
import socket, sys, time
start = time.time()
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 16384)
s.connect(('127.0.0.1', int(sys.argv[1])))
s.sendall(b'GET /large.bin HTTP/1.0\r\n\r\n')
while s.recv(16384):
    time.sleep(0.016)
print('%.6f' % (time.time() - start))
EOF
}

# run_one POLICY RUN
run_one() {
    out="$dir/$1-run-$2"
    mkdir -p "$out"

    # 1 worker, room for 16, stop after the busy request + 8 more
    TRACE=1 ./wserver -d www -p $port -t 1 -b 16 -s $1 -n 9 > "$out/server_stats.csv" 2> "$out/server.log" &
    server=$!

    # wait until it answers (a missing file doesn't count towards -n)
    for try in $(seq 1 50); do
        code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 "http://127.0.0.1:$port/not_there")
        [ "$code" = 404 ] && break
        sleep 0.1
    done

    # keep the only worker busy so everything after this has to queue
    curl -s -o /dev/null --limit-rate 500K "http://127.0.0.1:$port/large.bin" &
    busy=$!
    sleep 0.5

    # 8 requests, 0.1 s apart so they arrive in this order
    order=1
    clients=""
    for file in large small large small large small large small; do
        if [ $file = large ]; then
            ( t=$(slow_large)
              echo "$order,large,$t" > "$out/request-$order" ) &
        else
            ( t=$(curl -s -o /dev/null -w '%{time_total}' "http://127.0.0.1:$port/small.txt")
              echo "$order,small,$t" > "$out/request-$order" ) &
        fi
        clients="$clients $!"
        order=$((order + 1))
        sleep 0.1
    done
    for pid in $clients $busy; do
        wait $pid
    done
    wait $server

    # one csv per run: arrival order, file, client response time
    echo "order,file,seconds" > "$out/requests.csv"
    for n in 1 2 3 4 5 6 7 8; do
        cat "$out/request-$n" >> "$out/requests.csv"
        rm "$out/request-$n"
    done
    echo "$1 run $2: $(grep -c TAKE "$out/server.log") requests picked"
}

for policy in FIFO SFF; do
    for run in 1 2 3; do
        run_one $policy $run
    done
done

# mean response time of the small and the large files for each policy, over all 3 runs
echo "policy,file,mean_seconds,min_seconds,max_seconds" > "$dir/summary.csv"
for policy in FIFO SFF; do
    for file in small large; do
        cat "$dir/$policy"-run-*/requests.csv | awk -F, -v p=$policy -v f=$file '
            $2 == f { n++; sum += $3; if (n == 1 || $3 < lo) lo = $3; if ($3 > hi) hi = $3 }
            END { printf "%s,%s,%.3f,%.3f,%.3f\n", p, f, sum / n, lo, hi }' >> "$dir/summary.csv"
    done
done
column -t -s, "$dir/summary.csv"
