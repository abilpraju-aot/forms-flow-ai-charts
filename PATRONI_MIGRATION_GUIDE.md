# PostgreSQL HA Migration Guide: Bitnami to Patroni

This guide explains the migration from Bitnami's PostgreSQL HA (using Repmgr) to a custom Patroni-based PostgreSQL HA cluster for the forms-flow-ai-charts project.

## Overview

This migration replaces the Bitnami `postgresql-ha` chart (which uses Repmgr for replication management) with a custom Patroni-based solution. Patroni provides superior high availability features including:

- **Automatic Failover**: Faster and more reliable failover mechanism
- **Distributed Consensus**: Uses etcd for distributed configuration and leader election
- **Better Monitoring**: REST API for health checks and cluster status
- **Cloud Native**: Designed specifically for Kubernetes and containerized environments
- **Active Development**: More actively maintained than Repmgr-based solutions

## Architecture

### Components

1. **PostgreSQL with Patroni**: 
   - 3 replicas (configurable)
   - PostgreSQL 16.3 with Patroni 3.3.2
   - Automatic leader election and failover

2. **etcd Cluster**:
   - 3 replicas for distributed consensus
   - Stores cluster state and configuration
   - Enables leader election

3. **Services**:
   - Master service: Read-write operations (automatic failover)
   - Replica service: Read-only operations (load balancing)
   - Headless service: StatefulSet DNS resolution

## Changes Made

### 1. New Patroni Chart

Created `charts/postgresql-patroni/` with the following structure:

```
postgresql-patroni/
├── Chart.yaml
├── values.yaml
├── README.md
└── templates/
    ├── _helpers.tpl
    ├── configmap.yaml
    ├── secret.yaml
    ├── serviceaccount.yaml
    ├── role.yaml
    ├── rolebinding.yaml
    ├── statefulset.yaml
    ├── service.yaml
    ├── poddisruptionbudget.yaml
    ├── etcd-statefulset.yaml
    └── etcd-service.yaml
```

### 2. Updated Chart Dependencies

**forms-flow-ai/Chart.yaml:**
```yaml
dependencies:
  - name: postgresql-patroni
    alias: postgresql-ha
    condition: postgresql-ha.enabled
    repository: file://../postgresql-patroni
    version: 1.0.0
```

**forms-flow-idm/Chart.yaml:**
```yaml
dependencies:
  - name: postgresql-patroni
    alias: postgresql-ha
    condition: postgresql-ha.enabled
    repository: file://../postgresql-patroni
    version: 1.0.0
```

### 3. Updated Values Configuration

Both `forms-flow-ai` and `forms-flow-idm` values files have been updated to use Patroni-specific configuration while maintaining backward compatibility with service names.

## Migration Steps

### Prerequisites

1. Kubernetes cluster (1.19+)
2. Helm 3.0+
3. Persistent Volume provisioner
4. Backup of existing data (if applicable)

### Step 1: Backup Existing Data

**IMPORTANT**: Before migration, backup your PostgreSQL databases:

```bash
# For each database, create a backup
kubectl exec -it <postgresql-pod> -- pg_dump -U postgres <database-name> > backup.sql
```

### Step 2: Update Helm Dependencies

Navigate to the chart directory and update dependencies:

```bash
cd charts/forms-flow-ai
helm dependency update

cd ../forms-flow-idm
helm dependency update
```

### Step 3: Deploy with Patroni

For a fresh installation:

```bash
# Install forms-flow-ai with Patroni
helm install forms-flow-ai ./charts/forms-flow-ai \
  --set postgresql-ha.enabled=true \
  --namespace <your-namespace>

# Install forms-flow-idm with Patroni
helm install forms-flow-idm ./charts/forms-flow-idm \
  --set postgresql-ha.enabled=true \
  --namespace <your-namespace>
```

For upgrading existing installation:

```bash
# WARNING: This will cause downtime. Ensure you have backups!

# 1. Scale down application pods
kubectl scale deployment <app-deployment> --replicas=0

# 2. Backup data (see above)

# 3. Uninstall old PostgreSQL HA
helm uninstall forms-flow-ai --namespace <your-namespace>

# 4. Delete old PVCs if needed
kubectl delete pvc -l app.kubernetes.io/instance=forms-flow-ai

# 5. Install with new Patroni-based chart
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace <your-namespace>

# 6. Restore data
kubectl exec -it <new-postgresql-pod> -- psql -U postgres <database-name> < backup.sql

# 7. Scale up application pods
kubectl scale deployment <app-deployment> --replicas=<desired-count>
```

### Step 4: Verify Installation

Check that all components are running:

```bash
# Check Patroni pods
kubectl get pods -l app.kubernetes.io/name=postgresql-patroni

# Check etcd pods
kubectl get pods -l app.kubernetes.io/component=etcd

# Check services
kubectl get svc -l app.kubernetes.io/name=postgresql-patroni

# Check cluster status via Patroni API
kubectl exec -it <patroni-pod> -- patronictl list
```

### Step 5: Test Failover

Test the automatic failover mechanism:

```bash
# Identify the current master
kubectl exec -it <patroni-pod-0> -- patronictl list

# Delete the master pod to trigger failover
kubectl delete pod <master-pod>

# Watch the failover happen
kubectl exec -it <patroni-pod-1> -- patronictl list

# Verify application connectivity is maintained
```

