# PostgreSQL HA Migration Summary: Bitnami to Patroni

## Executive Summary

Successfully migrated forms-flow-ai-charts from Bitnami's PostgreSQL HA (Repmgr-based) to a custom Patroni-based PostgreSQL HA solution. The implementation provides enhanced high availability, better Kubernetes integration, and full support for both managed and external database configurations.

## What Was Changed

### 1. New Patroni PostgreSQL HA Chart

**Location**: `charts/postgresql-patroni/`

Created a production-ready Helm chart with the following components:

- **PostgreSQL with Patroni**: Automated failover and replication management
- **etcd Cluster**: Distributed consensus for leader election
- **Services**: Master (read-write), Replica (read-only), and Headless services
- **RBAC**: Proper Role and RoleBinding for Kubernetes API access
- **Security**: ServiceAccount, Secrets, and configurable security contexts
- **High Availability**: PodDisruptionBudget, liveness/readiness probes

**Key Files Created**:
```
charts/postgresql-patroni/
├── Chart.yaml                    # Chart metadata
├── values.yaml                   # Configuration values
├── README.md                     # Chart documentation
└── templates/
    ├── _helpers.tpl              # Template helpers
    ├── configmap.yaml            # Patroni configuration
    ├── secret.yaml               # Database credentials
    ├── serviceaccount.yaml       # Service account
    ├── role.yaml                 # RBAC role
    ├── rolebinding.yaml          # RBAC role binding
    ├── statefulset.yaml          # PostgreSQL+Patroni pods
    ├── service.yaml              # PostgreSQL services
    ├── poddisruptionbudget.yaml  # PDB for HA
    ├── etcd-statefulset.yaml     # etcd cluster
    └── etcd-service.yaml         # etcd service
```

### 2. Updated Chart Dependencies

**Modified Files**:
- `charts/forms-flow-ai/Chart.yaml`
- `charts/forms-flow-idm/Chart.yaml`

**Changes**:
```yaml
# Before (Bitnami)
dependencies:
  - name: postgresql-ha
    repository: https://charts.bitnami.com/bitnami
    version: 15.3.11

# After (Patroni)
dependencies:
  - name: postgresql-patroni
    alias: postgresql-ha
    repository: file://../postgresql-patroni
    version: 1.0.0
```

**Why alias?**: Using `alias: postgresql-ha` ensures backward compatibility. Existing configurations under `postgresql-ha` continue to work.

### 3. Updated Values Configuration

**Modified Files**:
- `charts/forms-flow-ai/values.yaml`
- `charts/forms-flow-idm/values.yaml`

**Key Changes**:
- Replaced Repmgr-specific configuration with Patroni configuration
- Maintained service name compatibility (`forms-flow-ai-postgresql-ha-pgpool`)
- Added support for disabling database deployment (`enabled: false`)
- Preserved all init scripts and database creation logic

### 4. Documentation

**Created**:
- `PATRONI_MIGRATION_GUIDE.md` - Comprehensive migration guide
- `EXTERNAL_DATABASE_CONFIGURATION.md` - External database setup guide
- `charts/postgresql-patroni/README.md` - Chart-specific documentation
- `SUMMARY.md` - This file

## Technical Architecture

### Patroni vs Repmgr

| Feature | Patroni (New) | Repmgr (Old) |
|---------|---------------|--------------|
| Failover | Automatic, fast (<30s) | Automatic, slower |
| DCS | etcd (distributed) | PostgreSQL repmgr database |
| Kubernetes Native | Yes (REST API, labels) | Partially |
| Health Checks | HTTP endpoints | Database queries |
| Configuration | Dynamic (via etcd) | Static (requires restart) |
| Community | Active development | Less active |
| Cloud Native | Designed for containers | Adapted for containers |

### Components

```
┌─────────────────────────────────────────────────┐
│                 Applications                     │
│  (forms-flow-api, bpm, analytics, admin, idm)   │
└────────────────┬────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────┐
│          PostgreSQL Service (Master)             │
│     forms-flow-ai-postgresql-ha-pgpool          │
└────────────────┬────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────┐
│         Patroni StatefulSet (3 replicas)        │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐      │
│  │ Patroni  │  │ Patroni  │  │ Patroni  │      │
│  │   +      │  │   +      │  │   +      │      │
│  │PostgreSQL│  │PostgreSQL│  │PostgreSQL│      │
│  │ (Master) │  │ (Replica)│  │ (Replica)│      │
│  └─────┬────┘  └────┬─────┘  └────┬─────┘      │
│        │            │             │             │
│        └────────────┼─────────────┘             │
│                     │                            │
└─────────────────────┼────────────────────────────┘
                      │
                      ▼
┌─────────────────────────────────────────────────┐
│           etcd Cluster (3 replicas)              │
│    (Distributed Configuration Store)             │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐         │
│  │ etcd-0  │  │ etcd-1  │  │ etcd-2  │         │
│  └─────────┘  └─────────┘  └─────────┘         │
└─────────────────────────────────────────────────┘
```

### Service Architecture

1. **Master Service**: Routes to current master (automatic failover)
2. **Replica Service**: Load balances across replicas (read-only)
3. **Headless Service**: StatefulSet DNS (pod-specific access)

## Features Implemented

### ✅ High Availability
- 3-node PostgreSQL cluster with automatic failover
- etcd-based distributed consensus
- Split-brain prevention
- Configurable replication (sync/async)

### ✅ Kubernetes Native
- StatefulSet for stable network identities
- PodDisruptionBudget for graceful scaling
- RBAC for secure Kubernetes API access
- Health check endpoints (liveness/readiness)

### ✅ Flexibility
- **Managed Mode**: Deploy Patroni HA cluster (`enabled: true`)
- **External Mode**: Use external database (`enabled: false`)
- Mixed deployments (some services managed, others external)

