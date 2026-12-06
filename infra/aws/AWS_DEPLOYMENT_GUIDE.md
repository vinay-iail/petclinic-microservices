# AWS Production Deployment Guide (Free Tier: EC2 + RDS PostgreSQL + X-Ray + CloudWatch + GitHub Actions)

Follow these 4 steps to connect your live EC2 microservices to **Amazon RDS PostgreSQL (3 isolated databases)**, **AWS X-Ray distributed tracing**, **Amazon CloudWatch**, and **selective GitHub Actions CI/CD**.

---

## Step 1: Create a Free Tier Amazon RDS PostgreSQL Instance

1. Open **AWS Console → RDS → Create database**.
2. Choose:
   - **Creation method:** Standard create
   - **Engine:** PostgreSQL (latest 16.x)
   - **Templates:** **Free tier** (`db.t4g.micro` or `db.t3.micro`, 20 GiB gp2/gp3 — 750 hrs/mo free!)
   - **DB instance identifier:** `petclinic-rds`
   - **Master username:** `postgres` | **Master password:** *(choose a strong password and save it)*
   - **Connectivity:** Put it in the **same VPC** as your EC2 instance. Set **Public access:** `No` (private inside VPC).
   - **VPC security group:** Choose/create a security group (e.g., `petclinic-rds-sg`) and add an Inbound Rule allowing **PostgreSQL (TCP 5432)** from your **EC2 instance's security group**.
3. Click **Create database** (~5 minutes), then copy the **Endpoint** (e.g., `petclinic-rds.xxxx.us-east-2.rds.amazonaws.com`).

### Initialize the 3 Isolated Databases (One-Time Setup)
SSH into your EC2 server and run `infra/rds/init-databases.sql` against your RDS endpoint:
```bash
sudo apt-get install -y postgresql-client
psql "host=<YOUR-RDS-ENDPOINT> port=5432 dbname=postgres user=postgres sslmode=require" \
  -f ~/petclinic-microservices/infra/rds/init-databases.sql
```
*(Optional verification — prove database-per-service isolation by showing `owners_user` is DENIED access to `visitsdb`:)*
```bash
psql "host=<YOUR-RDS-ENDPOINT> port=5432 dbname=visitsdb user=owners_user sslmode=require"
# Expected: FATAL: permission denied for database "visitsdb"
```

---

## Step 2: Attach an IAM Role to EC2 (for AWS X-Ray & CloudWatch)

No hardcoded AWS access keys needed:
1. Open **AWS Console → IAM → Roles → Create role**.
2. Trusted entity: **AWS service → EC2**.
3. Attach these two AWS-managed policies:
   - **`AWSXRayDaemonWriteAccess`** (lets `xray-daemon` upload traces & service map)
   - **`CloudWatchAgentServerPolicy`** (lets EC2 send CPU/memory/log metrics to CloudWatch)
4. Name the role `petclinic-ec2-observability-role` → **Create role**.
5. Go to **EC2 → Instances → select your instance → Actions → Security → Modify IAM role** → attach `petclinic-ec2-observability-role`.

---

## Step 3: Launch with RDS PostgreSQL + AWS X-Ray on EC2

On your EC2 server:
```bash
cd ~/petclinic-microservices
cp .env.aws.example .env.aws
nano .env.aws   # paste your RDS_HOST, AWS_REGION, and DB passwords
```

Build sequentially (keeps `t3.micro` memory safe) and start with the AWS override:
```bash
sudo docker compose --env-file .env.aws -f docker-compose.yml -f docker-compose.aws.yml build owners-service
sudo docker compose --env-file .env.aws -f docker-compose.yml -f docker-compose.aws.yml build vets-service
sudo docker compose --env-file .env.aws -f docker-compose.yml -f docker-compose.aws.yml build visits-service
sudo docker compose --env-file .env.aws -f docker-compose.yml -f docker-compose.aws.yml build api-gateway
sudo docker compose --env-file .env.aws -f docker-compose.yml -f docker-compose.aws.yml up -d
```

### Verify AWS X-Ray Service Map
1. Hit your live dashboard (`http://<EC2-IP>:8080`) and click **Owners**, **Vets**, **Visits**, and **Test Visits → Owners Call** (both healthy and with `owners-service` stopped).
2. Open **AWS Console → CloudWatch → X-Ray traces → Service map** (same region as your EC2).
3. You will see the live dependency graph:
   `api-gateway → visits-service → owners-service` (plus `vets-service`), along with traces annotated `circuitBreakerFallback = true` whenever Resilience4j trips!

---

## Step 4: Enable Selective GitHub Actions CI/CD

1. Push `~/Desktop/petclinic-microservices` to a GitHub repository (`main` branch).
2. In your GitHub repo, go to **Settings → Secrets and variables → Actions → New repository secret** and add:
   - `EC2_HOST` = your EC2 Public IPv4 address (e.g., `100.58.106.151`)
   - `EC2_SSH_KEY` = full contents of `~/Downloads/petclinic-key.pem`
3. Now, editing any file inside `vets-service/` and pushing to `main` triggers **only** `CI/CD — Veterinarians Service`: runs `mvn test`, validates the Docker image, and redeploys **only** `vets-service` on EC2 without touching the other containers!
