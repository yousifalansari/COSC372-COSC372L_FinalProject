#!/bin/bash
# averages the 3 runs of each configuration for the report
# run from the project root after all 5 benchmarks:
#   bash student_implementation/average_results.sh
# prints a table and saves it to results/averages.csv

results=${1:-results}
out="$results/averages.csv"

warnings=0

# check all 15 runs before writing anything. a missing or broken file stops us,
# failures or a wrong count just get a warning so we can see and explain them
for config in sequential fifo2 fifo4 sff2 sff4; do
    for run in 1 2 3; do
        dir="$results/$config/run-$run"

        # summary.csv: attempted,successful,failed,elapsed_seconds,requests_per_second,mean_success_seconds
        summary=$(sed -n 2p "$dir/summary.csv" 2>/dev/null)
        if [ "$(echo "$summary" | awk -F, '{ print NF }')" != 6 ]; then
            echo "error: $dir/summary.csv is missing or has no data row, run benchmark.sh for $config again" >&2
            exit 1
        fi
        if [ "$(echo "$summary" | cut -d, -f1,3)" != "80,0" ]; then
            echo "warning: $dir should have 80 attempted and 0 failed, got: $summary" >&2
            warnings=$((warnings + 1))
        fi

        # server_stats.csv: completed,failed,mean_queue_seconds,mean_service_seconds
        # (the sequential server doesn't write one)
        if [ "$config" != sequential ]; then
            stats=$(sed -n 2p "$dir/server_stats.csv" 2>/dev/null)
            if [ "$(echo "$stats" | awk -F, '{ print NF }')" != 4 ]; then
                echo "error: $dir/server_stats.csv is missing or has no data row" >&2
                exit 1
            fi
            if [ "$(echo "$stats" | cut -d, -f1,2)" != "80,0" ]; then
                echo "warning: $dir server stats should be 80 completed and 0 failed, got: $stats" >&2
                warnings=$((warnings + 1))
            fi
        fi
    done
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
if [ $warnings -gt 0 ]; then
    echo "$warnings warning(s) above, check those runs before using these averages" >&2
fi
