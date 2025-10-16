# Bitnami Migration Testing Guide

## Overview

This document outlines comprehensive testing procedures for validating the migration from Bitnami images to official/community alternatives.

## Test Environments

1. **Development:** Initial testing and validation
2. **Staging:** Pre-production testing (mirrors production)
3. **Production:** Final deployment with careful monitoring

## Testing Phases

### Phase 1: Component Testing (Dev Environment)
### Phase 2: Integration Testing (Dev Environment)
### Phase 3: Staging Validation
### Phase 4: Production Smoke Tests

---

## Phase 1: Component Testing

### 1.1 PostgreSQL CloudNativePG Testing

#### Test 1.1.1: Cluster Initialization
**Objective:** Verify PostgreSQL cluster starts correctly

```bash
#!/bin/bash
NAMESPACE="dev"
CLUSTER_NAME="forms-flow-ai-postgresql"

echo "Testing PostgreSQL Cluster Initialization..."

# Check cluster status
kubectl wait --for=condition=Ready cluster/$CLUSTER_NAME -n $NAMESPACE --timeout=10m

if [ $? -eq 0 ]; then
  echo "✓ Cluster is ready"
else
  echo "✗ Cluster failed to initialize"
  exit 1
fi

# Check all instances running
EXPECTED_INSTANCES=3
RUNNING_INSTANCES=$(kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME --field-selector=status.phase=Running -o json | jq '.items | length')

if [ "$RUNNING_INSTANCES" -eq "$EXPECTED_INSTANCES" ]; then
  echo "✓ All $EXPECTED_INSTANCES instances running"
else
  echo "✗ Only $RUNNING_INSTANCES of $EXPECTED_INSTANCES instances running"
  exit 1
fi
```

**Expected Result:** Cluster status Ready, all 3 instances running

#### Test 1.1.2: Database Creation
**Objective:** Verify all databases were created

```bash
PRIMARY_POD=$(kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME,role=primary -o jsonpath='{.items[0].metadata.name}')

echo "Testing Database Creation..."

DATABASES=("forms-flow-ai" "forms-flow-admin" "forms-flow-analytics" "forms-flow-api" "forms-flow-bpm")

for DB in "${DATABASES[@]}"; do
  RESULT=$(kubectl exec -n $NAMESPACE $PRIMARY_POD -- psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$DB'")
  
  if [ "$RESULT" == "1" ]; then
    echo "✓ Database $DB exists"
  else
    echo "✗ Database $DB missing"
    exit 1
  fi
done
```

**Expected Result:** All 5 databases exist

#### Test 1.1.3: High Availability
**Objective:** Test automatic failover

```bash
echo "Testing PostgreSQL HA Failover..."

# Get current primary
CURRENT_PRIMARY=$(kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME,role=primary -o jsonpath='{.items[0].metadata.name}')
echo "Current primary: $CURRENT_PRIMARY"

# Delete primary to trigger failover
kubectl delete pod $CURRENT_PRIMARY -n $NAMESPACE

# Wait for new primary election
sleep 30

# Check for new primary
NEW_PRIMARY=$(kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME,role=primary -o jsonpath='{.items[0].metadata.name}')

if [ "$NEW_PRIMARY" != "$CURRENT_PRIMARY" ] && [ -n "$NEW_PRIMARY" ]; then
  echo "✓ Failover successful. New primary: $NEW_PRIMARY"
else
  echo "✗ Failover failed"
  exit 1
fi

# Test connectivity to new primary
kubectl exec -n $NAMESPACE $NEW_PRIMARY -- psql -U postgres -c "SELECT 1" > /dev/null 2>&1

if [ $? -eq 0 ]; then
  echo "✓ New primary accepting connections"
else
  echo "✗ New primary not accepting connections"
  exit 1
fi
```

**Expected Result:** Automatic failover within 60 seconds, new primary elected

#### Test 1.1.4: Connection Pooling
**Objective:** Verify PgBouncer pooler functionality

```bash
echo "Testing Connection Pooler..."

POOLER_SVC="forms-flow-ai-postgresql-pooler-rw"

# Test connection through pooler
kubectl run psql-pooler-test --rm -it --restart=Never --image=postgres:17 -- \
  psql -h $POOLER_SVC.$NAMESPACE.svc.cluster.local -U postgres -d forms-flow-api -c "SELECT version();"

if [ $? -eq 0 ]; then
  echo "✓ Pooler connections working"
else
  echo "✗ Pooler connection failed"
  exit 1
fi
```

