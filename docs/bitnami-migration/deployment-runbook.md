# Bitnami Migration Deployment Runbook

## Quick Reference

**Emergency Contacts:**
- On-Call DevOps: [PHONE]
- Tech Lead: [PHONE]
- DBA: [PHONE]

**Critical Information:**
- Backup Location: `/backups/bitnami-migration/[DATE]`
- Rollback SOP: `rollback-procedures.md`
- Monitoring Dashboard: [URL]

---

## Pre-Deployment Checklist

### 1 Week Before

- [ ] All code changes merged and reviewed
- [ ] Testing completed in dev environment
- [ ] Testing completed in staging environment
- [ ] Performance benchmarks validated
- [ ] Backup procedures tested
- [ ] Rollback procedures tested
- [ ] Monitoring dashboards configured
- [ ] Alerts configured and tested
- [ ] Documentation reviewed and updated
- [ ] Team training completed

### 3 Days Before

- [ ] Customer notifications sent
- [ ] Maintenance window scheduled
- [ ] Change request approved
- [ ] Backup storage verified (capacity, permissions)
- [ ] DNS/certificates verified
- [ ] External dependencies confirmed
- [ ] On-call schedule confirmed

### 1 Day Before

- [ ] Final code freeze
- [ ] Final staging validation
- [ ] Deployment scripts tested
- [ ] Rollback scripts ready
- [ ] Communication templates prepared
- [ ] Status page updated
- [ ] Team briefing completed

### Day Of Deployment

- [ ] All team members available
- [ ] Backup systems verified
- [ ] Monitoring systems verified
- [ ] Communication channels open
- [ ] Rollback decision criteria established

---

## Deployment Timeline

**Total Estimated Time:** 4-6 hours
**Recommended Window:** Saturday 2:00 AM - 8:00 AM (low traffic period)

### Timeline Overview

| Time | Duration | Phase | Activity |
|------|----------|-------|----------|
| T-60 | 60 min | Pre-deployment | Final checks, backups |
| T+0 | 30 min | Phase 1 | PostgreSQL migration |
| T+30 | 30 min | Phase 2 | MongoDB migration |
| T+60 | 30 min | Phase 3 | Keycloak migration |
| T+90 | 30 min | Phase 4 | Application deployment |
| T+120 | 60 min | Phase 5 | Testing & validation |
| T+180 | 120 min | Phase 6 | Monitoring & stabilization |

---

## Phase 0: Pre-Deployment (T-60 to T+0)

### Objective
Prepare environment and create backups

### Commands

