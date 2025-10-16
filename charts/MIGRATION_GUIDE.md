# Migration Guide: Bitnami to Official Images

This guide provides step-by-step instructions for migrating from Bitnami chart dependencies to official container images.

## Overview

This migration removes all Bitnami dependencies and replaces them with official container images:

- **PostgreSQL**: `bitnami/postgresql-repmgr` → `postgres:17-alpine`
- **MongoDB**: `bitnami/mongodb` → `mongo:8.0`
- **Keycloak**: `bitnami/keycloak` → `quay.io/keycloak/keycloak:26.1.4`
- **Pgpool**: `bitnami/pgpool` → `pgpool/pgpool:4.6`

## Benefits

- **No vendor lock-in**: Uses official images from upstream projects
- **Better long-term support**: Direct support from official projects
- **Cost savings**: No dependency on commercial Bitnami services
- **Flexibility**: Easier customization and configuration
- **Performance**: Optimized official images

## Prerequisites

### Before Migration

1. **Backup all databases**:
   ```bash
   # PostgreSQL backup
   kubectl exec -it <postgresql-pod> -- pg_dumpall -U postgres > backup-postgres.sql
   
   # MongoDB backup
   kubectl exec -it <mongodb-pod> -- mongodump --out=/backup --username=root --password=<password>
   kubectl cp <mongodb-pod>:/backup ./mongodb-backup
   ```

2. **Document current configuration**:
   ```bash
   helm get values <release-name> > current-values.yaml
   ```

3. **Test in development environment first**

4. **Schedule maintenance window for production**

## Migration Strategies

### Strategy 1: Fresh Installation (Recommended)

Best for: New deployments or when you can afford downtime

1. **Export data from existing deployment**
2. **Uninstall old chart**
3. **Install new chart with official images**
4. **Import data**

### Strategy 2: In-Place Upgrade

Best for: Minimal downtime requirements

1. **Scale down applications**
2. **Backup databases**
3. **Update Helm chart**
4. **Upgrade release**
5. **Verify and scale up**

## Step-by-Step Migration

### Step 1: Preparation

```bash
# Set variables
NAMESPACE="your-namespace"
RELEASE_NAME="your-release"

# Backup current values
helm get values $RELEASE_NAME -n $NAMESPACE > backup-values.yaml

# Backup databases (see Prerequisites)
```

### Step 2: Fresh Installation Migration

#### 2.1 Export Data

```bash
# PostgreSQL
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=postgresql -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  pg_dumpall -U postgres > backup-postgres-$(date +%Y%m%d-%H%M%S).sql

# MongoDB
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=mongodb -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  mongodump --out=/backup --username=root --password=changeme --authenticationDatabase=admin
```

#### 2.2 Uninstall Old Chart

```bash
# Uninstall release but keep PVCs
helm uninstall $RELEASE_NAME -n $NAMESPACE --keep-history

# Optional: Delete PVCs if you want fresh storage
kubectl delete pvc -n $NAMESPACE -l release=$RELEASE_NAME
```

#### 2.3 Install New Chart

Choose your deployment mode:

**Single Instance (Development)**:
```bash
helm install $RELEASE_NAME ./charts/forms-flow-ai \
  -n $NAMESPACE \
  -f charts/examples/values-single-instance.yaml \
  --set Domain=your-domain.com
```

**High Availability (Production)**:
```bash
helm install $RELEASE_NAME ./charts/forms-flow-ai \
  -n $NAMESPACE \
  -f charts/examples/values-ha-with-ssl.yaml \
  --set Domain=your-domain.com
```

#### 2.4 Import Data

```bash
# Wait for pods to be ready
kubectl wait --for=condition=ready pod -n $NAMESPACE -l app.kubernetes.io/component=postgresql --timeout=300s

# PostgreSQL
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=postgresql -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  psql -U postgres < backup-postgres-*.sql

# MongoDB
kubectl cp ./mongodb-backup $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=mongodb -o jsonpath="{.items[0].metadata.name}"):/backup -n $NAMESPACE
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=mongodb -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  mongorestore /backup --username=root --password=changeme --authenticationDatabase=admin
```

### Step 3: Verification

#### 3.1 Check Pods

```bash
kubectl get pods -n $NAMESPACE
# All pods should be in Running state
```

#### 3.2 Verify Database Connectivity

```bash
# PostgreSQL
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=postgresql -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  psql -U postgres -c "SELECT version();"

# MongoDB
kubectl exec -it $(kubectl get pod -n $NAMESPACE -l app.kubernetes.io/component=mongodb -o jsonpath="{.items[0].metadata.name}") -n $NAMESPACE -- \
  mongosh --eval "db.version()" --username=root --password=changeme --authenticationDatabase=admin
```

#### 3.3 Test Application Functionality

- Access Keycloak admin console
- Test form submissions
- Verify data integrity
- Check workflows

### Step 4: Post-Migration Cleanup

```bash
# Remove old PVCs if they still exist
kubectl get pvc -n $NAMESPACE | grep bitnami
kubectl delete pvc <old-pvc-names> -n $NAMESPACE

# Remove old secrets if needed
kubectl get secrets -n $NAMESPACE | grep bitnami
```

## Configuration Changes

### PostgreSQL

**Before (Bitnami)**:
```yaml
postgresql-ha:
  postgresql:
    image:
      repository: bitnami/postgresql-repmgr
      tag: 17.4.0-debian-12-r14
```

**After (Official)**:
```yaml
postgresql-ha:
  postgresql:
    image:
      repository: postgres
      tag: 17-alpine
```