**Expected Result:** Successful connection through pooler

#### Test 1.1.5: Backup & Restore
**Objective:** Verify backup functionality (if enabled)

```bash
echo "Testing PostgreSQL Backup..."

# Trigger on-demand backup
kubectl cnpg backup $CLUSTER_NAME -n $NAMESPACE

# Wait for backup to complete
sleep 60

# Check backup status
BACKUP_STATUS=$(kubectl get backups -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1].status.phase}')

if [ "$BACKUP_STATUS" == "completed" ]; then
  echo "✓ Backup completed successfully"
else
  echo "✗ Backup failed with status: $BACKUP_STATUS"
  exit 1
fi
```

**Expected Result:** Backup completes successfully

---

### 1.2 MongoDB Community Testing

#### Test 1.2.1: Replica Set Initialization
**Objective:** Verify MongoDB replica set formation

```bash
MONGO_RESOURCE="forms-flow-ai-mongodb"

echo "Testing MongoDB Replica Set..."

# Check MongoDBCommunity resource status
kubectl wait --for=condition=Ready mongodbcommunity/$MONGO_RESOURCE -n $NAMESPACE --timeout=10m

if [ $? -eq 0 ]; then
  echo "✓ MongoDB resource is ready"
else
  echo "✗ MongoDB resource failed to initialize"
  exit 1
fi

# Get MongoDB pod
MONGO_POD=$(kubectl get pods -n $NAMESPACE -l app=${MONGO_RESOURCE}-svc -o jsonpath='{.items[0].metadata.name}')

# Check replica set status
RS_STATUS=$(kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "rs.status().ok")

if [ "$RS_STATUS" == "1" ]; then
  echo "✓ Replica set is healthy"
else
  echo "✗ Replica set is unhealthy"
  exit 1
fi

# Check all members are in PRIMARY or SECONDARY state
MEMBER_STATES=$(kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "rs.status().members.map(m => m.stateStr)")

echo "Member states: $MEMBER_STATES"
```

**Expected Result:** Replica set healthy, 1 PRIMARY and 2 SECONDARY members

#### Test 1.2.2: Authentication
**Objective:** Verify authentication works

```bash
echo "Testing MongoDB Authentication..."

# Test with correct credentials
kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "db.serverStatus().ok"

if [ $? -eq 0 ]; then
  echo "✓ Authentication successful"
else
  echo "✗ Authentication failed"
  exit 1
fi

# Test with wrong credentials (should fail)
kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password wrongpassword --authenticationDatabase admin --quiet --eval "db.serverStatus().ok" 2>&1 | grep -q "Authentication failed"

if [ $? -eq 0 ]; then
  echo "✓ Authentication properly rejects invalid credentials"
else
  echo "✗ Authentication security issue"
  exit 1
fi
```

**Expected Result:** Valid credentials accepted, invalid rejected

#### Test 1.2.3: Data Persistence
**Objective:** Verify data survives pod restart

```bash
echo "Testing MongoDB Data Persistence..."

# Insert test data
TEST_COLLECTION="test_persistence_$(date +%s)"
kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "use formsflow; db.${TEST_COLLECTION}.insertOne({test: 'data', timestamp: new Date()})"

# Get data before restart
BEFORE=$(kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "use formsflow; db.${TEST_COLLECTION}.countDocuments()")

echo "Documents before restart: $BEFORE"

# Restart pod
kubectl delete pod $MONGO_POD -n $NAMESPACE
sleep 60

# Wait for pod to be ready
kubectl wait --for=condition=Ready pod -l app=${MONGO_RESOURCE}-svc -n $NAMESPACE --timeout=5m

# Get new pod name
MONGO_POD=$(kubectl get pods -n $NAMESPACE -l app=${MONGO_RESOURCE}-svc -o jsonpath='{.items[0].metadata.name}')

# Check data after restart
AFTER=$(kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "use formsflow; db.${TEST_COLLECTION}.countDocuments()")

echo "Documents after restart: $AFTER"

if [ "$BEFORE" == "$AFTER" ]; then
  echo "✓ Data persisted across restart"
else
  echo "✗ Data loss detected"
  exit 1
fi

# Cleanup
kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "use formsflow; db.${TEST_COLLECTION}.drop()"
```

**Expected Result:** Data persists after pod restart

---

### 1.3 Keycloak Official Image Testing

