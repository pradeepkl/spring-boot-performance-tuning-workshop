package com.training.perf.load;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Simulates a blocking I/O call (for example a slow downstream service or a slow query).
 * Each request holds a Tomcat worker thread for the whole delay.
 * Used for: Tomcat thread saturation (Day 1, Tomcat lab).
 */
@RestController
public class SlowController {

    static final long MAX_DELAY_MS = 60_000;

    @GetMapping("/api/slow")
    public Map<String, Object> slow(@RequestParam(defaultValue = "200") long delayMs) throws InterruptedException {
        long delay = Math.max(0, Math.min(delayMs, MAX_DELAY_MS));
        Thread.sleep(delay);
        return Map.of("sleptMs", delay);
    }
}
