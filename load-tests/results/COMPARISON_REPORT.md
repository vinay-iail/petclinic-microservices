# Monolith vs. Microservices Evaluation Report

Generated: 2026-12-06 05:17:07

| Metric | Spring PetClinic Monolith | Microservices Architecture |
|---|---|---|
| **Average Response Time** | 31.35 ms | 56.95 ms |
| **P95 Response Time** | 72.05 ms | 103.17 ms |
| **Throughput** | 613.13 req/s | 343.23 req/s |
| **Recovery Time (Single Failure)** | 3.5 s | 3.36 s |
| **Other Domains Available During Outage** | False | True |
| **Average CPU Utilization** | 236.36% | 91.94% |
| **Peak CPU Utilization** | 236.36% | 91.94% |
| **Error Rate** | 0.0% | 0.0% |

## Key Architectural Tradeoffs Observed
- **Latency vs. Modularity:** Microservices add a slight API Gateway + network hop overhead compared to in-process monolithic calls.
- **Fault Isolation & Recovery:** When one microservice (`owners-service`) fails, `vets-service` and `visits-service` (protected by Resilience4j fallback) remain operational and only the failed service restarts—whereas a monolithic crash takes down the entire application.