### MongoDB

**Before (Bitnami)**:
```yaml
mongodb:
  image:
    repository: bitnami/mongodb
    tag: 8.0.6-debian-12-r1
```

**After (Official)**:
```yaml
mongodb:
  image:
    repository: mongo
    tag: "8.0"
```

### Keycloak

**Before (Bitnami)**:
```yaml
keycloak:
  image:
    repository: bitnami/keycloak
    tag: 26.1.4-debian-12-r2
```

**After (Official)**:
```yaml
keycloak:
  image:
    registry: quay.io
    repository: keycloak/keycloak
    tag: "26.1.4"
```

## Architecture Modes

### Single Instance

- 1 replica for each component
- No replication or clustering
- Suitable for development/testing
- Lower resource requirements

```yaml
postgresql-ha:
  architecture: standalone
  postgresql:
    replicaCount: 1
  pgpool:
    enabled: false

mongodb:
  architecture: standalone
  replicaCount: 1
  ssl:
    enabled: false

keycloak:
  replicas: 1
  architecture: standalone
  cache:
    enabled: false
```

### High Availability

- Multiple replicas with replication
- Connection pooling with Pgpool
- MongoDB replica sets with SSL
- Keycloak clustering
- Suitable for production

```yaml
postgresql-ha:
  architecture: replicaset
  postgresql:
    replicaCount: 3
  pgpool:
    enabled: true

mongodb:
  architecture: replicaset
  replicaCount: 3
  ssl:
    enabled: true
    mode: requireSSL
    autoGenerated: true

keycloak:
  replicas: 3
  architecture: clustered
  cache:
    enabled: true
```

## MongoDB SSL Configuration

### Auto-Generated Certificates

```yaml
mongodb:
  ssl:
    enabled: true
    mode: requireSSL
    autoGenerated: true
```

### Custom Certificates

1. Create secret with certificates:
```bash
kubectl create secret generic mongodb-certs \
  --from-file=mongodb.pem=/path/to/cert.pem \
  --from-file=ca.pem=/path/to/ca.pem \
  -n $NAMESPACE
```

2. Reference in values:
```yaml
mongodb:
  ssl:
    enabled: true
    mode: requireSSL
    autoGenerated: false
    certificatesSecret: mongodb-certs
    CASecret: mongodb-certs
```

## Troubleshooting

### Pod Not Starting

```bash
kubectl describe pod <pod-name> -n $NAMESPACE
kubectl logs <pod-name> -n $NAMESPACE
```

### Database Connection Issues

```bash
# Check service endpoints
kubectl get endpoints -n $NAMESPACE

# Test connectivity
kubectl run test-pod --image=busybox -n $NAMESPACE --rm -it -- /bin/sh
# Inside pod:
nc -zv <service-name> <port>
```

### PostgreSQL Replication Issues

```bash
# Check replication status
kubectl exec -it <postgres-pod> -n $NAMESPACE -- \
  psql -U postgres -c "SELECT * FROM pg_stat_replication;"
```

### MongoDB Replica Set Issues

```bash
# Check replica set status
kubectl exec -it <mongodb-pod> -n $NAMESPACE -- \
  mongosh --eval "rs.status()" --username=root --password=changeme --authenticationDatabase=admin
```

### Keycloak Database Issues

```bash
# Check Keycloak logs
kubectl logs <keycloak-pod> -n $NAMESPACE

# Verify database connectivity
kubectl exec -it <keycloak-pod> -n $NAMESPACE -- \
  /opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080/auth \
  --realm master \
  --user admin \
  --password admin
```

## Rollback Procedure

If migration fails:

1. **Keep backups safe**
2. **Uninstall new release**:
   ```bash
   helm uninstall $RELEASE_NAME -n $NAMESPACE
   ```

3. **Reinstall old Bitnami version**:
   ```bash
   helm install $RELEASE_NAME <old-chart-location> \
     -n $NAMESPACE \
     -f backup-values.yaml
   ```

4. **Restore data from backups**

## Performance Tuning

### PostgreSQL

```yaml
postgresql-ha:
  postgresql:
    resources:
      limits:
        cpu: 2000m
        memory: 4Gi
      requests:
        cpu: 1000m
        memory: 2Gi
  pgpool:
    resources:
      limits:
        cpu: 500m
        memory: 1Gi
```

### MongoDB

```yaml
mongodb:
  resources:
    limits:
      cpu: 2000m
      memory: 4Gi
    requests:
      cpu: 1000m
      memory: 2Gi
```

### Keycloak

```yaml
keycloak:
  resources:
    limits:
      cpu: 1000m
      memory: 3Gi
    requests:
      cpu: 500m
      memory: 2Gi
```

## Support and Resources

- Official PostgreSQL Documentation: https://www.postgresql.org/docs/
- Official MongoDB Documentation: https://docs.mongodb.com/
- Official Keycloak Documentation: https://www.keycloak.org/documentation
- Pgpool Documentation: https://www.pgpool.net/docs/latest/en/html/

## Validation Checklist

After migration, verify:

- [ ] All pods are running
- [ ] Databases are accessible
- [ ] Data integrity verified
- [ ] Application functionality tested
- [ ] Backups working
- [ ] Monitoring alerts configured
- [ ] Performance acceptable
- [ ] SSL/TLS working (if enabled)
- [ ] High availability tested (if HA mode)
- [ ] Documentation updated

## Next Steps

1. Monitor application for 48 hours
2. Update runbooks and documentation
3. Train team on new architecture
4. Schedule regular testing of backup/restore procedures
5. Plan for future upgrades

