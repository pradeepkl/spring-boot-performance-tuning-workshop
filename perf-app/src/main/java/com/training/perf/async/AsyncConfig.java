package com.training.perf.async;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableAsync;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

/**
 * The executor that runs report jobs. Its three settings come from app.async.*, so the lab
 * changes them by restarting the app (labs/lab6/restart-async.sh), not by editing code.
 * The default queue capacity is effectively unbounded, which is the broken case in Lab 6.
 * Used for: async processing and executor tuning (Day 2, async lab).
 */
@Configuration
@EnableAsync
public class AsyncConfig {

    @Bean(name = "reportExecutor")
    public ThreadPoolTaskExecutor reportExecutor(
            @Value("${app.async.core-pool-size:2}") int corePoolSize,
            @Value("${app.async.max-pool-size:20}") int maxPoolSize,
            @Value("${app.async.queue-capacity:2147483647}") int queueCapacity) {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        executor.setThreadNamePrefix("report-");
        executor.setCorePoolSize(corePoolSize);
        executor.setMaxPoolSize(maxPoolSize);
        executor.setQueueCapacity(queueCapacity);
        return executor;
    }
}
