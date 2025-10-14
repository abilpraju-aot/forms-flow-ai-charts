# External Database Configuration Guide

This guide explains how to configure forms-flow-ai charts to use external PostgreSQL databases instead of the built-in Patroni HA cluster.

## Overview

The forms-flow-ai-charts support two database deployment modes:

1. **Managed PostgreSQL HA (Patroni)**: Deploy and manage PostgreSQL HA cluster using Patroni (default)
2. **External Database**: Connect to an existing external PostgreSQL database

## Using External Databases

### Option 1: Disable PostgreSQL HA Completely

To use an external database and not deploy the Patroni PostgreSQL HA cluster:

#### For forms-flow-ai

**values.yaml:**
```yaml
postgresql-ha:
  enabled: false  # Disable the Patroni PostgreSQL HA deployment
```

The applications within forms-flow-ai will use the database configuration specified in their respective sections:

```yaml
# forms-flow-api database configuration
database:
  username: "postgres"
  password: "your-password"
  dbName: "forms-flow-api"
  host: "your-external-db-host.example.com"
  port: 5432

# forms-flow-analytics database configuration
database:
  username: "postgres"
  password: "your-password"
  servicename: "your-external-db-host.example.com"
  port: 5432
  dbName: "forms-flow-analytics"

# forms-flow-bpm database configuration
database:
  username: "postgres"
  password: "your-password"
  jdbcUrl: "jdbc:postgresql://your-external-db-host.example.com:5432/forms-flow-bpm"
  databaseName: "forms-flow-bpm"
```

#### For forms-flow-idm

**values.yaml:**
```yaml
postgresql-ha:
  enabled: false  # Disable the Patroni PostgreSQL HA deployment

keycloak:
  postgresql:
    enabled: false  # Disable built-in PostgreSQL
  
  externalDatabase:
    host: "your-external-db-host.example.com"
    port: 5432
    user: postgres
    database: postgres
    password: "your-password"
```

### Option 2: Using Kubernetes Secrets for Database Credentials

For better security, use existing Kubernetes secrets for database credentials:

#### For forms-flow-api

Create a secret:
```bash
kubectl create secret generic forms-flow-api-db-secret \
  --from-literal=FORMSFLOW_API_DB_USER=postgres \
  --from-literal=FORMSFLOW_API_DB_PASSWORD=your-password \
  --from-literal=FORMSFLOW_API_DB_NAME=forms-flow-api \
  --from-literal=FORMSFLOW_API_HOSTNAME=your-external-db-host.example.com \
  --namespace <your-namespace>
```

**values.yaml:**
```yaml
postgresql-ha:
  enabled: false

ExternalDatabase:
  ExistingSecretName: "forms-flow-api-db-secret"
  ExistingDatabaseNameKey: "FORMSFLOW_API_DB_NAME"
  ExistingDatabaseUserNameKey: "FORMSFLOW_API_DB_USER"
  ExistingDatabasePasswordKey: "FORMSFLOW_API_DB_PASSWORD"
  # ... other keys
```

#### For forms-flow-analytics

Create a secret:
```bash
kubectl create secret generic forms-flow-analytics-db-secret \
  --from-literal=DATABASE_USERNAME=postgres \
  --from-literal=DATABASE_PASSWORD=your-password \
  --from-literal=DATABASE_NAME=forms-flow-analytics \
  --from-literal=DATABASE_HOST=your-external-db-host.example.com \
  --namespace <your-namespace>
```

**values.yaml:**
```yaml
postgresql-ha:
  enabled: false

ExternalDatabase:
  ExistingSecretName: "forms-flow-analytics-db-secret"
  ExistingDatabaseNameKey: "DATABASE_NAME"
  ExistingDatabaseUserNameKey: "DATABASE_USERNAME"
  ExistingDatabasePasswordKey: "DATABASE_PASSWORD"
  ExistingDatabaseHostKey: "DATABASE_HOST"
```

### Option 3: Using ConfigMaps for Non-Sensitive Data

For non-sensitive database configuration (like hostnames):

```bash
kubectl create configmap forms-flow-db-config \
  --from-literal=DATABASE_HOST=your-external-db-host.example.com \
  --from-literal=DATABASE_PORT=5432 \
  --namespace <your-namespace>
```

**values.yaml:**
```yaml
postgresql-ha:
  enabled: false

ExternalDatabase:
  ExistingConfigmapName: "forms-flow-db-config"
  # Secrets for sensitive data
  ExistingSecretName: "forms-flow-db-secret"
```

