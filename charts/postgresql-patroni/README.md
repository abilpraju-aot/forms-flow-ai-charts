# PostgreSQL HA with Patroni

This Helm chart deploys a highly available PostgreSQL cluster using Patroni for automated failover and etcd as the distributed configuration store (DCS).

## Overview

This chart creates:
- A PostgreSQL cluster managed by Patroni
- An etcd cluster for Patroni's distributed consensus
- Automatic failover and leader election
- Replication support
- Health check endpoints

## Architecture

The deployment consists of:

1. **PostgreSQL with Patroni**: A StatefulSet running PostgreSQL with Patroni for HA
2. **etcd**: A StatefulSet running etcd for distributed configuration
3. **Services**: 
   - Master service (read-write)
   - Replica service (read-only)
   - Headless service for StatefulSet DNS

## Prerequisites

- Kubernetes 1.19+
- Helm 3.0+
- PV provisioner support in the underlying infrastructure

## Installation

```bash
helm install my-postgres ./postgresql-patroni
```

## Configuration

The following table lists the configurable parameters and their default values.

### PostgreSQL Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `postgresql.image.registry` | PostgreSQL image registry | `docker.io` |
| `postgresql.image.repository` | PostgreSQL image repository | `postgres` |
| `postgresql.image.tag` | PostgreSQL image tag | `16.3` |
| `postgresql.replicaCount` | Number of PostgreSQL replicas | `3` |
| `postgresql.database` | PostgreSQL database name | `postgres` |
| `postgresql.username` | PostgreSQL username | `postgres` |
| `postgresql.password` | PostgreSQL password | `postgres` |
| `postgresql.postgresPassword` | PostgreSQL postgres user password | `changeme` |

### Patroni Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `patroni.image.registry` | Patroni image registry | `docker.io` |
| `patroni.image.repository` | Patroni image repository | `patroni/patroni` |
| `patroni.image.tag` | Patroni image tag | `3.3.2` |
| `patroni.scope` | Patroni cluster scope name | `postgres-cluster` |
| `patroni.ttl` | Patroni TTL | `30` |
| `patroni.loopWait` | Patroni loop wait | `10` |

### etcd Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `etcd.enabled` | Enable etcd deployment | `true` |
| `etcd.replicaCount` | Number of etcd replicas | `3` |
| `etcd.image.registry` | etcd image registry | `quay.io` |
| `etcd.image.repository` | etcd image repository | `coreos/etcd` |
| `etcd.image.tag` | etcd image tag | `v3.5.14` |

### Persistence Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `persistence.enabled` | Enable persistence for PostgreSQL | `true` |
| `persistence.storageClass` | Storage class for PostgreSQL | `""` |
| `persistence.size` | Size of PostgreSQL PVC | `8Gi` |
| `etcdPersistence.enabled` | Enable persistence for etcd | `true` |
| `etcdPersistence.size` | Size of etcd PVC | `1Gi` |

## Accessing PostgreSQL

### Master (Read-Write)

```bash
kubectl run postgresql-client --rm --tty -i --restart='Never' --namespace default \
  --image postgres:16.3 --env="PGPASSWORD=postgres" \
  --command -- psql --host <release-name>-postgresql-patroni \
  -U postgres -d postgres -p 5432
```

### Replica (Read-Only)

```bash
kubectl run postgresql-client --rm --tty -i --restart='Never' --namespace default \
  --image postgres:16.3 --env="PGPASSWORD=postgres" \
  --command -- psql --host <release-name>-postgresql-patroni-replica \
  -U postgres -d postgres -p 5432
```

## Monitoring

Patroni exposes a REST API on port 8008 with the following endpoints:

- `/health` - Health check endpoint
- `/liveness` - Kubernetes liveness probe
- `/readiness` - Kubernetes readiness probe
- `/master` - Returns 200 if the node is the master
- `/replica` - Returns 200 if the node is a replica

## High Availability Features

1. **Automatic Failover**: If the master fails, Patroni automatically promotes a replica
2. **Replication**: Synchronous or asynchronous streaming replication
3. **Split-brain Prevention**: etcd ensures only one master exists
4. **Health Monitoring**: Continuous health checks and automatic recovery

## Scaling

To scale the number of replicas:

```bash
helm upgrade my-postgres ./postgresql-patroni --set postgresql.replicaCount=5
```

## Backup and Recovery

For backup and recovery, you can:
1. Use `pg_basebackup` for physical backups
2. Use `pg_dump` for logical backups
3. Integrate with Patroni's backup callbacks

## Uninstallation

```bash
helm uninstall my-postgres
```

**Note**: This will not delete the PVCs. To delete them:

```bash
kubectl delete pvc -l app.kubernetes.io/instance=my-postgres
```

## References

- [Patroni Documentation](https://patroni.readthedocs.io/)
- [PostgreSQL Documentation](https://www.postgresql.org/docs/)
- [etcd Documentation](https://etcd.io/docs/)

