# Migration Guide: From Bitnami PostgreSQL-HA to Custom PostgreSQL HA

## Overview

This guide helps you migrate from Bitnami's PostgreSQL-HA chart to our new custom PostgreSQL HA solution. The new solution provides the same high availability features without Bitnami dependencies.

## Key Differences

### 1. Architecture

| Feature | Bitnami PostgreSQL-HA | Custom PostgreSQL HA |
|---------|----------------------|---------------------|
| Replication | Repmgr | Native PostgreSQL Streaming Replication |
| Load Balancer | Pgpool-II | HAProxy |
| Base Image | bitnami/postgresql-repmgr | Official postgres:17.2-alpine |
| Init System | Bitnami scripts | Custom initialization scripts |

### 2. Service Names

The new chart provides backward-compatible service names:

- **Primary Service**: `forms-flow-ai-postgresql-ha-pgpool` (compatibility alias)
- **New Primary Service**: `postgresql-ha-haproxy`
- **Read-Only Service**: `postgresql-ha-read`

## Pre-Migration Steps

### 1. Backup Your Data

```bash
# Get the primary pod name
PRIMARY_POD=$(kubectl get pods -l postgresql-role=primary -o jsonpath='{.items[0].metadata.name}')

# Create backups of all databases
kubectl exec -it $PRIMARY_POD -- pg_dumpall -U postgres > backup_all_databases.sql

# Or backup individual databases
kubectl exec -it $PRIMARY_POD -- pg_dump -U postgres forms-flow-admin > backup_forms_flow_admin.sql
kubectl exec -it $PRIMARY_POD -- pg_dump -U postgres forms-flow-analytics > backup_forms_flow_analytics.sql
kubectl exec -it $PRIMARY_POD -- pg_dump -U postgres forms-flow-api > backup_forms_flow_api.sql
kubectl exec -it $PRIMARY_POD -- pg_dump -U postgres forms-flow-bpm > backup_forms_flow_bpm.sql
```

### 2. Document Current Configuration

```bash
# Export current values
helm get values forms-flow-ai > old-values.yaml

# Get current persistent volume claims
kubectl get pvc -l app.kubernetes.io/name=postgresql-ha
```

## Migration Steps

### Step 1: Update Chart Dependencies

Update your `charts/forms-flow-ai/Chart.yaml`:

```yaml
dependencies:
  - name: postgresql-ha
    condition: postgresql-ha.enabled 
    repository: "file://../postgresql-ha"  # Use local chart
    version: 1.0.0
```

### Step 2: Update Values Configuration

Update your `values.yaml` or create a new values file:

```yaml
postgresql-ha:
  enabled: true
  
  # Match your current replica count
  replicaCount: 3
  
  # Use official PostgreSQL image
  image:
    repository: postgres
    tag: "17.2-alpine"
    pullSecrets:
      - forms-flow-auth  # Your existing pull secret
  
  postgresql:
    # Use your existing passwords
    database: "forms-flow-ai"
    username: "postgres"
    password: "postgres"  # YOUR EXISTING PASSWORD
    postgresPassword: "changeme"  # YOUR EXISTING POSTGRES PASSWORD
    
    # Custom databases will be created automatically
    customDatabases:
      - name: "forms-flow-admin"
        owner: "postgres"
      - name: "forms-flow-analytics"
        owner: "postgres"
      - name: "forms-flow-api"
        owner: "postgres"
      - name: "forms-flow-bpm"
        owner: "postgres"
  
  # Match your existing persistence settings
  persistence:
    enabled: true
    storageClass: ""  # Your storage class
    size: 8Gi  # Match your existing size
```

### Step 3: Deploy the New Chart

```bash
# Update dependencies
helm dependency update ./charts/forms-flow-ai

# Dry run to verify
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --dry-run --debug

# Perform the upgrade
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --wait --timeout 10m
```

### Step 4: Verify the Deployment

```bash
# Check pods are running
kubectl get pods -l app.kubernetes.io/name=postgresql-ha

# Verify primary is ready
kubectl exec -it postgresql-ha-primary-0 -- pg_isready -U postgres

# Check replication status
kubectl exec -it postgresql-ha-primary-0 -- psql -U postgres -c "SELECT * FROM pg_stat_replication;"

# Verify databases exist
kubectl exec -it postgresql-ha-primary-0 -- psql -U postgres -c "\l"
```

