# PostgreSQL HA Quick Start Guide

## Overview

This guide provides a quick start for deploying the new PostgreSQL HA solution that replaces the deprecated Bitnami PostgreSQL-HA chart.

## Why This Solution?

- **No Bitnami Dependencies**: Uses official PostgreSQL images
- **Production Ready**: Built with enterprise requirements in mind
- **Custom Databases**: Automatically creates required forms-flow databases
- **High Availability**: Streaming replication with automatic failover
- **Load Balancing**: HAProxy for connection distribution
- **Backward Compatible**: Provides compatibility service names

## Quick Deploy

### 1. Basic Deployment

```bash
# Update dependencies
helm dependency update ./charts/forms-flow-ai

# Install with default values
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --create-namespace
```

### 2. Production Deployment

```bash
# Use production values
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --create-namespace \
  -f ./charts/postgresql-ha/values-production.yaml
```

### 3. Custom Configuration

Create a custom values file (`my-values.yaml`):

```yaml
postgresql-ha:
  enabled: true
  replicaCount: 3
  
  postgresql:
    password: "my-secure-password"
    postgresPassword: "my-admin-password"
    
    customDatabases:
      - name: "forms-flow-admin"
        owner: "postgres"
      - name: "forms-flow-analytics"
        owner: "postgres"
      - name: "forms-flow-api"
        owner: "postgres"
      - name: "forms-flow-bpm"
        owner: "postgres"
  
  persistence:
    size: 20Gi
    storageClass: "fast-ssd"
```

Deploy with custom values:

```bash
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --create-namespace \
  -f my-values.yaml
```

## Verify Installation

### Check Pods

```bash
kubectl get pods -n forms-flow -l app.kubernetes.io/name=postgresql-ha

# Expected output:
# NAME                                    READY   STATUS    RESTARTS   AGE
# postgresql-ha-primary-0                 1/1     Running   0          5m
# postgresql-ha-replica-0                 1/1     Running   0          4m
# postgresql-ha-replica-1                 1/1     Running   0          3m
# postgresql-ha-haproxy-xxx-xxx           1/1     Running   0          5m
```

### Test Database Connectivity

```bash
# Test primary connection
kubectl exec -it postgresql-ha-primary-0 -n forms-flow -- \
  psql -U postgres -c "SELECT version();"

# Check databases
kubectl exec -it postgresql-ha-primary-0 -n forms-flow -- \
  psql -U postgres -c "\l"
```

### Check Replication Status

```bash
kubectl exec -it postgresql-ha-primary-0 -n forms-flow -- \
  psql -U postgres -c "SELECT client_addr, state, sync_state FROM pg_stat_replication;"
```

## Connection Information

### Service Endpoints

| Service | Purpose | Address |
|---------|---------|---------|
| Primary (Read-Write) | Write operations | `postgresql-ha-haproxy:5432` |
| Read-Only | Read operations | `postgresql-ha-haproxy:5433` |
| Compatibility | Bitnami compatibility | `forms-flow-ai-postgresql-ha-pgpool:5432` |

### Application Configuration

Update your application connection strings:

```yaml
# For forms-flow applications
DATABASE_URL: postgresql://postgres:password@forms-flow-ai-postgresql-ha-pgpool:5432/forms-flow-api
```

## Monitoring

### HAProxy Statistics

```bash
# Port-forward HAProxy stats
kubectl port-forward -n forms-flow svc/postgresql-ha-haproxy 8404:8404

# Access in browser
# http://localhost:8404/stats
# Username: admin
# Password: admin (change in production!)
```

### PostgreSQL Metrics (if enabled)

```bash
# Port-forward metrics endpoint
kubectl port-forward -n forms-flow svc/postgresql-ha-metrics 9187:9187

# Access metrics
curl http://localhost:9187/metrics
```

## Troubleshooting

### Pod Not Starting

```bash
# Check pod events
kubectl describe pod postgresql-ha-primary-0 -n forms-flow

# Check logs
kubectl logs postgresql-ha-primary-0 -n forms-flow
```

### Connection Issues

```bash
# Test service connectivity
kubectl run test-psql --rm -it --restart=Never \
  --image=postgres:17.2-alpine \
  -n forms-flow \
  -- psql -h forms-flow-ai-postgresql-ha-pgpool -U postgres

# Check service endpoints
kubectl get endpoints -n forms-flow
```

### Replication Issues

```bash
# Check replica logs
kubectl logs postgresql-ha-replica-0 -n forms-flow

# Check replication slots
kubectl exec -it postgresql-ha-primary-0 -n forms-flow -- \
  psql -U postgres -c "SELECT * FROM pg_replication_slots;"
```

## Migration from Bitnami

If you're migrating from Bitnami PostgreSQL-HA:

1. **Backup your data**
```bash
kubectl exec -it <old-primary-pod> -- \
  pg_dumpall -U postgres > backup.sql
```

2. **Deploy new PostgreSQL HA**
```bash
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow
```

3. **Restore data (if needed)**
```bash
kubectl exec -i postgresql-ha-primary-0 -n forms-flow -- \
  psql -U postgres < backup.sql
```

## Security Best Practices

1. **Change Default Passwords**
   - Never use default passwords in production
   - Store passwords in Kubernetes secrets

2. **Enable Security Context**
```yaml
postgresql-ha:
  securityContext:
    enabled: true
  containerSecurityContext:
    enabled: true
```

3. **Enable Network Policies**
```yaml
postgresql-ha:
  networkPolicy:
    enabled: true
```

4. **Use TLS Connections**
   - Configure PostgreSQL to use SSL/TLS
   - Update connection strings to require SSL

## Performance Tuning

### PostgreSQL Parameters

```yaml
postgresql-ha:
  postgresql:
    maxConnections: 400
    sharedBuffers: "1GB"  # 25% of RAM
    effectiveCacheSize: "3GB"  # 75% of RAM
    maintenanceWorkMem: "256MB"
```

### Resource Allocation

```yaml
postgresql-ha:
  resources:
    primary:
      requests:
        cpu: 2
        memory: 4Gi
      limits:
        cpu: 4
        memory: 8Gi
```

## Backup Strategy

### Manual Backup

```bash
# Backup all databases
kubectl exec -it postgresql-ha-primary-0 -n forms-flow -- \
  pg_dumpall -U postgres > backup_$(date +%Y%m%d_%H%M%S).sql
```

### Automated Backup

Configure in values:

```yaml
postgresql-ha:
  backup:
    enabled: true
    schedule: "0 2 * * *"  # Daily at 2 AM
    retention: 30  # Keep 30 days
```

## Support

- Check the [README](postgresql-ha/README.md) for detailed documentation
- Review the [Migration Guide](postgresql-ha/MIGRATION_GUIDE.md) for migration steps
- Check the [Production Values](postgresql-ha/values-production.yaml) for production settings

## Next Steps

1. Review and customize the values file
2. Deploy to your development environment
3. Run the test script: `./scripts/test-postgresql-ha.sh`
4. Configure monitoring and alerting
5. Set up backup and recovery procedures
6. Deploy to production with appropriate values