#### Test 1.3.1: Pod Startup
**Objective:** Verify Keycloak starts successfully

```bash
KC_DEPLOYMENT="forms-flow-idm-keycloak"

echo "Testing Keycloak Startup..."

# Wait for deployment
kubectl wait --for=condition=Available deployment/$KC_DEPLOYMENT -n $NAMESPACE --timeout=10m

if [ $? -eq 0 ]; then
  echo "✓ Keycloak deployment available"
else
  echo "✗ Keycloak deployment failed"
  exit 1
fi

# Get pod
KC_POD=$(kubectl get pods -n $NAMESPACE -l app.kubernetes.io/component=keycloak -o jsonpath='{.items[0].metadata.name}')

# Check logs for successful startup
kubectl logs -n $NAMESPACE $KC_POD | grep -q "Keycloak.*started"

if [ $? -eq 0 ]; then
  echo "✓ Keycloak started successfully"
else
  echo "✗ Keycloak startup issues detected"
  exit 1
fi
```

**Expected Result:** Deployment available, Keycloak started

#### Test 1.3.2: Themes Loading
**Objective:** Verify custom themes are loaded

```bash
echo "Testing Custom Themes..."

# Check theme directory
THEMES=$(kubectl exec -n $NAMESPACE $KC_POD -- ls /opt/keycloak/themes)

if echo "$THEMES" | grep -q "formsflow"; then
  echo "✓ Custom themes present"
else
  echo "✗ Custom themes missing"
  exit 1
fi
```

**Expected Result:** Custom themes directory exists

#### Test 1.3.3: Realm Import
**Objective:** Verify realm was imported

```bash
echo "Testing Realm Import..."

# Get admin token
TOKEN=$(kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 \
  --realm master \
  --user admin \
  --password changeme 2>&1 | grep -o '/tmp/.*')

# List realms
REALMS=$(kubectl exec -n $NAMESPACE $KC_POD -- \
  /opt/keycloak/bin/kcadm.sh get realms --config $TOKEN)

if echo "$REALMS" | grep -q "forms-flow-ai"; then
  echo "✓ Realm imported successfully"
else
  echo "✗ Realm not found"
  exit 1
fi
```

**Expected Result:** forms-flow-ai realm exists

#### Test 1.3.4: Authentication Flow
**Objective:** Test SSO authentication

```bash
echo "Testing Authentication Flow..."

KC_URL="http://localhost:8080"
REALM="forms-flow-ai"
CLIENT_ID="forms-flow-web"

# Port forward
kubectl port-forward -n $NAMESPACE svc/forms-flow-idm-keycloak 8080:8080 &
PF_PID=$!
sleep 5

# Get token
TOKEN_RESPONSE=$(curl -s -X POST "$KC_URL/auth/realms/$REALM/protocol/openid-connect/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "username=admin" \
  -d "password=changeme" \
  -d "grant_type=password" \
  -d "client_id=$CLIENT_ID")

# Kill port forward
kill $PF_PID

ACCESS_TOKEN=$(echo $TOKEN_RESPONSE | jq -r '.access_token')

if [ "$ACCESS_TOKEN" != "null" ] && [ -n "$ACCESS_TOKEN" ]; then
  echo "✓ Authentication successful"
else
  echo "✗ Authentication failed"
  echo "Response: $TOKEN_RESPONSE"
  exit 1
fi
```

**Expected Result:** Valid access token received

---

## Phase 2: Integration Testing

### 2.1 Application Connectivity Tests

#### Test 2.1.1: Forms-Flow-API to PostgreSQL
```bash
echo "Testing forms-flow-api database connectivity..."

API_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-api -o jsonpath='{.items[0].metadata.name}')

# Check logs for successful database connection
kubectl logs -n $NAMESPACE $API_POD | grep -q "Database.*connected"

if [ $? -eq 0 ]; then
  echo "✓ API connected to PostgreSQL"
else
  echo "✗ API failed to connect to PostgreSQL"
  exit 1
fi
```

#### Test 2.1.2: Forms-Flow-Forms to MongoDB
```bash
echo "Testing forms-flow-forms MongoDB connectivity..."

FORMS_POD=$(kubectl get pods -n $NAMESPACE -l app=forms-flow-forms -o jsonpath='{.items[0].metadata.name}')

# Check logs
kubectl logs -n $NAMESPACE $FORMS_POD | grep -q "MongoDB.*connected"

if [ $? -eq 0 ]; then
  echo "✓ Forms service connected to MongoDB"
else
  echo "✗ Forms service failed to connect to MongoDB"
  exit 1
fi
```

