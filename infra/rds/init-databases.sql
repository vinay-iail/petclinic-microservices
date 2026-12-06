-- ============================================================================
-- Spring PetClinic Microservices — Database-per-Service PostgreSQL Init Script
-- Run once against a single Amazon RDS PostgreSQL instance (or local Postgres)
-- Creates 3 isolated databases + 3 least-privilege users (one per microservice)
-- ============================================================================

-- 1. Create isolated service users (replace passwords before production RDS!)
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'owners_user') THEN
        CREATE ROLE owners_user LOGIN PASSWORD 'owners_pass';
    END IF;
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'vets_user') THEN
        CREATE ROLE vets_user LOGIN PASSWORD 'vets_pass';
    END IF;
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'visits_user') THEN
        CREATE ROLE visits_user LOGIN PASSWORD 'visits_pass';
    END IF;
END
$$;

-- Required on Amazon RDS PostgreSQL 16 so master user 'postgres' can assign database ownership
GRANT owners_user TO postgres;
GRANT vets_user   TO postgres;
GRANT visits_user TO postgres;

-- 2. Create 3 separate databases, each owned exclusively by its microservice user
CREATE DATABASE ownersdb OWNER owners_user;
CREATE DATABASE vetsdb   OWNER vets_user;
CREATE DATABASE visitsdb OWNER visits_user;

-- 3. Enforce strict database-per-service isolation (revoke PUBLIC connect)
REVOKE ALL ON DATABASE ownersdb FROM PUBLIC;
REVOKE ALL ON DATABASE vetsdb   FROM PUBLIC;
REVOKE ALL ON DATABASE visitsdb FROM PUBLIC;

GRANT ALL PRIVILEGES ON DATABASE ownersdb TO owners_user;
GRANT ALL PRIVILEGES ON DATABASE vetsdb   TO vets_user;
GRANT ALL PRIVILEGES ON DATABASE visitsdb TO visits_user;
