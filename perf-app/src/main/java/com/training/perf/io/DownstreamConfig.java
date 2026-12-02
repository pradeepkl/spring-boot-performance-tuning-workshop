package com.training.perf.io;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

import java.net.http.HttpClient;
import java.time.Duration;

/**
 * HTTP client for the simulated downstream service.
 * Connect and read timeouts are explicit so that slow downstream calls show up as
 * measurable waits instead of hanging forever.
 */
@Configuration
public class DownstreamConfig {

    @Bean
    RestClient downstreamRestClient(
            @Value("${app.downstream.url:http://localhost:8081}") String baseUrl,
            @Value("${app.downstream.connect-timeout:2s}") Duration connectTimeout,
            @Value("${app.downstream.read-timeout:5s}") Duration readTimeout) {

        HttpClient httpClient = HttpClient.newBuilder()
                .connectTimeout(connectTimeout)
                .build();
        JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(httpClient);
        factory.setReadTimeout(readTimeout);

        return RestClient.builder()
                .baseUrl(baseUrl)
                .requestFactory(factory)
                .build();
    }
}