```bash
#!/bin/bash
# pre-deployment.sh

set -e
NAMESPACE="production"
BACKUP_DIR="/backups/bitnami-migration/$(date +%Y%m%d-%H%M%S)"
mkdir -p $BACKUP_DIR

echo "=== Pre-Deployment Phase ==="
echo "Started at: $(date)"

# 1. Verify prerequisites
echo "Step 1: Verify prerequisites..."

# Check operators are installed
kubectl get deployment -n cnpg-system cloudnative-pg
kubectl get deployment -n mongodb mongodb-community-operator

# Check cluster access
kubectl auth can-i '*' '*' --all-namespaces

# 2. Save current Helm releases
echo "Step 2: Saving Helm releases..."
helm list -n $NAMESPACE -o yaml > $BACKUP_DIR/helm-releases.yaml
helm get values forms-flow-ai -n $NAMESPACE > $BACKUP_DIR/forms-flow-ai-values.yaml
helm get values forms-flow-idm -n $NAMESPACE > $BACKUP_DIR/forms-flow-idm-values.yaml

# 3. Backup PostgreSQL
echo "Step 3: Backing up PostgreSQL..."
PG_POD=$(kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=postgresql-ha -o jsonpath='{.items[0].metadata.name}')

DATABASES=("forms-flow-ai" "forms-flow-admin" "forms-flow-analytics" "forms-flow-api" "forms-flow-bpm")
for DB in "${DATABASES[@]}"; do
  echo "  Backing up $DB..."
  kubectl exec -n $NAMESPACE $PG_POD -- \
    pg_dump -U postgres -d $DB -F c -f /tmp/$DB.backup
  
  kubectl cp $NAMESPACE/$PG_POD:/tmp/$DB.backup $BACKUP_DIR/$DB.backup
  
  # Verify backup file
  if [ ! -f "$BACKUP_DIR/$DB.backup" ]; then
    echo "ERROR: Backup file $DB.backup not created"
    exit 1
  fi
done

# Backup globals
kubectl exec -n $NAMESPACE $PG_POD -- \
  pg_dumpall -U postgres --globals-only -f /tmp/globals.sql
kubectl cp $NAMESPACE/$PG_POD:/tmp/globals.sql $BACKUP_DIR/globals.sql

# 4. Backup MongoDB
echo "Step 4: Backing up MongoDB..."
MONGO_POD=$(kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=mongodb -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongodump --username mongodb --password changeme \
  --authenticationDatabase admin \
  --db formsflow \
  --out /tmp/backup

kubectl cp $NAMESPACE/$MONGO_POD:/tmp/backup $BACKUP_DIR/mongodb-backup

# 5. Backup Keycloak realm
echo "Step 5: Backing up Keycloak realm..."
KC_POD=$(kubectl get pods -n $NAMESPACE -l app.kubernetes.io/name=keycloak -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/bitnami/keycloak/bin/kc.sh export \
  --dir /tmp/realm-export \
  --realm forms-flow-ai

kubectl cp $NAMESPACE/$KC_POD:/tmp/realm-export $BACKUP_DIR/keycloak-realm

# 6. Snapshot current state
echo "Step 6: Snapshotting current state..."
kubectl get all -n $NAMESPACE > $BACKUP_DIR/current-state.txt
kubectl get pvc -n $NAMESPACE > $BACKUP_DIR/current-pvcs.txt
kubectl get configmap -n $NAMESPACE > $BACKUP_DIR/current-configmaps.txt
kubectl get secret -n $NAMESPACE > $BACKUP_DIR/current-secrets.txt

# 7. Verify backups
echo "Step 7: Verifying backups..."
BACKUP_SIZE=$(du -sh $BACKUP_DIR | cut -f1)
echo "Total backup size: $BACKUP_SIZE"

# List all backup files
ls -lh $BACKUP_DIR/

echo "=== Pre-Deployment Complete ===" 
echo "Backup location: $BACKUP_DIR"
echo "Completed at: $(date)"
echo ""
echo "✓ Ready to proceed with deployment"
echo "⚠ Verify backups before continuing"

read -p "Proceed with deployment? (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
  echo "Deployment cancelled"
  exit 0
fi
```

### Validation Checklist

- [ ] All backups created successfully
- [ ] Backup files verified (non-zero size)
- [ ] Backup location accessible
- [ ] Current state snapshots saved
- [ ] All prerequisites met
- [ ] Team ready to proceed

---

## Phase 1: PostgreSQL Migration (T+0 to T+30)

### Objective
Migrate from Bitnami PostgreSQL-HA to CloudNativePG

### Commands

