#!/bin/bash
set -e

cd "$(dirname "$0")"

echo "Starting PetClinic Microservices (3 Services + Gateway + Web UI)..."
docker compose up --build -d

echo ""
echo "Waiting for API Gateway to become healthy..."
until curl -sf http://localhost:8080/actuator/health >/dev/null 2>&1; do
  printf "."
  sleep 2
done
echo " Ready!"

cat <<'EOF'

============================================================
  PetClinic Microservices — All Services Running
============================================================
  ★ Web Dashboard : http://localhost:8080
    Frontend Port : http://localhost:3000
------------------------------------------------------------
  REST API Endpoints (for Postman / curl):
    Owners & Pets : http://localhost:8080/owners
    Veterinarians : http://localhost:8080/vets
    Visits        : http://localhost:8080/visits
    Circuit Test  : http://localhost:8080/visits/pet/1/info
    Breaker State : http://localhost:8083/actuator/health
------------------------------------------------------------
  Circuit Breaker Demo (in Dashboard → Circuit Breaker tab):
    1. Click "Test Visits -> Owners Call" (healthy pet info)
    2. Stop owners  : docker compose stop owners-service
    3. Click again  : Owners turns RED, fallback JSON appears!
    4. Start owners : docker compose start owners-service

  Stop Everything   : docker compose down
============================================================

EOF
