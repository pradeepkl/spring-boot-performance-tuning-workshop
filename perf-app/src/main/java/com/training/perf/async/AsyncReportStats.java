package com.training.perf.async;

import org.springframework.stereotype.Component;

import java.util.concurrent.atomic.AtomicLong;

/** Counts accepted, rejected and completed report jobs, and the completion lag of each job. */
@Component
public class AsyncReportStats {

    private final AtomicLong accepted = new AtomicLong();
    private final AtomicLong rejected = new AtomicLong();
    private final AtomicLong completed = new AtomicLong();
    private volatile long lastLagMs;
    private volatile long maxLagMs;

    public void recordAccepted() { accepted.incrementAndGet(); }

    public void recordRejected() { rejected.incrementAndGet(); }

    /** Lag = time from submit to completion: queue wait plus run time. */
    public void recordCompleted(long lagMs) {
        completed.incrementAndGet();
        lastLagMs = lagMs;
        synchronized (this) {
            if (lagMs > maxLagMs) maxLagMs = lagMs;
        }
    }

    public long accepted() { return accepted.get(); }
    public long rejected() { return rejected.get(); }
    public long completed() { return completed.get(); }
    public long lastLagMs() { return lastLagMs; }
    public long maxLagMs() { return maxLagMs; }
}