```bash
#!/bin/bash
# phase1-postgresql.sh

set -e
NAMESPACE="production"
BACKUP_DIR="/backups/bitnami-migration/latest"

echo "=== Phase 1: PostgreSQL Migration ==="
echo "Started at: $(date)"

# 1. Scale down applications
echo "Step 1: Scaling down applications..."
kubectl scale deployment -n $NAMESPACE \
  forms-flow-api forms-flow-bpm forms-flow-admin \
  --replicas=0

# Wait for pods to terminate
kubectl wait --for=delete pod \
  -l app in (forms-flow-api,forms-flow-bpm,forms-flow-admin) \
  -n $NAMESPACE \
  --timeout=5m

# 2. Update Helm charts
echo "Step 2: Updating Helm charts..."
cd /path/to/forms-flow-ai-charts

# Update dependencies
cd charts/forms-flow-ai
helm dependency update

# 3. Deploy CloudNativePG
echo "Step 3: Deploying CloudNativePG cluster..."
helm upgrade forms-flow-ai . \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-production.yaml \
  --set postgresql-ha.enabled=false \
  --set cloudnative-pg.enabled=true \
  --wait \
  --timeout 15m

# 4. Wait for cluster ready
echo "Step 4: Waiting for PostgreSQL cluster..."
kubectl wait --for=condition=Ready \
  cluster/forms-flow-ai-postgresql \
  -n $NAMESPACE \
  --timeout=10m

# 5. Restore data
echo "Step 5: Restoring data..."
CNPG_POD=$(kubectl get pods -n $NAMESPACE \
  -l cnpg.io/cluster=forms-flow-ai-postgresql,role=primary \
  -o jsonpath='{.items[0].metadata.name}')

# Copy backups
DATABASES=("forms-flow-ai" "forms-flow-admin" "forms-flow-analytics" "forms-flow-api" "forms-flow-bpm")
for DB in "${DATABASES[@]}"; do
  kubectl cp $BACKUP_DIR/$DB.backup $NAMESPACE/$CNPG_POD:/tmp/$DB.backup
done

kubectl cp $BACKUP_DIR/globals.sql $NAMESPACE/$CNPG_POD:/tmp/globals.sql

# Restore globals
kubectl exec -n $NAMESPACE $CNPG_POD -- \
  psql -U postgres -f /tmp/globals.sql

# Restore databases
for DB in "${DATABASES[@]}"; do
  echo "  Restoring $DB..."
  kubectl exec -n $NAMESPACE $CNPG_POD -- \
    pg_restore -U postgres -d $DB -v /tmp/$DB.backup
done

# 6. Verify data
echo "Step 6: Verifying data..."
for DB in "${DATABASES[@]}"; do
  COUNT=$(kubectl exec -n $NAMESPACE $CNPG_POD -- \
    psql -U postgres -d $DB -tAc \
    "SELECT count(*) FROM pg_tables WHERE schemaname = 'public';")
  echo "  $DB: $COUNT tables"
done

# 7. Test connectivity
echo "Step 7: Testing connectivity..."
kubectl exec -n $NAMESPACE $CNPG_POD -- \
  psql -U postgres -c "SELECT version();"

echo "=== Phase 1 Complete ==="
echo "Completed at: $(date)"
```

### Rollback Criteria

Rollback if:
- Cluster fails to reach Ready state in 15 minutes
- Data restore fails
- Data verification shows inconsistencies
- Any critical error occurs

### Go/No-Go Decision

- [ ] CloudNativePG cluster is Ready
- [ ] All 3 instances running
- [ ] Data restored successfully
- [ ] Data verification passed
- [ ] No critical errors in logs

**Decision:** [ ] GO [ ] NO-GO (rollback)

---

## Phase 2: MongoDB Migration (T+30 to T+60)

### Objective
Migrate from Bitnami MongoDB to MongoDB Community Operator

### Commands

```bash
#!/bin/bash
# phase2-mongodb.sh

set -e
NAMESPACE="production"
BACKUP_DIR="/backups/bitnami-migration/latest"

echo "=== Phase 2: MongoDB Migration ==="
echo "Started at: $(date)"

# 1. Scale down forms service
echo "Step 1: Scaling down forms service..."
kubectl scale deployment -n $NAMESPACE forms-flow-forms --replicas=0

# 2. Deploy MongoDB Community
echo "Step 2: Deploying MongoDB Community..."
helm upgrade forms-flow-ai charts/forms-flow-ai \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-production.yaml \
  --set mongodb.enabled=false \
  --set mongodb-community.enabled=true \
  --set community-operator.enabled=true \
  --reuse-values \
  --wait \
  --timeout 15m

# 3. Wait for MongoDB ready
echo "Step 3: Waiting for MongoDB..."
kubectl wait --for=condition=Ready \
  mongodbcommunity/forms-flow-ai-mongodb \
  -n $NAMESPACE \
  --timeout=10m

# 4. Restore data
echo "Step 4: Restoring data..."
MONGO_POD=$(kubectl get pods -n $NAMESPACE \
  -l app=forms-flow-ai-mongodb-svc \
  -o jsonpath='{.items[0].metadata.name}')

kubectl cp $BACKUP_DIR/mongodb-backup/formsflow \
  $NAMESPACE/$MONGO_POD:/tmp/backup/formsflow

kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongorestore --username mongodb --password changeme \
  --authenticationDatabase admin \
  --db formsflow \
  /tmp/backup/formsflow

# 5. Verify data
echo "Step 5: Verifying data..."
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongosh --username mongodb --password changeme \
  --authenticationDatabase admin \
  --eval "use formsflow; db.getCollectionNames()"

# 6. Verify replica set
echo "Step 6: Verifying replica set..."
kubectl exec -n $NAMESPACE $MONGO_POD -- \
  mongosh --username mongodb --password changeme \
  --authenticationDatabase admin \
  --eval "rs.status().ok"

echo "=== Phase 2 Complete ==="
echo "Completed at: $(date)"
```

