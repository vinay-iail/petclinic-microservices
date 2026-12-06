package com.petclinic.owners.config;

import com.amazonaws.xray.AWSXRay;
import com.amazonaws.xray.AWSXRayRecorderBuilder;
import com.amazonaws.xray.jakarta.servlet.AWSXRayServletFilter;
import com.amazonaws.xray.strategy.jakarta.FixedSegmentNamingStrategy;
import com.amazonaws.xray.strategy.LogErrorContextMissingStrategy;
import jakarta.servlet.Filter;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.MDC;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.UUID;

@Configuration
public class ObservabilityConfig {

    public static final String CORRELATION_ID_HEADER = "X-Correlation-Id";

    @Bean
    @ConditionalOnProperty(name = "aws.xray.enabled", havingValue = "true")
    public Filter xrayServletFilter() {
        AWSXRay.setGlobalRecorder(
                AWSXRayRecorderBuilder.standard()
                        .withContextMissingStrategy(new LogErrorContextMissingStrategy())
                        .build()
        );
        return new AWSXRayServletFilter(new FixedSegmentNamingStrategy("owners-service"));
    }

    @Bean
    @Order(Ordered.HIGHEST_PRECEDENCE)
    public OncePerRequestFilter correlationIdFilter() {
        return new OncePerRequestFilter() {
            @Override
            protected void doFilterInternal(HttpServletRequest request,
                                            HttpServletResponse response,
                                            FilterChain filterChain) throws ServletException, IOException {
                String corrId = request.getHeader(CORRELATION_ID_HEADER);
                if (corrId == null || corrId.isBlank()) {
                    corrId = UUID.randomUUID().toString();
                }
                MDC.put("corrId", corrId);
                response.setHeader(CORRELATION_ID_HEADER, corrId);
                try {
                    filterChain.doFilter(request, response);
                } finally {
                    MDC.remove("corrId");
                }
            }
        };
    }
}
