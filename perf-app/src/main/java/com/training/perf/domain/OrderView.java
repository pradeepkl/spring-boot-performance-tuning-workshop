package com.training.perf.domain;

import java.math.BigDecimal;
import java.time.Instant;

/** Response body for order lookups. Kept separate from the entity so JPA objects never leak to the web layer. */
public record OrderView(Long id, String customerName, BigDecimal total, String status, Instant createdAt, String note) {

    public static OrderView from(Order o) {
        return new OrderView(o.getId(), o.getCustomerName(), o.getTotal(), o.getStatus(), o.getCreatedAt(), o.getNote());
    }
}
