package com.training.perf.io;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.RestClient;

import java.util.Map;

/**
 * I/O-bound endpoint: makes sequential HTTP calls to a downstream service.
 * While waiting for each response the Tomcat thread does no CPU work, so CPU stays low
 * while latency grows with every call.
 *
 * Setup: the downstream is a second instance of this application on port 8081, which serves
 * GET /api/slow?delayMs=N. See the README for how to start it.
 *
 * Used for: I/O-bound diagnosis, cascading latency, and HTTP connection/timeout lab (Day 2).
 */
@RestController
public class IoController {

    static final int MAX_CALLS = 10;

    private final RestClient downstream;

    public IoController(RestClient downstreamRestClient) {
        this.downstream = downstreamRestClient;
    }

    @GetMapping("/api/io")
    public Map<String, Object> io(@RequestParam(defaultValue = "1") int calls,
                                  @RequestParam(defaultValue = "100") long delayMs) {
        int n = Math.max(1, Math.min(calls, MAX_CALLS));
        long delay = Math.max(0, Math.min(delayMs, 60_000));
        long totalSlept = 0;
        for (int i = 0; i < n; i++) {
            @SuppressWarnings("unchecked")
            Map<String, Object> body = downstream.get()
                    .uri("/api/slow?delayMs={d}", delay)
                    .retrieve()
                    .body(Map.class);
            totalSlept += ((Number) body.get("sleptMs")).longValue();
        }
        return Map.of("calls", n, "downstreamSleptMs", totalSlept);
    }
}