## Complete External Database Example

### Prerequisites

1. External PostgreSQL database (version 12+)
2. Databases created for each component
3. User credentials with appropriate permissions

### Database Setup

On your external PostgreSQL server, create the required databases:

```sql
-- Connect as postgres superuser
CREATE DATABASE "forms-flow-api";
CREATE DATABASE "forms-flow-bpm";
CREATE DATABASE "forms-flow-analytics";
CREATE DATABASE "forms-flow-admin";
CREATE DATABASE "forms-flow-idm";

-- Create user (or use existing)
CREATE USER formsflow WITH PASSWORD 'your-secure-password';

-- Grant permissions
GRANT ALL PRIVILEGES ON DATABASE "forms-flow-api" TO formsflow;
GRANT ALL PRIVILEGES ON DATABASE "forms-flow-bpm" TO formsflow;
GRANT ALL PRIVILEGES ON DATABASE "forms-flow-analytics" TO formsflow;
GRANT ALL PRIVILEGES ON DATABASE "forms-flow-admin" TO formsflow;
GRANT ALL PRIVILEGES ON DATABASE "forms-flow-idm" TO formsflow;

-- Set database properties
ALTER DATABASE "forms-flow-api" SET default_transaction_read_only = off;
ALTER DATABASE "forms-flow-bpm" SET default_transaction_read_only = off;
ALTER DATABASE "forms-flow-analytics" SET default_transaction_read_only = off;
ALTER DATABASE "forms-flow-admin" SET default_transaction_read_only = off;
ALTER DATABASE "forms-flow-idm" SET default_transaction_read_only = off;
```

### Helm Values Configuration

Create a `custom-values.yaml`:

```yaml
# Disable Patroni PostgreSQL HA
postgresql-ha:
  enabled: false

# Configure external database for each service
# These configurations are already in the individual service charts

# forms-flow-api
database:
  username: "formsflow"
  password: "your-secure-password"
  dbName: "forms-flow-api"
  host: "external-postgres.example.com"
  port: 5432

# forms-flow-bpm
forms-flow-bpm:
  database:
    username: "formsflow"
    password: "your-secure-password"
    jdbcUrl: "jdbc:postgresql://external-postgres.example.com:5432/forms-flow-bpm"
    databaseName: "forms-flow-bpm"

# forms-flow-analytics
forms-flow-analytics:
  database:
    username: "formsflow"
    password: "your-secure-password"
    servicename: "external-postgres.example.com"
    port: 5432
    dbName: "forms-flow-analytics"
  
  redash:
    database:
      url: "postgresql://formsflow:your-secure-password@external-postgres.example.com:5432/forms-flow-analytics"

# forms-flow-admin
forms-flow-admin:
  database:
    username: "formsflow"
    password: "your-secure-password"
    dbName: "forms-flow-admin"
    host: "external-postgres.example.com"
    port: 5432
```

For forms-flow-idm, create a separate `idm-values.yaml`:

```yaml
# Disable Patroni PostgreSQL HA
postgresql-ha:
  enabled: false

keycloak:
  postgresql:
    enabled: false
  
  externalDatabase:
    host: "external-postgres.example.com"
    port: 5432
    user: formsflow
    database: "forms-flow-idm"
    password: "your-secure-password"
```

### Deploy with External Database

```bash
# Deploy forms-flow-ai
helm install forms-flow-ai ./charts/forms-flow-ai \
  -f custom-values.yaml \
  --namespace formsflow \
  --create-namespace

# Deploy forms-flow-idm
helm install forms-flow-idm ./charts/forms-flow-idm \
  -f idm-values.yaml \
  --namespace formsflow
```

## Using Managed Cloud Databases

### AWS RDS PostgreSQL

```yaml
postgresql-ha:
  enabled: false

database:
  host: "mydb.123456789012.us-east-1.rds.amazonaws.com"
  port: 5432
  username: "postgres"
  password: "your-password"
  # SSL/TLS connection recommended
  sslMode: "require"
```

### Azure Database for PostgreSQL

```yaml
postgresql-ha:
  enabled: false

database:
  host: "myserver.postgres.database.azure.com"
  port: 5432
  username: "formsflow@myserver"  # Note: Azure format
  password: "your-password"
  sslMode: "require"
```

### Google Cloud SQL

```yaml
postgresql-ha:
  enabled: false

database:
  host: "10.x.x.x"  # Private IP or Cloud SQL Proxy
  port: 5432
  username: "postgres"
  password: "your-password"
```

