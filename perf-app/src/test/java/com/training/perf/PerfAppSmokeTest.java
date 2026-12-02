package com.training.perf;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class PerfAppSmokeTest {

    @Autowired
    MockMvc mvc;

    @Test
    void orderLookupReturnsSeededRow() throws Exception {
        mvc.perform(get("/api/orders/1"))
           .andExpect(status().isOk())
           .andExpect(jsonPath("$.id").value(1));
    }

    @Test
    void unknownOrderIsNotFound() throws Exception {
        mvc.perform(get("/api/orders/999999999"))
           .andExpect(status().isNotFound());
    }

    @Test
    void cpuSlowAndReportEndpointsRespond() throws Exception {
        mvc.perform(get("/api/cpu").param("iterations", "1000")).andExpect(status().isOk());
        mvc.perform(get("/api/slow").param("delayMs", "1")).andExpect(status().isOk());
        mvc.perform(get("/api/report").param("rows", "10")).andExpect(status().isOk());
        mvc.perform(get("/api/locked").param("holdMs", "1")).andExpect(status().isOk());
    }
}