### Step 5: Restore Data (If Needed)

If databases weren't migrated automatically:

```bash
# Restore all databases
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres < backup_all_databases.sql

# Or restore individual databases
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres forms-flow-admin < backup_forms_flow_admin.sql
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres forms-flow-analytics < backup_forms_flow_analytics.sql
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres forms-flow-api < backup_forms_flow_api.sql
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres forms-flow-bpm < backup_forms_flow_bpm.sql
```

## Post-Migration Steps

### 1. Test Application Connectivity

```bash
# Test connection from application pods
kubectl run test-psql --rm -it --restart=Never \
  --image=postgres:17.2-alpine \
  -- psql -h forms-flow-ai-postgresql-ha-pgpool -U postgres -d forms-flow-ai -c "SELECT 1"
```

### 2. Monitor the Cluster

```bash
# Check HAProxy stats (if enabled)
kubectl port-forward svc/postgresql-ha-haproxy 8404:8404
# Open http://localhost:8404/stats in browser

# Monitor replication lag
kubectl exec -it postgresql-ha-primary-0 -- psql -U postgres -c \
  "SELECT client_addr, state, sync_state, replay_lag FROM pg_stat_replication;"
```

### 3. Clean Up Old Resources

Once confirmed working:

```bash
# Remove old PVCs if not needed
kubectl delete pvc -l app.kubernetes.io/component=postgresql,app.kubernetes.io/instance=forms-flow-ai

# Remove any old configuration maps or secrets
kubectl delete cm,secret -l app.kubernetes.io/name=postgresql-ha,heritage=Tiller
```

## Rollback Plan

If you need to rollback:

```bash
# Rollback to previous release
helm rollback forms-flow-ai <previous-revision>

# Restore Bitnami chart dependency in Chart.yaml
# Restore old values.yaml configuration
# Redeploy with Bitnami chart
```

## Troubleshooting

### Issue: Pods not starting

```bash
# Check pod events
kubectl describe pod postgresql-ha-primary-0

# Check logs
kubectl logs postgresql-ha-primary-0 -c postgresql
```

### Issue: Replication not working

```bash
# Check replica logs
kubectl logs postgresql-ha-replica-0

# Verify network connectivity
kubectl exec -it postgresql-ha-replica-0 -- pg_isready -h postgresql-ha-primary -U postgres
```

### Issue: Applications can't connect

```bash
# Verify service exists
kubectl get svc forms-flow-ai-postgresql-ha-pgpool

# Test connection
kubectl exec -it <app-pod> -- nc -zv forms-flow-ai-postgresql-ha-pgpool 5432
```

## Configuration Comparison

### Connection Strings

| Application | Old Connection String | New Connection String |
|-------------|----------------------|----------------------|
| forms-flow-api | `postgresql://postgres:password@forms-flow-ai-postgresql-ha-pgpool:5432/forms-flow-api` | Same (backward compatible) |
| forms-flow-bpm | `postgresql://postgres:password@forms-flow-ai-postgresql-ha-pgpool:5432/forms-flow-bpm` | Same (backward compatible) |

### Environment Variables

No changes required to environment variables in your applications.

## Security Considerations

1. **Update Passwords**: Change default passwords in production
2. **Enable Security Context**: Set `securityContext.enabled: true` in production
3. **Enable Network Policies**: Set `networkPolicy.enabled: true` to restrict traffic
4. **Use Secrets**: Store passwords in Kubernetes secrets, not in values files

## Performance Tuning

Adjust these values based on your workload:

```yaml
postgresql:
  maxConnections: 200  # Increase for more concurrent connections
  sharedBuffers: "256MB"  # Set to 25% of available memory
  effectiveCacheSize: "1GB"  # Set to 50-75% of available memory
  
resources:
  primary:
    requests:
      cpu: 500m
      memory: 1Gi
    limits:
      cpu: 2000m
      memory: 4Gi
```

## Support

For issues or questions:
1. Check the PostgreSQL logs: `kubectl logs postgresql-ha-primary-0`
2. Review the HAProxy stats page for connection issues
3. Consult the PostgreSQL documentation for database-specific issues
