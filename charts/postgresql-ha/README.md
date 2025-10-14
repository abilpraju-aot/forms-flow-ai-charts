# PostgreSQL High Availability Helm Chart

A production-ready PostgreSQL High Availability solution for Kubernetes without Bitnami dependencies.

## Features

- **High Availability**: Multi-node PostgreSQL cluster with streaming replication
- **Automatic Failover**: HAProxy-based load balancing with health checks
- **Custom Database Initialization**: Automatically creates custom databases during pod initialization
- **Read/Write Splitting**: Separate endpoints for read-write (primary) and read-only (replicas) operations
- **Persistent Storage**: StatefulSets with PersistentVolumeClaims for data durability
- **Security**: Support for network policies, security contexts, and encrypted passwords
- **Monitoring Ready**: Optional Prometheus metrics exporter
- **Backup Support**: Configurable backup schedules and retention policies

## Architecture

```
┌─────────────────┐
│    HAProxy      │ ← Load Balancer & Connection Pooler
└────────┬────────┘
         │
    ┌────┴────┐
    │         │
┌───▼───┐ ┌──▼───┐
│Primary│ │Replica│ ← PostgreSQL Instances
│  Node │ │ Nodes │
└───┬───┘ └──┬───┘
    │        │
┌───▼────────▼───┐
│  Persistent    │ ← Storage Layer
│    Volumes     │
└────────────────┘
```

## Installation

### Add the chart repository (if published)

```bash
helm repo add postgresql-ha <REPOSITORY_URL>
helm repo update
```

### Install the chart

```bash
helm install my-postgresql-ha ./charts/postgresql-ha \
  --namespace database \
  --create-namespace
```

### Install with custom values

```bash
helm install my-postgresql-ha ./charts/postgresql-ha \
  --namespace database \
  --create-namespace \
  -f my-values.yaml
```

## Configuration

### Basic Configuration

```yaml
replicaCount: 3  # Total nodes (1 primary + 2 replicas)

postgresql:
  database: "myapp"
  username: "myuser"
  password: "changeme"
  postgresPassword: "changeme"
  
  customDatabases:
    - name: "app_db"
      owner: "postgres"
    - name: "analytics_db"
      owner: "postgres"
```

### Storage Configuration

```yaml
persistence:
  enabled: true
  storageClass: "fast-ssd"  # Your storage class
  size: 20Gi
```

### HAProxy Configuration

```yaml
haproxy:
  enabled: true
  stats:
    enabled: true
    port: 8404
    user: "admin"
    password: "admin"
```

### Security Configuration

```yaml
securityContext:
  enabled: true
  fsGroup: 999
  runAsUser: 999
  runAsNonRoot: true

networkPolicy:
  enabled: true
```

## Usage

### Connecting to PostgreSQL

After installation, you can connect to PostgreSQL using:

#### Primary (Read-Write) Connection

```bash
# Service name for primary database
postgresql-ha-primary:5432

# HAProxy load-balanced connection
postgresql-ha-haproxy:5432
```

#### Read-Only Connection

```bash
# Direct connection to replicas
postgresql-ha-read:5432

# HAProxy read-only endpoint
postgresql-ha-haproxy:5433
```

#### Connection from within cluster

```bash
kubectl run postgresql-client --rm -it --restart=Never \
  --image=postgres:17.2-alpine \
  -- psql -h postgresql-ha-haproxy -U postgres
```

### Custom Databases

The chart automatically creates custom databases specified in `values.yaml`:

```yaml
postgresql:
  customDatabases:
    - name: "forms-flow-admin"
      owner: "postgres"
    - name: "forms-flow-analytics"
      owner: "postgres"
    - name: "forms-flow-api"
      owner: "postgres"
    - name: "forms-flow-bpm"
      owner: "postgres"
```

These databases are created during the initial pod startup and are immediately available for use.

## Monitoring

### Enable Metrics

```yaml
metrics:
  enabled: true
  image:
    repository: prometheuscommunity/postgres-exporter
    tag: v0.15.0
```

### Access HAProxy Stats

If HAProxy stats are enabled, access them at:

```
http://<haproxy-service>:8404/stats
```

## Backup and Recovery

### Manual Backup

```bash
kubectl exec -it postgresql-ha-primary-0 -- pg_dump -U postgres mydb > backup.sql
```

### Restore from Backup

```bash
kubectl exec -i postgresql-ha-primary-0 -- psql -U postgres mydb < backup.sql
```

## Troubleshooting

### Check Pod Status

```bash
kubectl get pods -l app.kubernetes.io/name=postgresql-ha
```

### View Logs

```bash
# Primary logs
kubectl logs postgresql-ha-primary-0

# Replica logs
kubectl logs postgresql-ha-replica-0

# HAProxy logs
kubectl logs -l app.kubernetes.io/component=haproxy
```

### Check Replication Status

```bash
kubectl exec -it postgresql-ha-primary-0 -- psql -U postgres -c "SELECT * FROM pg_stat_replication;"
```

### Check if Replica is in Recovery Mode

```bash
kubectl exec -it postgresql-ha-replica-0 -- psql -U postgres -c "SELECT pg_is_in_recovery();"
```

## Migration from Bitnami PostgreSQL-HA

If you're migrating from Bitnami's postgresql-ha chart:

1. **Backup your data** from the existing Bitnami PostgreSQL installation
2. **Update your connection strings** to use the new service names
3. **The chart provides a compatibility service** `forms-flow-ai-postgresql-ha-pgpool` that matches the Bitnami service name
4. **Restore your data** to the new PostgreSQL cluster

### Service Name Mapping

| Bitnami Service | New Service |
|-----------------|-------------|
| `forms-flow-ai-postgresql-ha-pgpool` | `postgresql-ha-haproxy` (compatibility alias provided) |

## Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `replicaCount` | Number of PostgreSQL nodes (1 primary + replicas) | `3` |
| `image.repository` | PostgreSQL image repository | `postgres` |
| `image.tag` | PostgreSQL image tag | `17.2-alpine` |
| `postgresql.database` | Default database name | `forms-flow-ai` |
| `postgresql.username` | Database user | `postgres` |
| `postgresql.password` | User password | `changeme` |
| `postgresql.customDatabases` | List of custom databases to create | `[]` |
| `haproxy.enabled` | Enable HAProxy load balancer | `true` |
| `persistence.enabled` | Enable persistence using PVC | `true` |
| `persistence.size` | PVC size | `10Gi` |
| `metrics.enabled` | Enable Prometheus metrics | `false` |

## License

This chart is provided as-is for use with forms-flow-ai applications.

## Support

For issues and questions, please refer to the forms-flow-ai documentation or create an issue in the repository.
