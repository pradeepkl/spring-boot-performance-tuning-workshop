package com.training.perf.load;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Lock-contention endpoint: every request serialises on one monitor and holds it for holdMs.
 * Maximum throughput is roughly 1000 / holdMs requests per second, no matter how many threads Tomcat has.
 * Used for: thread-state analysis (BLOCKED threads in thread dumps) and contention diagnosis.
 */
@RestController
public class LockController {

    static final long MAX_HOLD_MS = 5_000;
    private static final Object SHARED_LOCK = new Object();

    @GetMapping("/api/locked")
    public Map<String, Object> locked(@RequestParam(defaultValue = "20") long holdMs) throws InterruptedException {
        long hold = Math.max(0, Math.min(holdMs, MAX_HOLD_MS));
        synchronized (SHARED_LOCK) {
            Thread.sleep(hold);
        }
        return Map.of("heldMs", hold);
    }
}