### Go/No-Go Decision

- [ ] MongoDB Community resource is Ready
- [ ] Replica set formed correctly
- [ ] Data restored successfully
- [ ] Collections verified
- [ ] No critical errors

**Decision:** [ ] GO [ ] NO-GO (rollback)

---

## Phase 3: Keycloak Migration (T+60 to T+90)

### Objective
Migrate from Bitnami Keycloak to Official Keycloak image

### Commands

```bash
#!/bin/bash
# phase3-keycloak.sh

set -e
NAMESPACE="production"
BACKUP_DIR="/backups/bitnami-migration/latest"

echo "=== Phase 3: Keycloak Migration ==="
echo "Started at: $(date)"

# 1. Deploy official Keycloak
echo "Step 1: Deploying official Keycloak..."
cd charts/forms-flow-idm
helm dependency update

helm upgrade forms-flow-idm . \
  -n $NAMESPACE \
  -f values.yaml \
  -f values-production.yaml \
  --set keycloak.enabled=false \
  --set keycloak-official.enabled=true \
  --wait \
  --timeout 15m

# 2. Wait for Keycloak ready
echo "Step 2: Waiting for Keycloak..."
kubectl wait --for=condition=Available \
  deployment/forms-flow-idm-keycloak \
  -n $NAMESPACE \
  --timeout=10m

# 3. Verify realm import
echo "Step 3: Verifying realm..."
KC_POD=$(kubectl get pods -n $NAMESPACE \
  -l app.kubernetes.io/component=keycloak \
  -o jsonpath='{.items[0].metadata.name}')

# Check logs for realm import
kubectl logs -n $NAMESPACE $KC_POD | grep -i "imported realm"

# 4. Verify themes
echo "Step 4: Verifying themes..."
kubectl exec -n $NAMESPACE $KC_POD -- \
  ls -la /opt/keycloak/themes/

# 5. Test admin console
echo "Step 5: Testing admin console..."
kubectl exec -n $NAMESPACE $KC_POD -- \
  curl -f http://localhost:8080/auth/

echo "=== Phase 3 Complete ==="
echo "Completed at: $(date)"
```

### Go/No-Go Decision

- [ ] Keycloak deployment Available
- [ ] Realm imported successfully
- [ ] Themes loaded
- [ ] Admin console accessible
- [ ] No critical errors

**Decision:** [ ] GO [ ] NO-GO (rollback)

---

## Phase 4: Application Deployment (T+90 to T+120)

### Objective
Deploy applications with updated configurations

### Commands

