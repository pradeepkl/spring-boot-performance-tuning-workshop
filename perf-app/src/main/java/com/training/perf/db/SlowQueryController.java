package com.training.perf.db;

import org.springframework.context.annotation.Profile;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * GET /api/orders/slow?seconds=0.2 holds one HikariCP connection for the given time.
 * Only exists on the "mysql" profile, so labs 1 to 4 (H2) are unaffected.
 */
@RestController
@Profile("mysql")
public class SlowQueryController {

    static final double MAX_SECONDS = 5.0;

    private final SlowQueryService service;

    public SlowQueryController(SlowQueryService service) {
        this.service = service;
    }

    @GetMapping("/api/orders/slow")
    public Map<String, Object> slow(@RequestParam(defaultValue = "0.2") double seconds) {
        double bounded = Math.max(0.0, Math.min(seconds, MAX_SECONDS));
        return service.sleepOnDatabase(bounded);
    }
}
