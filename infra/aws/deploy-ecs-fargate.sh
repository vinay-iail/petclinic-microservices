#!/bin/bash
set -euo pipefail

# ==============================================================================
# Spring PetClinic — Full AWS Production Deployment Script
# Provisions & wires:
#   - IAM Task Execution Role + Task Role (ECR, CloudWatch Logs, AWS X-Ray)
#   - CloudWatch Log Groups (/ecs/petclinic/*)
#   - Security Groups (ALB, ECS Tasks, + RDS port 5432 ingress)
#   - Application Load Balancer (petclinic-alb) + Target Group + HTTP Listener
#   - Amazon ECS Cluster (petclinic-cluster) with ECS Service Connect (petclinic)
#   - 5 AWS Fargate Services (with X-Ray daemon sidecars + RDS PostgreSQL 3 DBs)
#   - Per-Service Target-Tracking Auto-Scaling (CPU 70%, min 1 / max 3)
# ==============================================================================

ACCOUNT_ID="661676947848"
REGION="us-east-1"
ECR_URI="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
CLUSTER_NAME="petclinic-cluster"
NAMESPACE="petclinic"
RDS_ID="petclinic-rds"
RDS_HOST="petclinic-rds.cw3y06euixm2.us-east-1.rds.amazonaws.com"

echo "============================================================"
echo " Deploying Spring PetClinic to AWS ECS Fargate + ALB + X-Ray"
echo " Account: ${ACCOUNT_ID} | Region: ${REGION}"
echo "============================================================"

# 1. Ensure AWS service-linked roles exist (safe on first-time accounts)
echo "[1/8] Ensuring AWS service-linked roles..."
aws iam create-service-linked-role --aws-service-name ecs.amazonaws.com >/dev/null 2>&1 || true
aws iam create-service-linked-role --aws-service-name elasticloadbalancing.amazonaws.com >/dev/null 2>&1 || true
aws iam create-service-linked-role --aws-service-name ecs.application-autoscaling.amazonaws.com >/dev/null 2>&1 || true

# 2. Create ECS Task Execution Role (ECR pull + CloudWatch Logs) & Task Role (X-Ray)
echo "[2/8] Setting up IAM roles for ECS Fargate..."
TRUST_POLICY='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ecs-tasks.amazonaws.com"},"Action":"sts:AssumeRole"}]}'

EXEC_ROLE_NAME="petclinicEcsTaskExecutionRole"
if ! aws iam get-role --role-name "$EXEC_ROLE_NAME" >/dev/null 2>&1; then
  aws iam create-role --role-name "$EXEC_ROLE_NAME" --assume-role-policy-document "$TRUST_POLICY" >/dev/null
fi
aws iam attach-role-policy --role-name "$EXEC_ROLE_NAME" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy
EXEC_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${EXEC_ROLE_NAME}"

TASK_ROLE_NAME="petclinicEcsTaskRole"
if ! aws iam get-role --role-name "$TASK_ROLE_NAME" >/dev/null 2>&1; then
  aws iam create-role --role-name "$TASK_ROLE_NAME" --assume-role-policy-document "$TRUST_POLICY" >/dev/null
fi
aws iam attach-role-policy --role-name "$TASK_ROLE_NAME" \
  --policy-arn arn:aws:iam::aws:policy/AWSXRayDaemonWriteAccess
TASK_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${TASK_ROLE_NAME}"

sleep 8  # let IAM role propagation settle

# 3. Discover Default VPC & Public Subnets
echo "[3/8] Discovering VPC and Subnets..."
VPC_ID=$(aws ec2 describe-vpcs --region "$REGION" --filters "Name=isDefault,Values=true" \
  --query "Vpcs[0].VpcId" --output text)
