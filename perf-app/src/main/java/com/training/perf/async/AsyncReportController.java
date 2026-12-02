package com.training.perf.async;

import org.springframework.core.task.TaskRejectedException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * POST /api/async/reports?ms=200 accepts a report job and returns 202 at once.
 * If the executor cannot take the job (queue full, with a bounded queue), it returns 503.
 * GET /api/async/stats shows the queue, the threads and the completion lag.
 * Used for: async processing and executor tuning (Day 2, async lab).
 */
@RestController
public class AsyncReportController {

    static final long MAX_WORK_MS = 5_000;

    private final AsyncReportService service;
    private final AsyncReportStats stats;
    private final ThreadPoolTaskExecutor executor;

    public AsyncReportController(AsyncReportService service, AsyncReportStats stats,
                            @Qualifier("reportExecutor") ThreadPoolTaskExecutor executor) {
        this.service = service;
        this.stats = stats;
        this.executor = executor;
    }

    @PostMapping("/api/async/reports")
    public ResponseEntity<Map<String, Object>> submit(@RequestParam(defaultValue = "200") long ms) {
        long workMs = Math.max(0, Math.min(ms, MAX_WORK_MS));
        try {
            service.build(System.nanoTime(), workMs);
            stats.recordAccepted();
            return ResponseEntity.status(HttpStatus.ACCEPTED).body(Map.of("status", "accepted", "workMs", workMs));
        } catch (TaskRejectedException e) {
            stats.recordRejected();
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).body(Map.of("status", "rejected", "reason", "queue full"));
        }
    }

    @GetMapping("/api/async/stats")
    public Map<String, Object> stats() {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("queued", executor.getThreadPoolExecutor().getQueue().size());
        out.put("running", executor.getActiveCount());
        out.put("poolThreads", executor.getPoolSize());
        out.put("maxPoolThreads", executor.getMaxPoolSize());
        out.put("accepted", stats.accepted());
        out.put("rejected", stats.rejected());
        out.put("completed", stats.completed());
        out.put("lastLagMs", stats.lastLagMs());
        out.put("maxLagMs", stats.maxLagMs());
        return out;
    }
}
