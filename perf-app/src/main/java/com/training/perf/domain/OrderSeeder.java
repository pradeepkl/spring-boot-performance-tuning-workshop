package com.training.perf.domain;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Seeds the orders table at startup so that GET /api/orders/{id} has real rows to read.
 * The number of rows is controlled by app.seed.orders (default 10000).
 */
@Component
public class OrderSeeder implements CommandLineRunner {

    private static final Logger log = LoggerFactory.getLogger(OrderSeeder.class);
    private static final String[] STATUSES = {"NEW", "PAID", "SHIPPED", "DELIVERED", "CANCELLED"};

    private final OrderRepository repository;
    private final int count;

    public OrderSeeder(OrderRepository repository,
                       @Value("${app.seed.orders:10000}") int count) {
        this.repository = repository;
        this.count = count;
    }

    @Override
    @Transactional
    public void run(String... args) {
        if (count <= 0 || repository.count() > 0) {
            return;
        }
        Random random = new Random(42); // fixed seed: every run produces identical data
        Instant start = Instant.parse("2025-01-01T00:00:00Z");
        List<Order> batch = new ArrayList<>(1000);
        for (int i = 1; i <= count; i++) {
            batch.add(new Order(
                    "customer-" + random.nextInt(5000),
                    BigDecimal.valueOf(random.nextInt(100_000), 2),
                    STATUSES[random.nextInt(STATUSES.length)],
                    start.plus(random.nextInt(365), ChronoUnit.DAYS),
                    "Order note " + i + " - " + "x".repeat(random.nextInt(200))));
            if (batch.size() == 1000) {
                repository.saveAll(batch);
                batch.clear();
            }
        }
        repository.saveAll(batch);
        log.info("Seeded {} orders", count);
    }
}
