package com.training.perf.load;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Allocation-heavy endpoint: builds a large temporary report on every request.
 * Each call creates roughly rows x 1 KB of short-lived objects, so it drives young-generation GC.
 * Used for: heap sizing, GC pause vs throughput, and allocation profiling.
 */
@RestController
public class ReportController {

    static final int MAX_ROWS = 200_000;
    private static final String FILLER = "x".repeat(1000);

    @GetMapping("/api/report")
    public Map<String, Object> report(@RequestParam(defaultValue = "20000") int rows) {
        int n = Math.max(1, Math.min(rows, MAX_ROWS));
        List<String> lines = new ArrayList<>(n);
        for (int i = 0; i < n; i++) {
            lines.add("row=" + i + ";" + FILLER);
        }
        long totalChars = 0;
        for (String line : lines) {
            totalChars += line.length();
        }
        return Map.of("rows", n, "approxBytes", totalChars * 2);
    }
}