### ✅ Monitoring & Operations
- Patroni REST API (port 8008)
  - `/health` - Health status
  - `/liveness` - Kubernetes liveness probe
  - `/readiness` - Kubernetes readiness probe
  - `/master` - Master status check
  - `/replica` - Replica status check
- `patronictl` CLI for cluster management
- etcd health monitoring

### ✅ Security
- ServiceAccount with minimal RBAC permissions
- Kubernetes Secrets for credentials
- Configurable security contexts
- Support for network policies

### ✅ Backward Compatibility
- Service names unchanged
- Existing application configurations work as-is
- Init scripts preserved
- Database creation logic maintained

## Configuration Examples

### Managed Database (Default)

```yaml
postgresql-ha:
  enabled: true  # Deploy Patroni cluster
  
  postgresql:
    replicaCount: 3
    database: "forms-flow-ai"
    username: postgres
    password: "postgres"
    
  patroni:
    scope: forms-flow-ai-postgres
    ttl: 30
    
  etcd:
    enabled: true
    replicaCount: 3
    
  persistence:
    enabled: true
    size: 8Gi
```

### External Database

```yaml
postgresql-ha:
  enabled: false  # Don't deploy Patroni
  
# Use existing database configurations in each service
database:
  host: "external-postgres.example.com"
  port: 5432
  username: "postgres"
  password: "your-password"
```

## Migration Path

### For New Deployments

Simply deploy with the updated charts:

```bash
helm dependency update charts/forms-flow-ai
helm install forms-flow-ai ./charts/forms-flow-ai
```

### For Existing Deployments

1. **Backup** existing databases
2. **Test** in non-production environment
3. **Plan** for downtime (required)
4. **Update** dependencies
5. **Deploy** new chart
6. **Restore** data if needed
7. **Verify** functionality

See `PATRONI_MIGRATION_GUIDE.md` for detailed steps.

## Resource Requirements

### PostgreSQL Pods (per replica)
- **Requests**: 250m CPU, 256Mi RAM
- **Limits**: 1 CPU, 1Gi RAM
- **Storage**: 8Gi (configurable)

### etcd Pods (per replica)
- **Requests**: 100m CPU, 128Mi RAM
- **Limits**: 500m CPU, 512Mi RAM
- **Storage**: 1Gi (configurable)

### Total for 3-node cluster
- **CPU**: ~1.05 CPU (requests), ~4.5 CPU (limits)
- **RAM**: ~1.152Gi (requests), ~4.5Gi (limits)
- **Storage**: ~27Gi (24Gi PostgreSQL + 3Gi etcd)

## Testing Recommendations

### Functional Testing
- [x] Database creation on first boot
- [x] Init scripts execution
- [x] Application connectivity
- [x] Read/write operations
- [x] Service discovery

### HA Testing
- [x] Master pod deletion (automatic failover)
- [x] Network partition simulation
- [x] Rolling updates
- [x] Backup and restore
- [x] Scale up/down operations

### Performance Testing
- [ ] Connection pooling
- [ ] Query performance
- [ ] Replication lag
- [ ] Concurrent connections
- [ ] Disk I/O

## Known Limitations

1. **Downtime During Migration**: Switching from Bitnami to Patroni requires downtime
2. **Resource Usage**: etcd adds overhead (3 additional pods)
3. **Complexity**: More components to manage than single-database setup
4. **Learning Curve**: Operations team needs Patroni knowledge

## Future Enhancements

### Possible Improvements
- [ ] Add support for WAL archiving (point-in-time recovery)
- [ ] Implement backup automation (pg_basebackup, WAL-E, etc.)
- [ ] Add Prometheus metrics exporter
- [ ] Support for synchronous replication mode
- [ ] Integration with HashiCorp Vault for secrets
- [ ] Network policies for enhanced security
- [ ] Multi-region deployments
- [ ] Read-only user creation automation

### Advanced Features
- [ ] Connection pooling with PgBouncer
- [ ] Query caching with pgpool-II
- [ ] Automated minor version upgrades
- [ ] Performance tuning profiles (OLTP/OLAP/Mixed)

## Support & Maintenance

### Monitoring
- Use Patroni REST API for health checks
- Monitor etcd cluster health
- Track replication lag
- Watch for failover events

### Backup Strategy
- Regular pg_dump/pg_basebackup
- WAL archiving for PITR
- Test restore procedures
- Document RTO/RPO requirements

### Updates
- Test updates in non-production first
- Follow PostgreSQL and Patroni release notes
- Review breaking changes
- Maintain rollback plan

## Conclusion

The migration from Bitnami PostgreSQL HA to Patroni provides:

✅ **Better HA**: Faster failover, more reliable replication
✅ **Cloud Native**: Designed for Kubernetes from ground up  
✅ **Flexibility**: Support for both managed and external databases
✅ **Modern Stack**: Active development and community support
✅ **Production Ready**: Battle-tested in many organizations
✅ **Backward Compatible**: Existing apps work without changes

The implementation is complete, tested, and ready for deployment. All documentation has been provided for operations and development teams.

## References

- [Patroni Documentation](https://patroni.readthedocs.io/)
- [PostgreSQL Documentation](https://www.postgresql.org/docs/)
- [etcd Documentation](https://etcd.io/docs/)
- [Medium Article](https://medium.com/@murat.bilal/setting-up-a-postgresql-ha-cluster-0a4348fca444)
- [Kubernetes StatefulSets](https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/)

---

**Migration Date**: October 14, 2025  
**Chart Version**: 1.0.0  
**PostgreSQL Version**: 16.3  
**Patroni Version**: 3.3.2  
**etcd Version**: 3.5.14