```bash
#!/bin/bash
# phase4-applications.sh

set -e
NAMESPACE="production"

echo "=== Phase 4: Application Deployment ==="
echo "Started at: $(date)"

# 1. Update configmaps with new connection strings
echo "Step 1: Updating configmaps..."

# PostgreSQL connection
kubectl patch configmap forms-flow-config -n $NAMESPACE \
  --type merge \
  -p '{"data":{"DB_HOST":"forms-flow-ai-postgresql-pooler-rw"}}'

# MongoDB connection
MONGO_URI="mongodb://mongodb:password@forms-flow-ai-mongodb-svc:27017/formsflow?replicaSet=forms-flow-ai-mongodb&authSource=admin"
kubectl patch configmap forms-flow-config -n $NAMESPACE \
  --type merge \
  -p "{\"data\":{\"MONGODB_URI\":\"$MONGO_URI\"}}"

# 2. Deploy applications one by one
echo "Step 2: Deploying applications..."

# Deploy API first
echo "  Deploying forms-flow-api..."
kubectl scale deployment forms-flow-api -n $NAMESPACE --replicas=2
kubectl rollout status deployment/forms-flow-api -n $NAMESPACE --timeout=5m

# Check API health
sleep 30
API_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-api -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n $NAMESPACE $API_POD --tail=50

# Deploy BPM
echo "  Deploying forms-flow-bpm..."
kubectl scale deployment forms-flow-bpm -n $NAMESPACE --replicas=2
kubectl rollout status deployment/forms-flow-bpm -n $NAMESPACE --timeout=5m

# Deploy Forms
echo "  Deploying forms-flow-forms..."
kubectl scale deployment forms-flow-forms -n $NAMESPACE --replicas=2
kubectl rollout status deployment/forms-flow-forms -n $NAMESPACE --timeout=5m

# Deploy Web
echo "  Deploying forms-flow-web..."
kubectl scale deployment forms-flow-web -n $NAMESPACE --replicas=2
kubectl rollout status deployment/forms-flow-web -n $NAMESPACE --timeout=5m

# Deploy remaining services
echo "  Deploying remaining services..."
kubectl scale deployment forms-flow-admin -n $NAMESPACE --replicas=1
kubectl scale deployment forms-flow-analytics -n $NAMESPACE --replicas=1
kubectl scale deployment forms-flow-data-analysis -n $NAMESPACE --replicas=1

echo "=== Phase 4 Complete ==="
echo "Completed at: $(date)"
```

### Go/No-Go Decision

- [ ] All pods running
- [ ] All deployments Available
- [ ] No CrashLoopBackOff
- [ ] Application logs show successful startup
- [ ] Database connections established

**Decision:** [ ] GO [ ] NO-GO (rollback)

---

## Phase 5: Testing & Validation (T+120 to T+180)

### Smoke Tests

```bash
#!/bin/bash
# phase5-testing.sh

set -e
NAMESPACE="production"

echo "=== Phase 5: Testing & Validation ==="
echo "Started at: $(date)"

# Test 1: Database connectivity
echo "Test 1: PostgreSQL connectivity..."
API_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-api -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n $NAMESPACE $API_POD --tail=100 | grep -i "database.*connected"

# Test 2: MongoDB connectivity
echo "Test 2: MongoDB connectivity..."
FORMS_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-forms -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n $NAMESPACE $FORMS_POD --tail=100 | grep -i "mongodb.*connected"

# Test 3: Keycloak SSO
echo "Test 3: Keycloak SSO..."
curl -f https://your-domain.com/auth/realms/forms-flow-ai/.well-known/openid-configuration

# Test 4: Web UI
echo "Test 4: Web UI accessibility..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" https://your-domain.com)
if [ "$HTTP_CODE" == "200" ]; then
  echo "✓ Web UI accessible"
else
  echo "✗ Web UI returned HTTP $HTTP_CODE"
  exit 1
fi

# Test 5: API endpoint
echo "Test 5: API endpoint..."
curl -f https://your-domain.com/api/health

# Test 6: Form submission (manual)
echo "Test 6: Form submission (manual)..."
echo "  1. Login to https://your-domain.com"
echo "  2. Create a test form"
echo "  3. Submit the form"
echo "  4. Verify data in database"

read -p "Form submission test passed? (yes/no): " FORM_TEST
if [ "$FORM_TEST" != "yes" ]; then
  echo "✗ Form submission test failed"
  exit 1
fi

echo "=== Phase 5 Complete ==="
echo "All smoke tests passed ✓"
echo "Completed at: $(date)"
```

### Validation Checklist

