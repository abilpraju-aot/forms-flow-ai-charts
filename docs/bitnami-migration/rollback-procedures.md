# Bitnami Migration Rollback Procedures

## Overview

This document provides detailed procedures for rolling back from the new architecture (CloudNativePG, MongoDB Community Operator, Official Keycloak) to the legacy Bitnami images if issues are encountered.

**IMPORTANT:** These procedures should only be executed if:
1. Critical production issues are encountered
2. Data integrity is at risk
3. Performance degradation is unacceptable
4. Authorized by senior technical leadership

## Pre-Rollback Checklist

Before initiating rollback:

- [ ] Document the issue requiring rollback
- [ ] Capture logs from all affected components
- [ ] Take snapshots of current state
- [ ] Create fresh backups of all data
- [ ] Notify all stakeholders
- [ ] Obtain approval from technical leadership
- [ ] Confirm maintenance window

## Rollback Decision Matrix

| Severity | Symptoms | Action |
|----------|----------|--------|
| **P1 - Critical** | Complete service outage, data loss | Immediate rollback |
| **P2 - High** | Partial service degradation, authentication failures | Rollback within 2 hours |
| **P3 - Medium** | Performance issues, minor bugs | Attempt fixes, rollback if unresolved in 4 hours |
| **P4 - Low** | Cosmetic issues, non-critical features | Schedule fix, no immediate rollback |

---

## PostgreSQL Rollback

### Scenario 1: Rollback Before Data Migration (Clean Rollback)

If rollback is needed before migrating data to CloudNativePG:

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-ai"

echo "=== PostgreSQL Clean Rollback ==="

# Step 1: Scale down applications to prevent new connections
kubectl scale deployment -n $NAMESPACE \
  -l component=forms-flow-api --replicas=0

kubectl scale deployment -n $NAMESPACE \
  -l component=forms-flow-bpm --replicas=0

# Step 2: Delete CloudNativePG resources
kubectl delete cluster forms-flow-ai-postgresql -n $NAMESPACE
kubectl delete pooler forms-flow-ai-postgresql-pooler -n $NAMESPACE

# Step 3: Update Helm values
helm upgrade $RELEASE charts/forms-flow-ai \
  -n $NAMESPACE \
  --set cloudnative-pg.enabled=false \
  --set postgresql-ha.enabled=true \
  --wait \
  --timeout 15m

# Step 4: Verify Bitnami PostgreSQL is running
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=postgresql-ha

# Step 5: Scale up applications
kubectl scale deployment -n $NAMESPACE \
  -l component=forms-flow-api --replicas=3

kubectl scale deployment -n $NAMESPACE \
  -l component=forms-flow-bpm --replicas=2

echo "✓ Rollback complete"
```

### Scenario 2: Rollback After Data Migration (Data Restore Required)

If data was migrated to CloudNativePG:

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-ai"
BACKUP_DIR="./backups/postgresql"

echo "=== PostgreSQL Rollback with Data Restore ==="

# Step 1: Scale down applications
kubectl scale deployment -n $NAMESPACE --all --replicas=0

# Step 2: Delete CloudNativePG resources
kubectl delete cluster forms-flow-ai-postgresql -n $NAMESPACE --wait=true
kubectl delete pooler forms-flow-ai-postgresql-pooler -n $NAMESPACE

# Step 3: Delete PVCs from CloudNativePG (CAUTION!)
kubectl delete pvc -n $NAMESPACE -l cnpg.io/cluster=forms-flow-ai-postgresql

# Step 4: Deploy Bitnami PostgreSQL
helm upgrade $RELEASE charts/forms-flow-ai \
  -n $NAMESPACE \
  --set cloudnative-pg.enabled=false \
  --set postgresql-ha.enabled=true \
  --wait \
  --timeout 15m

# Step 5: Wait for PostgreSQL to be ready
kubectl wait --for=condition=Ready \
  pod -l app.kubernetes.io/name=postgresql-ha,app.kubernetes.io/component=postgresql \
  -n $NAMESPACE \
  --timeout=10m

# Step 6: Get PostgreSQL pod
PG_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=postgresql-ha,app.kubernetes.io/component=postgresql \
  -o jsonpath='{.items[0].metadata.name}')

# Step 7: Restore data from backups
echo "Restoring databases from backup..."

DATABASES=("forms-flow-ai" "forms-flow-admin" "forms-flow-analytics" "forms-flow-api" "forms-flow-bpm")

# Copy backups to pod
for DB in "${DATABASES[@]}"; do
  kubectl cp $BACKUP_DIR/$DB.backup $NAMESPACE/$PG_POD:/tmp/$DB.backup
done

kubectl cp $BACKUP_DIR/globals.sql $NAMESPACE/$PG_POD:/tmp/globals.sql

# Restore globals
kubectl exec -n $NAMESPACE $PG_POD -- \
  psql -U postgres -f /tmp/globals.sql

# Restore each database
for DB in "${DATABASES[@]}"; do
  echo "Restoring $DB..."
  
  # Drop and recreate database
  kubectl exec -n $NAMESPACE $PG_POD -- \
    psql -U postgres -c "DROP DATABASE IF EXISTS \"$DB\";"
  
  kubectl exec -n $NAMESPACE $PG_POD -- \
    psql -U postgres -c "CREATE DATABASE \"$DB\";"
  
  # Restore data
  kubectl exec -n $NAMESPACE $PG_POD -- \
    pg_restore -U postgres -d $DB -v /tmp/$DB.backup
done

# Step 8: Verify data
echo "Verifying data..."
for DB in "${DATABASES[@]}"; do
  COUNT=$(kubectl exec -n $NAMESPACE $PG_POD -- \
    psql -U postgres -d $DB -tAc "SELECT count(*) FROM pg_tables WHERE schemaname = 'public';")
  echo "$DB: $COUNT tables"
done

# Step 9: Scale up applications with old connection strings
# Update connection strings back to: forms-flow-ai-postgresql-ha-pgpool
kubectl set env deployment/forms-flow-api -n $NAMESPACE \
  DB_HOST=forms-flow-ai-postgresql-ha-pgpool

kubectl scale deployment -n $NAMESPACE --all --replicas=1

echo "✓ PostgreSQL rollback complete"
echo "⚠ Monitor applications for 30 minutes"
```