#### Test 2.1.3: All Services to Keycloak
```bash
echo "Testing services Keycloak integration..."

# Test each service can reach Keycloak
SERVICES=("forms-flow-api" "forms-flow-bpm" "forms-flow-web")

for SVC in "${SERVICES[@]}"; do
  POD=$(kubectl get pods -n $NAMESPACE -l app=$SVC -o jsonpath='{.items[0].metadata.name}')
  
  kubectl logs -n $NAMESPACE $POD | grep -q "Keycloak.*initialized"
  
  if [ $? -eq 0 ]; then
    echo "✓ $SVC connected to Keycloak"
  else
    echo "⚠ $SVC Keycloak connection unclear (check manually)"
  fi
done
```

### 2.2 End-to-End Functional Tests

#### Test 2.2.1: Form Submission
```bash
echo "Testing form submission workflow..."

# This test should be done manually or with automated UI tests
# 1. Login to forms-flow-web
# 2. Create a new form
# 3. Submit the form
# 4. Verify submission in database
# 5. Verify workflow triggered in BPM

# Manual validation checklist:
cat << EOF
Manual E2E Test Checklist:
□ User can login via Keycloak
□ User can access form designer
□ User can create and save a form
□ User can submit a form
□ Form data is saved to MongoDB
□ Workflow is triggered in Camunda
□ Task appears in task list
□ User can complete task
□ Data is queryable in analytics
EOF
```

### 2.3 Performance Tests

#### Test 2.3.1: PostgreSQL Query Performance
```bash
echo "Testing PostgreSQL query performance..."

PRIMARY_POD=$(kubectl get pods -n $NAMESPACE -l cnpg.io/cluster=$CLUSTER_NAME,role=primary -o jsonpath='{.items[0].metadata.name}')

# Run benchmark queries
START=$(date +%s)
kubectl exec -n $NAMESPACE $PRIMARY_POD -- psql -U postgres -d forms-flow-api -c "SELECT COUNT(*) FROM application;"
END=$(date +%s)

DURATION=$((END - START))

echo "Query completed in ${DURATION}s"

if [ $DURATION -lt 5 ]; then
  echo "✓ Query performance acceptable"
else
  echo "⚠ Query performance degraded (review)"
fi
```

#### Test 2.3.2: MongoDB Query Performance
```bash
echo "Testing MongoDB query performance..."

START=$(date +%s)
kubectl exec -n $NAMESPACE $MONGO_POD -- mongosh --username mongodb --password changeme --authenticationDatabase admin --quiet --eval "use formsflow; db.form.countDocuments()"
END=$(date +%s)

DURATION=$((END - START))

echo "Query completed in ${DURATION}s"

if [ $DURATION -lt 5 ]; then
  echo "✓ Query performance acceptable"
else
  echo "⚠ Query performance degraded (review)"
fi
```

---

## Phase 3: Staging Validation

### Pre-Production Checklist

```bash
# Staging environment should mirror production
# Run all Phase 1 and Phase 2 tests in staging

echo "Staging Validation Checklist:"
cat << EOF
□ All component tests pass
□ All integration tests pass
□ Performance tests meet benchmarks
□ Backup and restore tested
□ Monitoring dashboards configured
□ Alerts configured and tested
□ Documentation reviewed
□ Runbooks updated
□ Team trained on new architecture
□ Rollback procedure tested
□ 48-hour stability monitoring complete
EOF
```

---

## Phase 4: Production Smoke Tests

### Post-Migration Validation

```bash
#!/bin/bash
# production-smoke-tests.sh

NAMESPACE="production"

echo "=== Production Smoke Tests ==="
echo "Starting at: $(date)"

# Test 1: All pods running
echo "Test 1: Checking pod status..."
EXPECTED_PODS=20  # Adjust based on your deployment
RUNNING_PODS=$(kubectl get pods -n $NAMESPACE --field-selector=status.phase=Running -o json | jq '.items | length')

if [ $RUNNING_PODS -ge $EXPECTED_PODS ]; then
  echo "✓ All pods running ($RUNNING_PODS/$EXPECTED_PODS)"
else
  echo "✗ Only $RUNNING_PODS of $EXPECTED_PODS pods running"
fi

# Test 2: Database connectivity
echo "Test 2: Testing database connectivity..."
# (Use connection pooler test from above)

# Test 3: Web UI accessible
echo "Test 3: Testing web UI..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" https://your-production-url.com)

if [ "$HTTP_CODE" == "200" ]; then
  echo "✓ Web UI accessible"
else
  echo "✗ Web UI returned HTTP $HTTP_CODE"
fi

# Test 4: SSO authentication
echo "Test 4: Testing Keycloak SSO..."
# (Port forward not recommended in production - use ingress)

# Test 5: Check critical metrics
echo "Test 5: Checking metrics..."
# Query Prometheus for error rates, latency, etc.

echo "=== Smoke Tests Complete at: $(date) ==="
```