SUBNET_IDS=$(aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=${VPC_ID}" \
  --query "Subnets[0:2].SubnetId" --output text)
SUBNET_1=$(echo "$SUBNET_IDS" | awk '{print $1}')
SUBNET_2=$(echo "$SUBNET_IDS" | awk '{print $2}')
echo "  VPC: ${VPC_ID} | Subnets: ${SUBNET_1}, ${SUBNET_2}"

# 4. Create Security Groups (ALB + ECS Tasks) & allow ECS -> RDS (5432)
echo "[4/8] Configuring Security Groups (ALB, ECS, and RDS 5432 ingress)..."
ALB_SG=$(aws ec2 describe-security-groups --region "$REGION" \
  --filters "Name=group-name,Values=petclinic-alb-sg" "Name=vpc-id,Values=${VPC_ID}" \
  --query "SecurityGroups[0].GroupId" --output text 2>/dev/null || echo "None")
if [ "$ALB_SG" = "None" ] || [ -z "$ALB_SG" ]; then
  ALB_SG=$(aws ec2 create-security-group --region "$REGION" \
    --group-name petclinic-alb-sg --description "PetClinic Public ALB SG" \
    --vpc-id "$VPC_ID" --query "GroupId" --output text)
fi
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$ALB_SG" \
  --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null 2>&1 || true

ECS_SG=$(aws ec2 describe-security-groups --region "$REGION" \
  --filters "Name=group-name,Values=petclinic-ecs-sg" "Name=vpc-id,Values=${VPC_ID}" \
  --query "SecurityGroups[0].GroupId" --output text 2>/dev/null || echo "None")
if [ "$ECS_SG" = "None" ] || [ -z "$ECS_SG" ]; then
  ECS_SG=$(aws ec2 create-security-group --region "$REGION" \
    --group-name petclinic-ecs-sg --description "PetClinic ECS Fargate Tasks SG" \
    --vpc-id "$VPC_ID" --query "GroupId" --output text)
fi
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$ECS_SG" \
  --protocol tcp --port 8080 --source-group "$ALB_SG" >/dev/null 2>&1 || true
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$ECS_SG" \
  --protocol -1 --source-group "$ECS_SG" >/dev/null 2>&1 || true

# Allow ECS tasks to connect to Amazon RDS PostgreSQL (port 5432)
RDS_SG=$(aws rds describe-db-instances --region "$REGION" --db-instance-identifier "$RDS_ID" \
  --query "DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId" --output text)
aws ec2 authorize-security-group-ingress --region "$REGION" --group-id "$RDS_SG" \
  --protocol tcp --port 5432 --source-group "$ECS_SG" >/dev/null 2>&1 || true
echo "  ALB SG: ${ALB_SG} | ECS SG: ${ECS_SG} | RDS SG: ${RDS_SG}"

# 5. Create Application Load Balancer (ALB) + Target Group + Listener
echo "[5/8] Creating Application Load Balancer (petclinic-alb)..."
ALB_ARN=$(aws elbv2 describe-load-balancers --region "$REGION" --names petclinic-alb \
  --query "LoadBalancers[0].LoadBalancerArn" --output text 2>/dev/null || echo "None")
if [ "$ALB_ARN" = "None" ] || [ -z "$ALB_ARN" ]; then
  ALB_ARN=$(aws elbv2 create-load-balancer --region "$REGION" \
    --name petclinic-alb --subnets "$SUBNET_1" "$SUBNET_2" \
    --security-groups "$ALB_SG" --scheme internet-facing --type application \
    --query "LoadBalancers[0].LoadBalancerArn" --output text)
fi
ALB_DNS=$(aws elbv2 describe-load-balancers --region "$REGION" --load-balancer-arns "$ALB_ARN" \
  --query "LoadBalancers[0].DNSName" --output text)

TG_ARN=$(aws elbv2 describe-target-groups --region "$REGION" --names petclinic-gateway-tg \
  --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null || echo "None")
if [ "$TG_ARN" = "None" ] || [ -z "$TG_ARN" ]; then
  TG_ARN=$(aws elbv2 create-target-group --region "$REGION" \
    --name petclinic-gateway-tg --protocol HTTP --port 8080 --vpc-id "$VPC_ID" \
    --target-type ip --health-check-path /actuator/health \
    --health-check-interval-seconds 30 --healthy-threshold-count 2 \
    --query "TargetGroups[0].TargetGroupArn" --output text)
fi

EXISTING_LISTENER=$(aws elbv2 describe-listeners --region "$REGION" --load-balancer-arn "$ALB_ARN" \
  --query "Listeners[0].ListenerArn" --output text 2>/dev/null || echo "None")
if [ "$EXISTING_LISTENER" = "None" ] || [ -z "$EXISTING_LISTENER" ]; then
  aws elbv2 create-listener --region "$REGION" --load-balancer-arn "$ALB_ARN" \
    --protocol HTTP --port 80 \
    --default-actions Type=forward,TargetGroupArn="$TG_ARN" >/dev/null
fi
echo "  ALB Public URL: http://${ALB_DNS}"

# 6. Create CloudWatch Log Groups + ECS Cluster with Service Connect
echo "[6/8] Creating CloudWatch Log Groups & ECS Cluster (${CLUSTER_NAME})..."
for SVC in owners-service vets-service visits-service api-gateway frontend-service; do
  aws logs create-log-group --region "$REGION" --log-group-name "/ecs/petclinic/${SVC}" 2>/dev/null || true
done

CLUSTER_STATUS=$(aws ecs describe-clusters --region "$REGION" --clusters "$CLUSTER_NAME" \
  --query "clusters[0].status" --output text 2>/dev/null || echo "MISSING")
if [ "$CLUSTER_STATUS" != "ACTIVE" ]; then
  aws ecs create-cluster --region "$REGION" --cluster-name "$CLUSTER_NAME" \
    --service-connect-defaults namespace="$NAMESPACE" >/dev/null
  sleep 10
fi

# 7. Register 5 ECS Fargate Task Definitions (with CloudWatch Logs + X-Ray sidecars + RDS)
echo "[7/8] Registering 5 Fargate Task Definitions & launching ECS Services..."

register_java_task() {
  local SVC=$1
  local PORT=$2
  local PORT_NAME=$3
  local EXTRA_ENV=$4

  cat <<EOF > "/tmp/td-${SVC}.json"
{
  "family": "petclinic-${SVC}",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "512",
  "memory": "1024",
  "executionRoleArn": "${EXEC_ROLE_ARN}",
  "taskRoleArn": "${TASK_ROLE_ARN}",
  "containerDefinitions": [
    {
      "name": "${SVC}",
      "image": "${ECR_URI}/petclinic/${SVC}:latest",
      "essential": true,
      "portMappings": [
        {
          "name": "${PORT_NAME}",
          "containerPort": ${PORT},
          "protocol": "tcp",
          "appProtocol": "http"
        }
      ],
      "environment": [
        {"name": "AWS_XRAY_ENABLED", "value": "true"},
        {"name": "AWS_XRAY_DAEMON_ADDRESS", "value": "127.0.0.1:2000"},
        {"name": "JAVA_TOOL_OPTIONS", "value": "-Xms128m -Xmx512m"}${EXTRA_ENV}
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/petclinic/${SVC}",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }
    },
    {
      "name": "xray-daemon",
      "image": "public.ecr.aws/xray/aws-xray-daemon:latest",
      "essential": true,
      "command": ["-o", "-n", "${REGION}"],
      "portMappings": [
        {"containerPort": 2000, "protocol": "udp"}
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/petclinic/${SVC}",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "xray"
        }
      }
    }
  ]
}
EOF
  aws ecs register-task-definition --region "$REGION" --cli-input-json "file:///tmp/td-${SVC}.json" >/dev/null
}

register_java_task "owners-service" 8081 "owners-port" \
  ",{\"name\":\"SPRING_PROFILES_ACTIVE\",\"value\":\"postgres\"},{\"name\":\"DB_URL\",\"value\":\"jdbc:postgresql://${RDS_HOST}:5432/ownersdb?sslmode=require\"},{\"name\":\"DB_USERNAME\",\"value\":\"owners_user\"},{\"name\":\"DB_PASSWORD\",\"value\":\"owners_pass\"}"

register_java_task "vets-service" 8082 "vets-port" \
  ",{\"name\":\"SPRING_PROFILES_ACTIVE\",\"value\":\"postgres\"},{\"name\":\"DB_URL\",\"value\":\"jdbc:postgresql://${RDS_HOST}:5432/vetsdb?sslmode=require\"},{\"name\":\"DB_USERNAME\",\"value\":\"vets_user\"},{\"name\":\"DB_PASSWORD\",\"value\":\"vets_pass\"}"

register_java_task "visits-service" 8083 "visits-port" \
  ",{\"name\":\"SPRING_PROFILES_ACTIVE\",\"value\":\"postgres\"},{\"name\":\"DB_URL\",\"value\":\"jdbc:postgresql://${RDS_HOST}:5432/visitsdb?sslmode=require\"},{\"name\":\"DB_USERNAME\",\"value\":\"visits_user\"},{\"name\":\"DB_PASSWORD\",\"value\":\"visits_pass\"},{\"name\":\"SERVICES_OWNERS_URL\",\"value\":\"http://owners-service:8081\"}"

register_java_task "api-gateway" 8080 "gateway-port" ""

# Frontend lightweight Fargate task (0.25 vCPU / 0.5 GB)
cat <<EOF > /tmp/td-frontend-service.json
{
  "family": "petclinic-frontend-service",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "256",
  "memory": "512",
  "executionRoleArn": "${EXEC_ROLE_ARN}",
  "containerDefinitions": [
    {
      "name": "frontend-service",
      "image": "${ECR_URI}/petclinic/frontend-service:latest",
      "essential": true,
      "portMappings": [
        {
          "name": "frontend-port",
          "containerPort": 80,
          "protocol": "tcp",
          "appProtocol": "http"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/petclinic/frontend-service",
          "awslogs-region": "${REGION}",
          "awslogs-stream-prefix": "ecs"
        }
      }
    }
  ]
}
EOF
aws ecs register-task-definition --region "$REGION" --cli-input-json file:///tmp/td-frontend-service.json >/dev/null

NET_CFG="awsvpcConfiguration={subnets=[${SUBNET_1},${SUBNET_2}],securityGroups=[${ECS_SG}],assignPublicIp=ENABLED}"

create_or_update_sc_service() {
  local SVC=$1
  local PORT=$2
  local PORT_NAME=$3

  local EXISTS
  EXISTS=$(aws ecs describe-services --region "$REGION" --cluster "$CLUSTER_NAME" --services "$SVC" \
    --query "services[0].status" --output text 2>/dev/null || echo "MISSING")
  if [ "$EXISTS" = "ACTIVE" ]; then
    aws ecs update-service --region "$REGION" --cluster "$CLUSTER_NAME" --service "$SVC" \
      --task-definition "petclinic-${SVC}" --desired-count 1 --force-new-deployment >/dev/null
  else
    aws ecs create-service --region "$REGION" --cluster "$CLUSTER_NAME" --service-name "$SVC" \
      --task-definition "petclinic-${SVC}" --desired-count 1 --launch-type FARGATE \
      --network-configuration "$NET_CFG" \
      --service-connect-configuration "{\"enabled\":true,\"namespace\":\"${NAMESPACE}\",\"services\":[{\"portName\":\"${PORT_NAME}\",\"discoveryName\":\"${SVC}\",\"clientAliases\":[{\"port\":${PORT},\"dnsName\":\"${SVC}\"}]}]}" >/dev/null
  fi
  echo "  -> ECS Fargate Service ready: ${SVC}"
}

create_or_update_sc_service "owners-service" 8081 "owners-port"
create_or_update_sc_service "vets-service" 8082 "vets-port"
create_or_update_sc_service "visits-service" 8083 "visits-port"
create_or_update_sc_service "frontend-service" 80 "frontend-port"

# API Gateway (Service Connect client + attached to public ALB Target Group)
GW_EXISTS=$(aws ecs describe-services --region "$REGION" --cluster "$CLUSTER_NAME" --services api-gateway \
  --query "services[0].status" --output text 2>/dev/null || echo "MISSING")
if [ "$GW_EXISTS" = "ACTIVE" ]; then
  aws ecs update-service --region "$REGION" --cluster "$CLUSTER_NAME" --service api-gateway \
    --task-definition "petclinic-api-gateway" --desired-count 1 --force-new-deployment >/dev/null
else
  aws ecs create-service --region "$REGION" --cluster "$CLUSTER_NAME" --service-name api-gateway \
    --task-definition "petclinic-api-gateway" --desired-count 1 --launch-type FARGATE \
    --network-configuration "$NET_CFG" \
    --load-balancers "targetGroupArn=${TG_ARN},containerName=api-gateway,containerPort=8080" \
    --health-check-grace-period-seconds 60 \
    --service-connect-configuration "{\"enabled\":true,\"namespace\":\"${NAMESPACE}\"}" >/dev/null
fi
echo "  -> ECS Fargate Service ready: api-gateway (attached to ALB)"

# 8. Configure Independent Per-Service Auto-Scaling (CPU 70%, Min 1 / Max 3)
echo "[8/8] Configuring per-service ECS Auto-Scaling (CPU 70%, min=1, max=3)..."
for SVC in owners-service vets-service visits-service api-gateway frontend-service; do
  RES_ID="service/${CLUSTER_NAME}/${SVC}"
  aws application-autoscaling register-scalable-target --region "$REGION" \
    --service-namespace ecs --resource-id "$RES_ID" \
    --scalable-dimension ecs:service:DesiredCount \
    --min-capacity 1 --max-capacity 3 >/dev/null

  aws application-autoscaling put-scaling-policy --region "$REGION" \
    --service-namespace ecs --resource-id "$RES_ID" \
    --scalable-dimension ecs:service:DesiredCount \
    --policy-name "${SVC}-cpu-scaling" --policy-type TargetTrackingScaling \
    --target-tracking-scaling-policy-configuration \
    '{"TargetValue":70.0,"PredefinedMetricSpecification":{"PredefinedMetricType":"ECSServiceAverageCPUUtilization"},"ScaleOutCooldown":60,"ScaleInCooldown":120}' >/dev/null
done

echo ""
echo "============================================================"
echo " ALL 5 MICROSERVICES DEPLOYED TO AWS ECS FARGATE + ALB!"
echo "============================================================"
echo " Public ALB URL : http://${ALB_DNS}"
echo " ECS Cluster    : ${CLUSTER_NAME} (${REGION})"
echo " RDS PostgreSQL : ${RDS_HOST} (ownersdb, vetsdb, visitsdb)"
echo " CloudWatch Logs: /ecs/petclinic/<service>"
echo " AWS X-Ray Map  : CloudWatch -> Trace Map (${REGION})"
echo ""
echo " Wait ~2 minutes for Fargate tasks to pass ALB health checks,"
echo " then open http://${ALB_DNS} in your browser!"
echo "============================================================"
