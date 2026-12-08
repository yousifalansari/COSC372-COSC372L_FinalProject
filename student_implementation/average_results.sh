#!/bin/bash
# averages the 3 runs of each configuration for the report
# run from the project root after all 5 benchmarks:
#   bash student_implementation/average_results.sh
# prints a table and saves it to results/averages.csv

results=${1:-results}
out="$results/averages.csv"

# all 5 have to be there before we write anything
for config in sequential fifo2 fifo4 sff2 sff4; do
    if [ ! -d "$results/$config" ]; then
        echo "missing $results/$config, run benchmark.sh for it first" >&2
        exit 1
    fi
done

echo "config,runs,throughput_req_per_s,mean_response_s,failed,completed,mean_queue_s,mean_service_s" > "$out"

for config in sequential fifo2 fifo4 sff2 sff4; do
    # summary.csv: attempted,successful,failed,elapsed_seconds,requests_per_second,mean_success_seconds
    # server_stats.csv: completed,failed,mean_queue_seconds,mean_service_seconds (empty for sequential)
    for run in 1 2 3; do
        sed -n 2p "$results/$config/run-$run/summary.csv" | tr '\n' ','
        sed -n 2p "$results/$config/run-$run/server_stats.csv"
        echo
    done | awk -F, -v config="$config" '
        NF >= 6 {
            runs++
            throughput += $5
            response += $6
            failed += $3
            if ($7 != "") { completed += $7; queue += $9; service += $10; has_stats = 1 }
        }
        END {
            if (has_stats)
                printf "%s,%d,%.3f,%.6f,%.1f,%.1f,%.6f,%.6f\n", config, runs,
                    throughput/runs, response/runs, failed/runs, completed/runs, queue/runs, service/runs
            else
                printf "%s,%d,%.3f,%.6f,%.1f,NA,NA,NA\n", config, runs,
                    throughput/runs, response/runs, failed/runs
        }' >> "$out"
done

column -t -s, "$out"
echo "saved to $out"
