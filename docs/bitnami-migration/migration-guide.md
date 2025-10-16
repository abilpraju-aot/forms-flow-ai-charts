# Bitnami to Official Images Migration Guide

## Table of Contents
1. [Overview](#overview)
2. [Prerequisites](#prerequisites)
3. [Pre-Migration Checklist](#pre-migration-checklist)
4. [PostgreSQL Migration](#postgresql-migration)
5. [MongoDB Migration](#mongodb-migration)
6. [Keycloak Migration](#keycloak-migration)
7. [Testing & Validation](#testing--validation)
8. [Rollback Procedures](#rollback-procedures)
9. [Troubleshooting](#troubleshooting)

## Overview

This guide provides step-by-step instructions for migrating forms-flow-ai-charts from Bitnami container images to official/community-supported alternatives.

**Migration Timeline:** Complete by September 28, 2025

**Recommended Migration Order:**
1. PostgreSQL (CloudNativePG)
2. MongoDB (MongoDB Community Operator)
3. Keycloak (Official Image)

## Prerequisites

### Required Tools
- Helm 3.8+
- kubectl 1.23+
- PostgreSQL client (psql) 14+
- MongoDB client (mongosh) 6.0+
- Access to Kubernetes cluster with admin privileges

### Required Operators
Install the following operators before migration:

```bash
# CloudNativePG Operator
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm upgrade --install cnpg \
  --namespace cnpg-system \
  --create-namespace \
  cnpg/cloudnative-pg

# MongoDB Community Operator
helm repo add mongodb https://mongodb.github.io/helm-charts
helm upgrade --install community-operator \
  --namespace mongodb \
  --create-namespace \
  mongodb/community-operator
```

### Verify Operator Installation

```bash
# Check CloudNativePG
kubectl get pods -n cnpg-system
kubectl api-resources | grep postgresql.cnpg.io

# Check MongoDB Community Operator
kubectl get pods -n mongodb
kubectl api-resources | grep mongodbcommunity.mongodb.com
```

## Pre-Migration Checklist

- [ ] Full backup of all databases created and verified
- [ ] Current Helm release values saved
- [ ] Maintenance window scheduled and communicated
- [ ] Rollback procedures documented and tested
- [ ] Monitoring and alerting configured
- [ ] Team trained on new configurations
- [ ] Customer notifications sent
- [ ] Testing environment validated

## PostgreSQL Migration

### Step 1: Backup Current PostgreSQL Data

```bash
# Get current PostgreSQL pod
NAMESPACE="your-namespace"
PG_POD=$(kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=postgresql-ha -o jsonpath='{.items[0].metadata.name}')

# Create backup directory
mkdir -p ./backups/postgresql

# Backup all databases
DATABASES=("forms-flow-ai" "forms-flow-admin" "forms-flow-analytics" "forms-flow-api" "forms-flow-bpm")

for DB in "${DATABASES[@]}"; do
  echo "Backing up $DB..."
  kubectl exec -n $NAMESPACE $PG_POD -- \
    pg_dump -U postgres -d $DB -F c -f /tmp/$DB.backup
  
  kubectl cp $NAMESPACE/$PG_POD:/tmp/$DB.backup ./backups/postgresql/$DB.backup
done

# Backup globals (roles, users)
kubectl exec -n $NAMESPACE $PG_POD -- \
  pg_dumpall -U postgres --globals-only -f /tmp/globals.sql

kubectl cp $NAMESPACE/$PG_POD:/tmp/globals.sql ./backups/postgresql/globals.sql
```

### Step 2: Update Helm Values

Create a new values file `values-cloudnative-pg.yaml`:

```yaml
# Disable legacy Bitnami PostgreSQL
postgresql-ha:
  enabled: false

# Enable CloudNativePG
cloudnative-pg:
  enabled: true
  cluster:
    instances: 3
    imageName: ghcr.io/cloudnative-pg/postgresql:17.2
    
    storage:
      size: 8Gi
      storageClass: "your-storage-class"  # Update as needed
    
    backup:
      enabled: true
      destinationPath: "s3://your-bucket/backups/postgresql"
      retentionPolicy: "30d"
      s3Credentials:
        accessKeyId:
          name: backup-credentials
          key: ACCESS_KEY_ID
        secretAccessKey:
          name: backup-credentials
          key: SECRET_ACCESS_KEY
  
  auth:
    username: postgres
    password: "your-secure-password"
    postgresPassword: "your-secure-admin-password"
```

### Step 3: Deploy CloudNativePG Cluster

```bash
# Update Helm dependencies
cd charts/forms-flow-ai
helm dependency update

# Deploy with new configuration
helm upgrade forms-flow-ai . \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-cloudnative-pg.yaml \
  --wait \
  --timeout 15m
```

### Step 4: Restore Data to CloudNativePG

```bash
# Wait for cluster to be ready
kubectl wait --for=condition=Ready \
  cluster/forms-flow-ai-postgresql \
  -n $NAMESPACE \
  --timeout=10m

# Get new PostgreSQL primary pod
CNPG_POD=$(kubectl get pods -n $NAMESPACE \
  -l cnpg.io/cluster=forms-flow-ai-postgresql,role=primary \
  -o jsonpath='{.items[0].metadata.name}')

# Copy backups to pod
for DB in "${DATABASES[@]}"; do
  kubectl cp ./backups/postgresql/$DB.backup \
    $NAMESPACE/$CNPG_POD:/tmp/$DB.backup
done

kubectl cp ./backups/postgresql/globals.sql \
  $NAMESPACE/$CNPG_POD:/tmp/globals.sql

# Restore globals first
kubectl exec -n $NAMESPACE $CNPG_POD -- \
  psql -U postgres -f /tmp/globals.sql

# Restore each database
for DB in "${DATABASES[@]}"; do
  echo "Restoring $DB..."
  kubectl exec -n $NAMESPACE $CNPG_POD -- \
    pg_restore -U postgres -d $DB -v /tmp/$DB.backup
done
```

### Step 5: Update Connection Strings

The new service name will be:
- **RW Service:** `forms-flow-ai-postgresql-rw` (port 5432)
- **RO Service:** `forms-flow-ai-postgresql-ro` (port 5432)
- **R Service:** `forms-flow-ai-postgresql-r` (port 5432)

If using the pooler, use:
- **Pooler Service:** `forms-flow-ai-postgresql-pooler-rw` (port 5432)

Update your application configurations to use the new service name.

### Step 6: Verify PostgreSQL Migration

```bash
# Check cluster status
kubectl describe cluster forms-flow-ai-postgresql -n $NAMESPACE

# Verify all instances are running
kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=forms-flow-ai-postgresql

# Test connection
kubectl exec -n $NAMESPACE $CNPG_POD -- psql -U postgres -c "\l"

# Verify data
for DB in "${DATABASES[@]}"; do
  echo "Checking $DB..."
  kubectl exec -n $NAMESPACE $CNPG_POD -- \
    psql -U postgres -d $DB -c "SELECT count(*) FROM pg_tables WHERE schemaname = 'public';"
done

# Check replication status
kubectl exec -n $NAMESPACE $CNPG_POD -- \
  psql -U postgres -c "SELECT * FROM pg_stat_replication;"
```

## MongoDB Migration

### Step 1: Backup Current MongoDB Data

```bash
# Get current MongoDB pod
MONGO_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=mongodb -o jsonpath='{.items[0].metadata.name}')

# Create backup directory
mkdir -p ./backups/mongodb

# Backup MongoDB
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongodump --username mongodb --password changeme \
  --authenticationDatabase admin \
  --db formsflow \
  --out /tmp/backup

# Copy backup
kubectl cp $NAMESPACE/$MONGO_POD:/tmp/backup ./backups/mongodb/
```

### Step 2: Update Helm Values

Add to your values file:

```yaml
# Disable legacy Bitnami MongoDB
mongodb:
  enabled: false

# Enable MongoDB Community Operator
community-operator:
  enabled: true

mongodb-community:
  enabled: true
  name: forms-flow-ai-mongodb
  members: 3
  version: "8.0.0"
  
  auth:
    enabled: true
    database: admin
    username: mongodb
    password: "your-secure-password"
    rootPassword: "your-secure-root-password"
  
  storage:
    size: 8Gi
    storageClass: "your-storage-class"
```

### Step 3: Deploy MongoDB Community

```bash
# Update dependencies
helm dependency update

# Deploy
helm upgrade forms-flow-ai . \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-mongodb-community.yaml \
  --wait
```

### Step 4: Restore MongoDB Data

```bash
# Wait for MongoDB to be ready
kubectl wait --for=condition=Ready \
  mongodbcommunity/forms-flow-ai-mongodb \
  -n $NAMESPACE \
  --timeout=10m

# Get MongoDB pod
MONGO_NEW_POD=$(kubectl get pods -n $NAMESPACE \
  -l app=forms-flow-ai-mongodb-svc \
  -o jsonpath='{.items[0].metadata.name}')

# Copy backup to pod
kubectl cp ./backups/mongodb/formsflow \
  $NAMESPACE/$MONGO_NEW_POD:/tmp/backup/formsflow

# Restore
kubectl exec -n $NAMESPACE $MONGO_NEW_POD -- \
  mongorestore --username mongodb --password your-secure-password \
  --authenticationDatabase admin \
  --db formsflow \
  /tmp/backup/formsflow
```

### Step 5: Update Connection Strings

New MongoDB connection string format:
```
mongodb://mongodb:password@forms-flow-ai-mongodb-svc:27017/formsflow?replicaSet=forms-flow-ai-mongodb&authSource=admin
```

Update the `MONGODB_URI` in your configmap.

### Step 6: Verify MongoDB Migration

```bash
# Check MongoDB status
kubectl get mongodbcommunity -n $NAMESPACE

# Verify replica set
kubectl exec -n $NAMESPACE $MONGO_NEW_POD -- \
  mongosh --username mongodb --password your-secure-password \
  --authenticationDatabase admin \
  --eval "rs.status()"

# Verify data
kubectl exec -n $NAMESPACE $MONGO_NEW_POD -- \
  mongosh --username mongodb --password your-secure-password \
  --authenticationDatabase admin \
  --eval "use formsflow; db.getCollectionNames()"
```

## Keycloak Migration

### Step 1: Backup Keycloak Realm

```bash
# Get current Keycloak pod
KC_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=keycloak \
  -o jsonpath='{.items[0].metadata.name}')

# Export realm
mkdir -p ./backups/keycloak

kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/bitnami/keycloak/bin/kc.sh export \
  --dir /tmp/realm-export \
  --realm forms-flow-ai

# Copy exported realm
kubectl cp $NAMESPACE/$KC_POD:/tmp/realm-export \
  ./backups/keycloak/realm-export
```

### Step 2: Update Helm Values for forms-flow-idm

```yaml
# Disable legacy Bitnami Keycloak
keycloak:
  enabled: false

# Enable official Keycloak
keycloak-official:
  enabled: true
  replicaCount: 1
  
  image:
    registry: quay.io
    repository: keycloak/keycloak
    tag: "26.1.4"
  
  auth:
    adminUser: admin
    adminPassword: "your-secure-password"
  
  externalDatabase:
    host: "forms-flow-idm-postgresql-rw"
    port: "5432"
    user: "postgres"
    database: "forms-flow-idm"
    password: "your-db-password"
  
  hostname: "your-keycloak-hostname.com"
  httpRelativePath: "/auth"
  
  ingress:
    enabled: true
    hostname: "your-keycloak-hostname.com"
    tls: true
```

### Step 3: Deploy Official Keycloak

```bash
cd charts/forms-flow-idm

# Update dependencies
helm dependency update

# Deploy
helm upgrade forms-flow-idm . \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-keycloak-official.yaml \
  --wait
```

### Step 4: Import Realm

```bash
# The realm should auto-import if placed in /opt/keycloak/data/import
# If manual import is needed:

KC_NEW_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/component=keycloak \
  -o jsonpath='{.items[0].metadata.name}')

# Copy realm export
kubectl cp ./backups/keycloak/realm-export/forms-flow-ai-realm.json \
  $NAMESPACE/$KC_NEW_POD:/tmp/realm.json

# Import using Admin API
kubectl exec -n $NAMESPACE $KC_NEW_POD -- \
  /opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 \
  --realm master \
  --user admin \
  --password your-secure-password

kubectl exec -n $NAMESPACE $KC_NEW_POD -- \
  /opt/keycloak/bin/kcadm.sh create realms \
  -f /tmp/realm.json
```

### Step 5: Verify Keycloak Migration

```bash
# Check pod status
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/component=keycloak

# Check logs
kubectl logs -n $NAMESPACE $KC_NEW_POD

# Test admin console access
curl -k https://your-keycloak-hostname.com/auth/

# Test token endpoint
curl https://your-keycloak-hostname.com/auth/realms/forms-flow-ai/.well-known/openid-configuration
```

## Testing & Validation

### PostgreSQL Testing

```bash
# Connection test from application
kubectl run psql-test --rm -it --restart=Never \
  --image=postgres:17 \
  --command -- psql -h forms-flow-ai-postgresql-rw \
  -U postgres -d forms-flow-ai -c "SELECT version();"

# Failover test
# Delete primary pod and verify automatic failover
PRIMARY_POD=$(kubectl get pods -n $NAMESPACE \
  -l cnpg.io/cluster=forms-flow-ai-postgresql,role=primary \
  -o jsonpath='{.items[0].metadata.name}')

kubectl delete pod $PRIMARY_POD -n $NAMESPACE

# Wait and verify new primary elected
kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=forms-flow-ai-postgresql
```

### MongoDB Testing

```bash
# Connection test
kubectl run mongo-test --rm -it --restart=Never \
  --image=mongo:8.0 \
  --command -- mongosh \
  "mongodb://mongodb:password@forms-flow-ai-mongodb-svc:27017/formsflow?replicaSet=forms-flow-ai-mongodb&authSource=admin" \
  --eval "db.serverStatus()"

# Replica set test
kubectl exec -n $NAMESPACE $MONGO_NEW_POD -- \
  mongosh --username mongodb --password password \
  --authenticationDatabase admin \
  --eval "rs.status().members.forEach(m => print(m.name + ': ' + m.stateStr))"
```

### Keycloak Testing

```bash
# Test SSO login
# 1. Open browser to https://your-hostname/admin
# 2. Login with admin credentials
# 3. Verify realm is present
# 4. Test user authentication

# Test API
TOKEN=$(curl -X POST "https://your-hostname/auth/realms/forms-flow-ai/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "username=test-user" \
  -d "password=test-password" \
  -d "grant_type=password" \
  -d "client_id=forms-flow-web" | jq -r '.access_token')

echo $TOKEN
```

### Application Integration Testing

1. **Forms-Flow-API:** Verify database connections and authentication
2. **Forms-Flow-BPM:** Test workflow execution
3. **Forms-Flow-Forms:** Test form submissions
4. **Forms-Flow-Web:** Test UI and SSO
5. **Forms-Flow-Analytics:** Verify data queries

## Rollback Procedures

### PostgreSQL Rollback

```bash
# Re-enable Bitnami PostgreSQL
helm upgrade forms-flow-ai charts/forms-flow-ai \
  -n $NAMESPACE \
  --set postgresql-ha.enabled=true \
  --set cloudnative-pg.enabled=false \
  --wait

# Restore data from backup
# (Follow backup restoration procedures)
```

### MongoDB Rollback

```bash
# Re-enable Bitnami MongoDB
helm upgrade forms-flow-ai charts/forms-flow-ai \
  -n $NAMESPACE \
  --set mongodb.enabled=true \
  --set mongodb-community.enabled=false \
  --set community-operator.enabled=false \
  --wait
```

### Keycloak Rollback

```bash
# Re-enable Bitnami Keycloak
helm upgrade forms-flow-idm charts/forms-flow-idm \
  -n $NAMESPACE \
  --set keycloak.enabled=true \
  --set keycloak-official.enabled=false \
  --wait
```

## Troubleshooting

### PostgreSQL Issues

**Issue:** Pods not starting
```bash
# Check events
kubectl describe cluster forms-flow-ai-postgresql -n $NAMESPACE

# Check logs
kubectl logs -n $NAMESPACE -l cnpg.io/cluster=forms-flow-ai-postgresql
```

**Issue:** Replication lag
```bash
# Check replication status
kubectl exec -n $NAMESPACE $CNPG_POD -- \
  psql -U postgres -x -c "SELECT * FROM pg_stat_replication;"
```

### MongoDB Issues

**Issue:** Replica set not forming
```bash
# Check operator logs
kubectl logs -n mongodb -l app.kubernetes.io/name=mongodb-kubernetes-operator

# Check MongoDB logs
kubectl logs -n $NAMESPACE -l app=forms-flow-ai-mongodb-svc
```

### Keycloak Issues

**Issue:** Themes not loading
```bash
# Check init container logs
kubectl logs -n $NAMESPACE $KC_NEW_POD -c formsflow-themes

# Verify theme files
kubectl exec -n $NAMESPACE $KC_NEW_POD -- ls -la /opt/keycloak/themes
```

**Issue:** Database connection failed
```bash
# Check database connectivity
kubectl exec -n $NAMESPACE $KC_NEW_POD -- \
  psql -h forms-flow-idm-postgresql-rw -U postgres -d forms-flow-idm -c "SELECT 1;"
```

### General Troubleshooting

```bash
# Check all pods
kubectl get pods -n $NAMESPACE

# Check services
kubectl get svc -n $NAMESPACE

# Check PVCs
kubectl get pvc -n $NAMESPACE

# Check events
kubectl get events -n $NAMESPACE --sort-by='.lastTimestamp'
```

## Post-Migration Tasks

- [ ] Monitor resource usage for 7 days
- [ ] Verify backup schedules are working
- [ ] Update monitoring dashboards
- [ ] Update documentation
- [ ] Schedule Bitnami resource cleanup (after 30 days)
- [ ] Conduct post-mortem meeting
- [ ] Update customer documentation

## Support

For issues or questions:
- DevOps Team: devops@organization.com
- Slack: #forms-flow-devops
- Documentation: https://docs.organization.com/bitnami-migration


