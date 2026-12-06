#!/bin/bash
# Pause or resume all 5 ECS Fargate services to save AWS costs when not demoing
# Usage:
#   ./scale-ecs.sh 0   # Pause all Fargate tasks ($0/hr)
#   ./scale-ecs.sh 1   # Resume all 5 Fargate services (~2 min startup)

COUNT=${1:-1}
REGION="us-east-1"
CLUSTER="petclinic-cluster"

for SVC in owners-service vets-service visits-service api-gateway frontend-service; do
  echo "Setting ${SVC} desired count -> ${COUNT}"
  aws ecs update-service --region "$REGION" --cluster "$CLUSTER" \
    --service "$SVC" --desired-count "$COUNT" >/dev/null
done

echo "Done! All 5 ECS services updated to desired count = ${COUNT}."