### PostgreSQL Rollback Validation

```bash
#!/bin/bash
NAMESPACE="your-namespace"

echo "=== Validating PostgreSQL Rollback ==="

# Check pods
echo "Checking pods..."
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=postgresql-ha

# Test connection
PG_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=postgresql-ha \
  -o jsonpath='{.items[0].metadata.name}')

echo "Testing connection..."
kubectl exec -n $NAMESPACE $PG_POD -- psql -U postgres -c "SELECT version();"

# Verify databases
echo "Verifying databases..."
kubectl exec -n $NAMESPACE $PG_POD -- \
  psql -U postgres -c "\l"

# Test application connectivity
echo "Testing application connectivity..."
API_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-api -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n $NAMESPACE $API_POD --tail=50 | grep -i "database.*connected"

echo "✓ Validation complete"
```

---

## MongoDB Rollback

### Scenario 1: Rollback Before Data Migration

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-ai"

echo "=== MongoDB Clean Rollback ==="

# Step 1: Scale down applications
kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=0

# Step 2: Delete MongoDB Community resources
kubectl delete mongodbcommunity forms-flow-ai-mongodb -n $NAMESPACE

# Step 3: Delete MongoDB PVCs
kubectl delete pvc -n $NAMESPACE -l app=forms-flow-ai-mongodb-svc

# Step 4: Update Helm values
helm upgrade $RELEASE charts/forms-flow-ai \
  -n $NAMESPACE \
  --set mongodb-community.enabled=false \
  --set community-operator.enabled=false \
  --set mongodb.enabled=true \
  --wait \
  --timeout 15m

# Step 5: Verify Bitnami MongoDB is running
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=mongodb

# Step 6: Scale up applications
kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=2

echo "✓ Rollback complete"
```

### Scenario 2: Rollback After Data Migration

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-ai"
BACKUP_DIR="./backups/mongodb"

echo "=== MongoDB Rollback with Data Restore ==="

# Step 1: Scale down applications
kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=0

# Step 2: Delete MongoDB Community resources
kubectl delete mongodbcommunity forms-flow-ai-mongodb -n $NAMESPACE --wait=true

# Step 3: Delete PVCs
kubectl delete pvc -n $NAMESPACE -l app=forms-flow-ai-mongodb-svc

# Step 4: Deploy Bitnami MongoDB
helm upgrade $RELEASE charts/forms-flow-ai \
  -n $NAMESPACE \
  --set mongodb-community.enabled=false \
  --set community-operator.enabled=false \
  --set mongodb.enabled=true \
  --wait \
  --timeout 15m

# Step 5: Wait for MongoDB to be ready
kubectl wait --for=condition=Ready \
  pod -l app.kubernetes.io/name=mongodb \
  -n $NAMESPACE \
  --timeout=10m

# Step 6: Restore data
MONGO_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=mongodb \
  -o jsonpath='{.items[0].metadata.name}')

# Copy backup to pod
kubectl cp $BACKUP_DIR/formsflow $NAMESPACE/$MONGO_POD:/tmp/backup/formsflow

# Restore
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongorestore --username mongodb --password changeme \
  --authenticationDatabase admin \
  --db formsflow \
  /tmp/backup/formsflow

# Step 7: Verify data
echo "Verifying data..."
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongosh --username mongodb --password changeme \
  --authenticationDatabase admin \
  --eval "use formsflow; db.getCollectionNames()"

# Step 8: Update connection strings and scale up
kubectl set env deployment/forms-flow-forms -n $NAMESPACE \
  MONGODB_URI='mongodb://mongodb:changeme@forms-flow-ai-mongodb:27017/formsflow?replicaSet=rs0&authSource=admin'

kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=2

echo "✓ MongoDB rollback complete"
```