## Security Best Practices

### 1. Use Secrets Management

Instead of storing passwords in values.yaml, use external secret management:

```bash
# Using Sealed Secrets
kubectl create secret generic db-credentials \
  --from-literal=password=your-password \
  --dry-run=client -o yaml | \
  kubeseal -o yaml > sealed-secret.yaml

kubectl apply -f sealed-secret.yaml
```

### 2. Enable SSL/TLS

Ensure your PostgreSQL connections use SSL:

```yaml
database:
  host: "external-postgres.example.com"
  port: 5432
  sslMode: "require"  # or "verify-full" for strict validation
  sslCert: "/path/to/client-cert.pem"
  sslKey: "/path/to/client-key.pem"
  sslRootCert: "/path/to/ca-cert.pem"
```

### 3. Use Connection Pooling

For better performance with external databases:

```yaml
# PgBouncer example (deploy separately)
database:
  host: "pgbouncer-service"
  port: 6432  # PgBouncer port
```

### 4. Network Security

- Use private networking when possible
- Implement firewall rules
- Use VPC peering or VPN for cloud databases
- Restrict database access to application pods only

### 5. Least Privilege Access

```sql
-- Create application-specific user with limited permissions
CREATE USER app_user WITH PASSWORD 'secure-password';
GRANT CONNECT ON DATABASE "forms-flow-api" TO app_user;
GRANT USAGE ON SCHEMA public TO app_user;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_user;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_user;
```

## Troubleshooting

### Connection Refused

```bash
# Test connectivity from within the cluster
kubectl run -it --rm debug --image=postgres:16 --restart=Never -- \
  psql -h external-postgres.example.com -U formsflow -d forms-flow-api
```

### DNS Resolution Issues

```bash
# Test DNS resolution
kubectl run -it --rm debug --image=busybox --restart=Never -- \
  nslookup external-postgres.example.com
```

### Authentication Failures

- Verify username and password
- Check PostgreSQL `pg_hba.conf` for allowed connections
- Ensure user has required permissions

### SSL/TLS Issues

```bash
# Test SSL connection
kubectl run -it --rm debug --image=postgres:16 --restart=Never -- \
  psql "sslmode=require host=external-postgres.example.com \
       user=formsflow dbname=forms-flow-api"
```

## Migration from Patroni to External Database

If you're migrating from the built-in Patroni cluster to an external database:

### 1. Backup Data

```bash
# Backup all databases
for db in forms-flow-api forms-flow-bpm forms-flow-analytics forms-flow-admin forms-flow-idm; do
  kubectl exec -it <patroni-pod> -- \
    pg_dump -U postgres $db > backup-${db}.sql
done
```

### 2. Restore to External Database

```bash
# Restore to external database
for db in forms-flow-api forms-flow-bpm forms-flow-analytics forms-flow-admin forms-flow-idm; do
  psql -h external-postgres.example.com -U formsflow -d $db < backup-${db}.sql
done
```

### 3. Update Configuration

Update your Helm values to point to the external database (see examples above).

### 4. Upgrade Deployment

```bash
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  -f custom-values.yaml \
  --namespace formsflow
```

### 5. Verify

Test application functionality and verify data integrity.

### 6. Cleanup

Once confirmed working, remove the old Patroni deployment:

```bash
# This will only work if postgresql-ha.enabled is false
kubectl delete pvc -l app.kubernetes.io/name=postgresql-patroni
```

## Monitoring External Databases

When using external databases, ensure you have monitoring in place:

1. **Database Performance Monitoring**: Use provider-specific tools (CloudWatch, Azure Monitor, Cloud SQL Insights)
2. **Connection Pool Monitoring**: Monitor connection counts and wait times
3. **Query Performance**: Track slow queries
4. **Resource Utilization**: Monitor CPU, memory, and IOPS

## Summary

The Patroni PostgreSQL HA chart now fully supports both deployment modes:

- **Managed (default)**: `postgresql-ha.enabled: true` deploys Patroni HA cluster
- **External**: `postgresql-ha.enabled: false` uses external database with configurations from individual service charts

This provides flexibility to:
- Start with managed database and migrate to external later
- Use cloud-managed databases (RDS, Azure DB, Cloud SQL)
- Connect to existing on-premise PostgreSQL servers
- Mix and match (some services with managed, others with external)

The configuration maintains backward compatibility with existing application charts while adding the ability to completely disable the database deployment when needed.

