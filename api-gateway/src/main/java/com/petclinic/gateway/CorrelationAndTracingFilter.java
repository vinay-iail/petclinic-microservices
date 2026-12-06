package com.petclinic.gateway;

import com.amazonaws.xray.AWSXRay;
import com.amazonaws.xray.AWSXRayRecorderBuilder;
import com.amazonaws.xray.entities.Segment;
import com.amazonaws.xray.entities.TraceHeader;
import com.amazonaws.xray.strategy.LogErrorContextMissingStrategy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.cloud.gateway.filter.GatewayFilterChain;
import org.springframework.cloud.gateway.filter.GlobalFilter;
import org.springframework.core.Ordered;
import org.springframework.http.server.reactive.ServerHttpRequest;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ServerWebExchange;
import reactor.core.publisher.Mono;

import java.util.UUID;

@Component
public class CorrelationAndTracingFilter implements GlobalFilter, Ordered {

    private static final Logger log = LoggerFactory.getLogger(CorrelationAndTracingFilter.class);
    public static final String CORRELATION_ID_HEADER = "X-Correlation-Id";

    private final boolean xrayEnabled;

    public CorrelationAndTracingFilter(@Value("${aws.xray.enabled:false}") boolean xrayEnabled) {
        this.xrayEnabled = xrayEnabled;
        if (xrayEnabled) {
            AWSXRay.setGlobalRecorder(
                    AWSXRayRecorderBuilder.standard()
                            .withContextMissingStrategy(new LogErrorContextMissingStrategy())
                            .build()
            );
        }
    }

    @Override
    public Mono<Void> filter(ServerWebExchange exchange, GatewayFilterChain chain) {
        String existingCorrId = exchange.getRequest().getHeaders().getFirst(CORRELATION_ID_HEADER);
        String corrId = (existingCorrId != null && !existingCorrId.isBlank())
                ? existingCorrId
                : UUID.randomUUID().toString();

        ServerHttpRequest.Builder reqBuilder = exchange.getRequest().mutate()
                .header(CORRELATION_ID_HEADER, corrId);

        Segment segment = null;
        if (xrayEnabled) {
            segment = AWSXRay.beginSegment("api-gateway");
            segment.putAnnotation("correlationId", corrId);
            segment.putAnnotation("path", exchange.getRequest().getURI().getPath());
            TraceHeader traceHeader = new TraceHeader(
                    segment.getTraceId(),
                    segment.getId(),
                    segment.isSampled() ? TraceHeader.SampleDecision.SAMPLED : TraceHeader.SampleDecision.NOT_SAMPLED
            );
            reqBuilder.header(TraceHeader.HEADER_KEY, traceHeader.toString());
            // Detach from Netty ThreadLocal until response completes
            AWSXRay.clearTraceEntity();
        }

        exchange.getResponse().getHeaders().set(CORRELATION_ID_HEADER, corrId);
        log.info("[corrId={}] Routing {} {}", corrId,
                exchange.getRequest().getMethod(), exchange.getRequest().getURI().getPath());

        final Segment finalSegment = segment;
        ServerWebExchange mutated = exchange.mutate().request(reqBuilder.build()).build();

        return chain.filter(mutated).doFinally(signalType -> {
            if (finalSegment != null) {
                try {
                    AWSXRay.setTraceEntity(finalSegment);
                    if (mutated.getResponse().getStatusCode() != null) {
                        int code = mutated.getResponse().getStatusCode().value();
                        finalSegment.putAnnotation("httpStatus", code);
                        if (code >= 500) {
                            finalSegment.setFault(true);
                        } else if (code >= 400) {
                            finalSegment.setError(true);
                        }
                    }
                } finally {
                    AWSXRay.endSegment();
                }
            }
        });
    }

    @Override
    public int getOrder() {
        return Ordered.HIGHEST_PRECEDENCE;
    }
}
