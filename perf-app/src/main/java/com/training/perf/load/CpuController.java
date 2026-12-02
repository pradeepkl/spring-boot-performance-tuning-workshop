package com.training.perf.load;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Map;

/**
 * CPU-bound endpoint: repeated SHA-256 hashing. Holds a CPU core for the whole request.
 * Used for: CPU saturation, CPU throttling in containers, and JFR hot-method profiling.
 */
@RestController
public class CpuController {

    static final int MAX_ITERATIONS = 5_000_000;

    @GetMapping("/api/cpu")
    public Map<String, Object> cpu(@RequestParam(defaultValue = "20000") int iterations) {
        int n = Math.max(1, Math.min(iterations, MAX_ITERATIONS));
        return Map.of("iterations", n, "checksum", burn(n));
    }

    /** Hot method: visible in JFR CPU profiles and thread dumps while under load. */
    static String burn(int iterations) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] block = new byte[64];
            for (int i = 0; i < iterations; i++) {
                block[0] = (byte) i;
                block = digest.digest(block);
            }
            return HexFormat.of().formatHex(block, 0, 8);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
