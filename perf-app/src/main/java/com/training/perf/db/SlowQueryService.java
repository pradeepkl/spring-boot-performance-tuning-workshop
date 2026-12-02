package com.training.perf.db;

import jakarta.persistence.EntityManager;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Runs a query that takes a fixed time on the database server (MySQL SLEEP).
 * The connection stays checked out from HikariCP for the whole call, the same way a slow
 * query holds a connection. Used for: HikariCP pool sizing (Day 2, database lab).
 */
@Service
@Profile("mysql")
public class SlowQueryService {

    private final EntityManager entityManager;

    public SlowQueryService(EntityManager entityManager) {
        this.entityManager = entityManager;
    }

    @Transactional(readOnly = true)
    public Map<String, Object> sleepOnDatabase(double seconds) {
        long start = System.nanoTime();
        Object databaseResult = entityManager
                .createNativeQuery("SELECT SLEEP(:seconds)")
                .setParameter("seconds", seconds)
                .getSingleResult();
        long elapsedMs = (System.nanoTime() - start) / 1_000_000;
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("requestedSeconds", seconds);
        result.put("elapsedMs", elapsedMs);
        result.put("databaseResult", databaseResult);
        return result;
    }
}
