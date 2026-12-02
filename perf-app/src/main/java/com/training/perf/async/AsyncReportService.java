package com.training.perf.async;

import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;

/**
 * One report job. It sleeps for the given time to stand in for a slow report, then records
 * how long the job took from submit to finish (queue wait plus run time).
 */
@Service
public class AsyncReportService {

    private final AsyncReportStats stats;

    public AsyncReportService(AsyncReportStats stats) {
        this.stats = stats;
    }

    @Async("reportExecutor")
    public void build(long submittedAtNanos, long workMs) {
        try {
            Thread.sleep(workMs);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return;
        }
        long lagMs = (System.nanoTime() - submittedAtNanos) / 1_000_000;
        stats.recordCompleted(lagMs);
    }
}