### MongoDB Rollback Validation

```bash
#!/bin/bash
NAMESPACE="your-namespace"

echo "=== Validating MongoDB Rollback ==="

# Check pods
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=mongodb

# Test connection
MONGO_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=mongodb \
  -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongosh --username mongodb --password changeme \
  --authenticationDatabase admin \
  --eval "db.serverStatus().ok"

# Check collections
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongosh --username mongodb --password changeme \
  --authenticationDatabase admin \
  --eval "use formsflow; db.getCollectionNames()"

# Test application
FORMS_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-forms -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n $NAMESPACE $FORMS_POD --tail=50 | grep -i "mongodb.*connected"

echo "✓ Validation complete"
```

---

## Keycloak Rollback

### Scenario 1: Rollback Before Configuration

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-idm"

echo "=== Keycloak Clean Rollback ==="

# Step 1: Scale down dependent applications
kubectl scale deployment -n $NAMESPACE --all --replicas=0

# Step 2: Delete official Keycloak resources
kubectl delete deployment forms-flow-idm-keycloak -n $NAMESPACE
kubectl delete service forms-flow-idm-keycloak -n $NAMESPACE
kubectl delete ingress forms-flow-idm-keycloak -n $NAMESPACE

# Step 3: Update Helm values
helm upgrade $RELEASE charts/forms-flow-idm \
  -n $NAMESPACE \
  --set keycloak-official.enabled=false \
  --set keycloak.enabled=true \
  --wait \
  --timeout 15m

# Step 4: Verify Bitnami Keycloak is running
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=keycloak

# Step 5: Scale up applications
kubectl scale deployment -n $NAMESPACE --all --replicas=1

echo "✓ Rollback complete"
```

### Scenario 2: Rollback After Realm Migration

```bash
#!/bin/bash
NAMESPACE="your-namespace"
RELEASE="forms-flow-idm"
BACKUP_DIR="./backups/keycloak"

echo "=== Keycloak Rollback with Realm Restore ==="

# Step 1: Scale down all applications
kubectl scale deployment -n $NAMESPACE --all --replicas=0

# Step 2: Delete official Keycloak
kubectl delete deployment forms-flow-idm-keycloak -n $NAMESPACE --wait=true
kubectl delete service forms-flow-idm-keycloak -n $NAMESPACE
kubectl delete ingress forms-flow-idm-keycloak -n $NAMESPACE

# Step 3: Deploy Bitnami Keycloak
helm upgrade $RELEASE charts/forms-flow-idm \
  -n $NAMESPACE \
  --set keycloak-official.enabled=false \
  --set keycloak.enabled=true \
  --wait \
  --timeout 15m

# Step 4: Wait for Keycloak to be ready
kubectl wait --for=condition=Available \
  deployment -l app.kubernetes.io/name=keycloak \
  -n $NAMESPACE \
  --timeout=10m

# Step 5: Import realm
KC_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=keycloak \
  -o jsonpath='{.items[0].metadata.name}')

# Copy realm export
kubectl cp $BACKUP_DIR/realm-export/forms-flow-ai-realm.json \
  $NAMESPACE/$KC_POD:/tmp/realm.json

# Import realm
kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/bitnami/keycloak/bin/kc.sh import \
  --file /tmp/realm.json

# Step 6: Restart Keycloak to load realm
kubectl rollout restart deployment -l app.kubernetes.io/name=keycloak -n $NAMESPACE
kubectl rollout status deployment -l app.kubernetes.io/name=keycloak -n $NAMESPACE

# Step 7: Update ingress hostnames if changed
# (Manually verify ingress configuration)

# Step 8: Scale up applications
kubectl scale deployment -n $NAMESPACE --all --replicas=1

echo "✓ Keycloak rollback complete"
echo "⚠ Verify SSO functionality manually"
```

### Keycloak Rollback Validation

```bash
#!/bin/bash
NAMESPACE="your-namespace"

echo "=== Validating Keycloak Rollback ==="

# Check pods
kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=keycloak

# Get pod
KC_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/name=keycloak \
  -o jsonpath='{.items[0].metadata.name}')

# Check logs
kubectl logs -n $NAMESPACE $KC_POD --tail=100 | grep -i "started"

# Test admin console (manual)
echo "Test admin console at: https://your-keycloak-url/auth/admin"
echo "Login with admin credentials"