---

## Test Result Documentation

### Test Execution Template

```markdown
# Migration Test Results

**Environment:** [Dev/Staging/Production]
**Date:** [YYYY-MM-DD]
**Tester:** [Name]

## Component Tests

| Test ID | Component | Test Name | Status | Notes |
|---------|-----------|-----------|--------|-------|
| 1.1.1 | PostgreSQL | Cluster Init | ✓ PASS | |
| 1.1.2 | PostgreSQL | Database Creation | ✓ PASS | |
| 1.1.3 | PostgreSQL | HA Failover | ✓ PASS | Failover in 45s |
| 1.1.4 | PostgreSQL | Connection Pool | ✓ PASS | |
| 1.1.5 | PostgreSQL | Backup | ✓ PASS | |
| 1.2.1 | MongoDB | Replica Set | ✓ PASS | |
| 1.2.2 | MongoDB | Authentication | ✓ PASS | |
| 1.2.3 | MongoDB | Data Persistence | ✓ PASS | |
| 1.3.1 | Keycloak | Startup | ✓ PASS | |
| 1.3.2 | Keycloak | Themes | ✓ PASS | |
| 1.3.3 | Keycloak | Realm Import | ✓ PASS | |
| 1.3.4 | Keycloak | Auth Flow | ✓ PASS | |

## Integration Tests

| Test ID | Test Name | Status | Notes |
|---------|-----------|--------|-------|
| 2.1.1 | API-PostgreSQL | ✓ PASS | |
| 2.1.2 | Forms-MongoDB | ✓ PASS | |
| 2.1.3 | Services-Keycloak | ✓ PASS | |

## Performance Tests

| Metric | Before | After | Change | Status |
|--------|--------|-------|--------|--------|
| PG Query Latency | 150ms | 140ms | -6.7% | ✓ IMPROVED |
| Mongo Query Latency | 80ms | 85ms | +6.3% | ✓ ACCEPTABLE |
| Login Time | 2.1s | 2.0s | -4.8% | ✓ IMPROVED |

## Issues Found

1. [Issue description]
   - Severity: [Critical/High/Medium/Low]
   - Resolution: [Description]
   - Status: [Open/Resolved]

## Recommendation

☐ Proceed to next phase
☐ Requires fixes before proceeding
☐ Rollback recommended

**Approvals:**
- DevOps Lead: ______________
- Tech Lead: ______________
- QA Lead: ______________
```

---

## Continuous Monitoring

### Post-Migration Monitoring (First 7 Days)

```bash
# Monitor key metrics
# Run these queries daily for the first week

# PostgreSQL
kubectl top pods -n $NAMESPACE -l cnpg.io/cluster=forms-flow-ai-postgresql

# MongoDB
kubectl top pods -n $NAMESPACE -l app=forms-flow-ai-mongodb-svc

# Keycloak
kubectl top pods -n $NAMESPACE -l app.kubernetes.io/component=keycloak

# Error rates
kubectl logs -n $NAMESPACE --since=1h --all-containers | grep -i error | wc -l
```

### Metrics to Monitor

1. **Resource Usage**
   - CPU utilization
   - Memory usage
   - Disk I/O
   - Network throughput

2. **Database Performance**
   - Query latency (p50, p95, p99)
   - Connection pool utilization
   - Replication lag

3. **Application Metrics**
   - Request latency
   - Error rates
   - Success rates
   - Active users

4. **Availability**
   - Pod restarts
   - Failed health checks
   - Service downtime

---

## Sign-Off

```
Testing Phase Completed: [Date]

✓ All component tests passed
✓ All integration tests passed
✓ Performance benchmarks met
✓ 48-hour stability validated

Approved for Production Deployment:

DevOps Lead: _________________ Date: _______
Tech Lead: ___________________ Date: _______
QA Lead: _____________________ Date: _______
Product Owner: _______________ Date: _______
```


