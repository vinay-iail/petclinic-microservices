# Spring PetClinic — Cloud-Native Microservices on AWS

Cloud-native microservices migration of [Spring PetClinic](https://github.com/spring-projects/spring-petclinic) with **Database-per-Service (PostgreSQL / Amazon RDS)**, **Resilience4j Circuit Breakers**, **AWS X-Ray Distributed Tracing**, **Selective GitHub Actions CI/CD**, and a **Monolith vs. Microservices Load Testing Suite**.

**Team:** Vinay Kumar Simma · Pradeep Yarlagadda · Praneeth Reddy Ambati

---

## Architecture Overview

| Service | Port | Database | Key Responsibility |
|---|---|---|---|
| **API Gateway** (`api-gateway`) | `8080` | Stateless | Single entry point, routing, CORS deduplication, `X-Correlation-Id` & AWS X-Ray root segments |
| **Frontend Service** (`frontend-service`) | `3000` (routed at `:8080/`) | Stateless | Decoupled Nginx web dashboard with live health badges & Circuit Breaker testing panel |
| **Owners & Pets** (`owners-service`) | `8081` | `ownersdb` | Owners & Pets CRUD REST API, isolated DB, AWS X-Ray tracing |
| **Veterinarians** (`vets-service`) | `8082` | `vetsdb` | Veterinarians & Specialties REST API, isolated DB, AWS X-Ray tracing |
| **Visits** (`visits-service`) | `8083` | `visitsdb` | Visit scheduling, inter-service REST calls protected by **Resilience4j Circuit Breaker** + X-Ray subsegments |

---

## Running Locally

### Mode 1: Quick Local Run (In-Memory H2 Databases)
```bash
./start.sh
# Open http://localhost:8080
```

### Mode 2: Local PostgreSQL (3 Isolated Databases + Least-Privilege Users)
```bash
docker compose -f docker-compose.yml -f docker-compose.postgres.yml up --build
```
Initializes `ownersdb`, `vetsdb`, and `visitsdb` using [infra/rds/init-databases.sql](infra/rds/init-databases.sql).

---

## Production AWS Deployment (RDS PostgreSQL + AWS X-Ray + CloudWatch)
Follow [infra/aws/AWS_DEPLOYMENT_GUIDE.md](infra/aws/AWS_DEPLOYMENT_GUIDE.md) to:
1. Create a Free Tier **Amazon RDS PostgreSQL** instance and provision the 3 isolated databases.
2. Attach an EC2 IAM Role (`AWSXRayDaemonWriteAccess` + `CloudWatchAgentServerPolicy`).
3. Launch with `docker-compose.aws.yml` to stream traces to **AWS X-Ray Service Map**.

---

## Selective Per-Service CI/CD (GitHub Actions)
Under `.github/workflows/`, each service has its own path-filtered pipeline:
- `ci-cd-owners.yml` (`owners-service/**`)
- `ci-cd-vets.yml` (`vets-service/**`)
- `ci-cd-visits.yml` (`visits-service/**`) — includes automated **Resilience4j fallback JUnit tests**
- `ci-cd-gateway.yml` (`api-gateway/**`)
- `ci-cd-frontend.yml` (`frontend-service/**`)

Modifying a single microservice builds, tests, and redeploys **only that service**.

---

## Monolith vs. Microservices Load Testing
See [load-tests/README.md](load-tests/README.md) to benchmark Response Time, Throughput, Recovery Time, CPU Utilization, and Error Rate and generate `load-tests/results/COMPARISON_REPORT.md`.