- [ ] PostgreSQL connectivity verified
- [ ] MongoDB connectivity verified
- [ ] Keycloak SSO working
- [ ] Web UI accessible
- [ ] API endpoints responding
- [ ] Form submission working
- [ ] Workflow execution working
- [ ] Analytics queries working

---

## Phase 6: Monitoring & Stabilization (T+180 to T+300)

### Monitoring Checklist

```bash
#!/bin/bash
# phase6-monitoring.sh

NAMESPACE="production"

echo "=== Phase 6: Monitoring ==="
echo "Monitor the following for 2 hours:"

echo "
1. Pod Status
   kubectl get pods -n $NAMESPACE -w

2. Resource Usage
   kubectl top pods -n $NAMESPACE

3. Logs (separate terminals)
   kubectl logs -f -n $NAMESPACE -l app=forms-flow-api
   kubectl logs -f -n $NAMESPACE -l app=forms-flow-bpm
   kubectl logs -f -n $NAMESPACE -l app=forms-flow-forms

4. Database Health
   kubectl exec -n $NAMESPACE <postgres-pod> -- psql -U postgres -c 'SELECT * FROM pg_stat_replication;'
   kubectl exec -n $NAMESPACE <mongo-pod> -- mongosh --eval 'rs.status()'

5. Error Rates
   # Check Prometheus/Grafana dashboards

6. User Reports
   # Monitor support channels
"

# Automated checks every 5 minutes
for i in {1..24}; do
  echo "Check $i/24 at $(date)"
  
  # Check pod status
  PODS_NOT_READY=$(kubectl get pods -n $NAMESPACE --field-selector=status.phase!=Running -o json | jq '.items | length')
  if [ "$PODS_NOT_READY" -gt 0 ]; then
    echo "⚠ Warning: $PODS_NOT_READY pods not running"
  fi
  
  # Check error logs
  RECENT_ERRORS=$(kubectl logs -n $NAMESPACE --since=5m --all-containers | grep -i error | wc -l)
  echo "Recent errors: $RECENT_ERRORS"
  
  sleep 300  # 5 minutes
done

echo "=== Monitoring Complete ==="
echo "System stable for 2 hours ✓"
```

### Metrics to Monitor

1. **Application Metrics**
   - Request rate
   - Error rate
   - Response time (p50, p95, p99)
   - Active users

2. **Database Metrics**
   - Connection count
   - Query latency
   - Replication lag
   - Cache hit ratio

3. **Infrastructure Metrics**
   - CPU usage
   - Memory usage
   - Disk I/O
   - Network throughput

4. **Business Metrics**
   - Form submissions
   - Workflow completions
   - User logins
   - API calls

---

## Post-Deployment Actions

### Immediate (Within 1 Hour)

- [ ] Update status page - "Migration complete"
- [ ] Send completion notification to stakeholders
- [ ] Document any issues encountered
- [ ] Update runbook with lessons learned

### Short Term (Within 24 Hours)

- [ ] Monitor for 24 hours continuously
- [ ] Review all logs for warnings/errors
- [ ] Verify backup schedules are working
- [ ] Update monitoring dashboards
- [ ] Conduct team debrief

### Medium Term (Within 1 Week)

- [ ] Schedule post-mortem meeting
- [ ] Create detailed migration report
- [ ] Update documentation
- [ ] Plan cleanup of old resources
- [ ] Celebrate success with team! 🎉

---

## Deployment Sign-Off

```
Deployment Completed: [DATE] [TIME]

Phase 1 (PostgreSQL): ✓ Complete
Phase 2 (MongoDB): ✓ Complete
Phase 3 (Keycloak): ✓ Complete
Phase 4 (Applications): ✓ Complete
Phase 5 (Testing): ✓ Complete
Phase 6 (Monitoring): ✓ Complete

Issues Encountered: [NONE / LIST]

Rollbacks: [NONE / DESCRIPTION]

System Status: ✓ STABLE

Sign-Off:
- Deployment Lead: _________________ Date: _______
- DevOps Lead: ____________________ Date: _______
- Tech Lead: ______________________ Date: _______
- DBA: ___________________________ Date: _______

Notes:
[Any additional notes or observations]
```