## Configuration Options

### Key Configuration Parameters

#### PostgreSQL Configuration

```yaml
postgresql-ha:
  postgresql:
    replicaCount: 3              # Number of PostgreSQL replicas
    database: "mydb"             # Database name
    username: postgres           # PostgreSQL username
    password: "changeme"         # PostgreSQL password
    postgresPassword: "changeme" # Postgres superuser password
```

#### Patroni Configuration

```yaml
postgresql-ha:
  patroni:
    scope: my-postgres-cluster   # Cluster scope name
    ttl: 30                       # Leader lock TTL (seconds)
    loopWait: 10                  # Loop wait time (seconds)
    retryTimeout: 10              # Retry timeout (seconds)
```

#### etcd Configuration

```yaml
postgresql-ha:
  etcd:
    enabled: true                 # Enable etcd deployment
    replicaCount: 3               # Number of etcd replicas
```

#### Persistence

```yaml
postgresql-ha:
  persistence:
    enabled: true
    storageClass: ""              # Storage class (default)
    size: 8Gi                     # PostgreSQL volume size
  
  etcdPersistence:
    enabled: true
    size: 1Gi                     # etcd volume size
```

## Service Names

The migration maintains backward compatibility with service names:

- **forms-flow-ai**: `forms-flow-ai-postgresql-ha-pgpool`
- **forms-flow-idm**: `forms-flow-idm-postgresql-pgpool`

Applications can continue to use these service names without changes.

## Monitoring and Maintenance

### Patroni REST API

Patroni exposes a REST API on port 8008:

```bash
# Health check
curl http://<pod-ip>:8008/health

# Cluster status
curl http://<pod-ip>:8008/cluster

# Master status
curl http://<pod-ip>:8008/master
```

### Using patronictl

```bash
# List cluster members
kubectl exec -it <patroni-pod> -- patronictl list

# Show cluster configuration
kubectl exec -it <patroni-pod> -- patronictl show-config

# Manual switchover
kubectl exec -it <patroni-pod> -- patronictl switchover

# Reload configuration
kubectl exec -it <patroni-pod> -- patronictl reload
```

### Check etcd Health

```bash
# Check etcd cluster health
kubectl exec -it <etcd-pod> -- etcdctl endpoint health

# List etcd members
kubectl exec -it <etcd-pod> -- etcdctl member list
```

## Troubleshooting

### Pods Not Starting

```bash
# Check pod logs
kubectl logs <patroni-pod> -f

# Check events
kubectl describe pod <patroni-pod>

# Check PVC status
kubectl get pvc
```

### Failover Not Working

```bash
# Check etcd connectivity
kubectl exec -it <patroni-pod> -- patronictl list

# Check Patroni logs
kubectl logs <patroni-pod> -c patroni

# Verify RBAC permissions
kubectl get role,rolebinding -l app.kubernetes.io/name=postgresql-patroni
```

### Connection Issues

```bash
# Test database connection
kubectl run psql-test --rm -it --restart=Never \
  --image=postgres:16.3 \
  --env="PGPASSWORD=postgres" \
  --command -- psql -h <service-name> -U postgres -d postgres

# Check service endpoints
kubectl get endpoints <service-name>
```

## Rollback Plan

If you need to rollback to Bitnami postgresql-ha:

1. Backup current data
2. Update Chart.yaml to use Bitnami chart
3. Update values.yaml with Bitnami-specific configuration
4. Run `helm dependency update`
5. Reinstall the chart
6. Restore data from backup

## Performance Considerations

### Resource Allocation

- **PostgreSQL Pods**: 250m CPU, 256Mi RAM (requests) / 1 CPU, 1Gi RAM (limits)
- **etcd Pods**: 100m CPU, 128Mi RAM (requests) / 500m CPU, 512Mi RAM (limits)

Adjust based on your workload requirements.

### Replication

- Patroni uses streaming replication by default
- Synchronous replication can be configured for zero data loss
- Asynchronous replication provides better performance

### Storage

- Use SSD-backed storage for better performance
- Ensure sufficient IOPS for your workload
- Consider separate storage classes for PostgreSQL and etcd

## Security Considerations

1. **Change Default Passwords**: Update all default passwords in production
2. **Enable TLS**: Configure TLS for PostgreSQL connections
3. **Network Policies**: Implement network policies to restrict access
4. **RBAC**: Review and adjust RBAC permissions as needed
5. **Secrets Management**: Use external secret management tools (e.g., Vault)

## Additional Resources

- [Patroni Documentation](https://patroni.readthedocs.io/)
- [PostgreSQL Documentation](https://www.postgresql.org/docs/)
- [etcd Documentation](https://etcd.io/docs/)
- [Medium Article Reference](https://medium.com/@murat.bilal/setting-up-a-postgresql-ha-cluster-0a4348fca444)

## Support

For issues or questions:
1. Check the troubleshooting section
2. Review Patroni and PostgreSQL logs
3. Consult the official Patroni documentation
4. Open an issue in the project repository

---

**Note**: This migration represents a significant architectural change. Test thoroughly in a non-production environment before deploying to production.

