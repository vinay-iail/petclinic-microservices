# Monolith vs. Microservices Load Testing & Evaluation Suite

This suite measures the exact 5 evaluation metrics requested in your professor's feedback:
**Response Time**, **Throughput**, **Recovery Time**, **CPU Utilization**, and **Error Rate**.

## 1. Benchmark Your Microservices (Local or AWS EC2)
Make sure your microservices are running (`./start.sh` locally on `:8080`, or on AWS EC2):

```bash
python3 load-tests/benchmark.py \
  --target microservices \
  --base-url http://localhost:8080 \
  --requests 300 \
  --concurrency 20 \
  --recovery-container petclinic-owners \
  --recovery-health-url http://localhost:8080/owners \
  --unaffected-url http://localhost:8080/visits/pet/1/info
```
*(Notice `--unaffected-url http://localhost:8080/visits/pet/1/info` verifies that Visits stays 100% online via Resilience4j fallback while `petclinic-owners` is stopped!)*

## 2. Benchmark the Original Spring PetClinic Monolith
Start the official Spring PetClinic monolith container on port `8090`:
```bash
docker compose -f load-tests/docker-compose.monolith.yml up --build -d
```
Wait ~30 seconds until healthy, then run the exact same load + recovery test:
```bash
python3 load-tests/benchmark.py \
  --target monolith \
  --base-url http://localhost:8090 \
  --requests 300 \
  --concurrency 20 \
  --recovery-container petclinic-monolith \
  --recovery-health-url http://localhost:8090/owners?lastName= \
  --unaffected-url http://localhost:8090/vets.html
```
Stop the monolith afterward:
```bash
docker compose -f load-tests/docker-compose.monolith.yml down
```

## 3. Generate the Professor Comparison Table
```bash
python3 load-tests/benchmark.py --compare
```
This outputs a ready-to-paste Markdown report at `load-tests/results/COMPARISON_REPORT.md`!
