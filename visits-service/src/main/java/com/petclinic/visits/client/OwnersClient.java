package com.petclinic.visits.client;

import com.amazonaws.xray.AWSXRay;
import com.amazonaws.xray.entities.Namespace;
import com.amazonaws.xray.entities.Segment;
import com.amazonaws.xray.entities.Subsegment;
import com.amazonaws.xray.entities.TraceHeader;
import io.github.resilience4j.circuitbreaker.annotation.CircuitBreaker;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;

import java.util.Map;
import java.util.Optional;

@Component
public class OwnersClient {

    private static final Logger log = LoggerFactory.getLogger(OwnersClient.class);
    private final WebClient webClient;
    private final boolean xrayEnabled;

    public OwnersClient(
            @Value("${services.owners-url}") String ownersUrl,
            @Value("${aws.xray.enabled:false}") boolean xrayEnabled) {
        this.webClient = WebClient.builder()
                .baseUrl(ownersUrl)
                .build();
        this.xrayEnabled = xrayEnabled;
    }

    @SuppressWarnings("unchecked")
    @CircuitBreaker(name = "ownersService", fallbackMethod = "getPetByIdFallback")
    public Map<String, Object> getPetById(Long petId) {
        String corrId = MDC.get("corrId");
        log.info("Calling Owners Service for pet ID: {}", petId);

        Subsegment subsegment = null;
        String xrayTraceHeader = null;
        if (xrayEnabled) {
            Optional<Segment> parentOpt = AWSXRay.getGlobalRecorder().getCurrentSegmentOptional();
            if (parentOpt.isPresent()) {
                Segment parent = parentOpt.get();
                subsegment = AWSXRay.beginSubsegment("owners-service");
                subsegment.setNamespace(Namespace.REMOTE.toString());
                subsegment.putAnnotation("petId", petId);
                TraceHeader header = new TraceHeader(
                        parent.getTraceId(),
                        subsegment.getId(),
                        parent.isSampled() ? TraceHeader.SampleDecision.SAMPLED : TraceHeader.SampleDecision.NOT_SAMPLED
                );
                xrayTraceHeader = header.toString();
            }
        }

        final String finalTraceHeader = xrayTraceHeader;
        try {
            return webClient.get()
                    .uri("/pets/{id}", petId)
                    .headers(h -> {
                        if (corrId != null && !corrId.isBlank()) {
                            h.set("X-Correlation-Id", corrId);
                        }
                        if (finalTraceHeader != null) {
                            h.set(TraceHeader.HEADER_KEY, finalTraceHeader);
                        }
                    })
                    .retrieve()
                    .bodyToMono(Map.class)
                    .block();
        } catch (RuntimeException ex) {
            if (subsegment != null) {
                subsegment.addException(ex);
            }
            throw ex;
        } finally {
            if (subsegment != null) {
                AWSXRay.endSubsegment();
            }
        }
    }

    public Map<String, Object> getPetByIdFallback(Long petId, Throwable throwable) {
        log.warn("Circuit Breaker fallback triggered — Owners Service unavailable for pet ID: {}. Reason: {}",
                petId, throwable.getMessage());

        if (xrayEnabled) {
            AWSXRay.getGlobalRecorder().getCurrentSegmentOptional().ifPresent(seg -> {
                seg.putAnnotation("circuitBreakerFallback", true);
                seg.putAnnotation("fallbackTarget", "owners-service");
            });
        }

        return Map.of(
                "id", petId,
                "name", "Unknown Pet",
                "type", "unknown",
                "_fallback", true,
                "_message", "Owners Service is currently unavailable — using fallback response"
        );
    }
}
