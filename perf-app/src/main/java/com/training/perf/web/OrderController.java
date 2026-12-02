package com.training.perf.web;

import com.training.perf.domain.OrderService;
import com.training.perf.domain.OrderView;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/**
 * Request path: Tomcat -> DispatcherServlet -> OrderController -> OrderService -> JPA -> JDBC (HikariCP) -> database.
 * Used for baseline measurements (Lab 1) and for the request-path tracing lab (Lab 2).
 */
@RestController
public class OrderController {

    private final OrderService orderService;

    public OrderController(OrderService orderService) {
        this.orderService = orderService;
    }

    @GetMapping("/api/orders/{id}")
    public OrderView getOrder(@PathVariable long id) {
        return orderService.findOrder(id);
    }
}