# Test realm
kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/bitnami/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 \
  --realm master \
  --user admin

kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/bitnami/keycloak/bin/kcadm.sh get realms

echo "✓ Validation complete"
echo "⚠ Perform manual SSO testing"
```

---

## Complete System Rollback

If all components need to be rolled back:

```bash
#!/bin/bash
NAMESPACE="your-namespace"

echo "=== Complete System Rollback ==="
echo "⚠ WARNING: This will rollback all components"
read -p "Continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
  echo "Rollback cancelled"
  exit 0
fi

# Step 1: Scale down all applications
kubectl scale deployment -n $NAMESPACE --all --replicas=0

# Step 2: Rollback PostgreSQL
./rollback-postgresql.sh

# Step 3: Rollback MongoDB
./rollback-mongodb.sh

# Step 4: Rollback Keycloak
./rollback-keycloak.sh

# Step 5: Update all connection strings
# (This depends on your specific configuration)

# Step 6: Scale up applications gradually
kubectl scale deployment -n $NAMESPACE forms-flow-api --replicas=1
sleep 30

kubectl scale deployment -n $NAMESPACE forms-flow-bpm --replicas=1
sleep 30

kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=1
sleep 30

kubectl scale deployment -n $NAMESPACE forms-flow-web --replicas=1

echo "✓ Complete system rollback finished"
echo "⚠ Monitor for 1 hour before scaling to full capacity"
```

---

## Post-Rollback Actions

### Immediate Actions (Within 1 Hour)

- [ ] Verify all services are running
- [ ] Test critical user workflows
- [ ] Check error logs
- [ ] Verify data integrity
- [ ] Test authentication flows
- [ ] Monitor resource usage
- [ ] Update status page

### Short Term (Within 24 Hours)

- [ ] Conduct incident review
- [ ] Document root cause
- [ ] Update rollback procedures
- [ ] Notify all stakeholders of status
- [ ] Plan remediation strategy
- [ ] Schedule post-mortem meeting

### Medium Term (Within 1 Week)

- [ ] Complete post-mortem document
- [ ] Identify gaps in testing
- [ ] Update migration procedures
- [ ] Plan second migration attempt
- [ ] Additional team training if needed

---

## Rollback Communication Template

```
Subject: [ALERT] Bitnami Migration Rollback Initiated

Priority: HIGH

Team,

We have initiated a rollback of the Bitnami image migration due to:
[REASON]

Timeline:
- Issue detected: [TIME]
- Rollback initiated: [TIME]
- Expected completion: [TIME]

Impact:
- Services affected: [LIST]
- Downtime: [ESTIMATED]
- Data: [NO LOSS / MINIMAL LOSS / DESCRIPTION]

Current Status:
[IN PROGRESS / COMPLETED]

Next Steps:
1. [ACTION]
2. [ACTION]

We will provide updates every 30 minutes.

For urgent questions, contact:
- Incident Commander: [NAME] - [PHONE]
- DevOps Lead: [NAME] - [PHONE]
```

---

## Rollback Decision Log

Document all rollback decisions:

```markdown
# Rollback Decision Log

**Date:** [YYYY-MM-DD HH:MM]
**Environment:** [Dev/Staging/Production]
**Components:** [PostgreSQL/MongoDB/Keycloak/All]

## Issue Description
[Detailed description of the problem]

## Impact Assessment
- Severity: [P1/P2/P3/P4]
- Users affected: [NUMBER/PERCENTAGE]
- Services down: [LIST]
- Data at risk: [YES/NO]

## Troubleshooting Attempted
1. [ACTION TAKEN]
2. [ACTION TAKEN]
3. [ACTION TAKEN]

## Rollback Decision
**Decision:** ROLLBACK
**Made by:** [NAME, TITLE]
**Time:** [HH:MM]
**Reason:** [EXPLANATION]

## Rollback Execution
- Start time: [HH:MM]
- End time: [HH:MM]
- Duration: [MINUTES]
- Issues encountered: [DESCRIPTION or NONE]

## Post-Rollback Status
- Services restored: [YES/NO]
- Data integrity: [VERIFIED/ISSUES]
- Performance: [NORMAL/DEGRADED]

## Lessons Learned
1. [LESSON]
2. [LESSON]

## Action Items
- [ ] [ACTION] - Owner: [NAME] - Due: [DATE]
- [ ] [ACTION] - Owner: [NAME] - Due: [DATE]
```

---

## Emergency Contacts

```
Incident Response Team:
- On-Call DevOps: [PHONE]
- Tech Lead: [PHONE]
- Database Admin: [PHONE]
- Security Lead: [PHONE]

Escalation:
- VP Engineering: [PHONE]
- CTO: [PHONE]

External Support:
- Cloud Provider Support: [PHONE/LINK]
- Managed Services: [PHONE/LINK]
```


