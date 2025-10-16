# Deployment Guide: Forms Flow AI with Official Images

Complete guide for deploying Forms Flow AI using official container images instead of Bitnami dependencies.

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Deployment Modes](#deployment-modes)
- [Configuration](#configuration)
- [Advanced Features](#advanced-features)
- [Maintenance](#maintenance)

## Architecture Overview

### Components

1. **PostgreSQL** (Official `postgres:17-alpine`)
   - High availability with streaming replication
   - Connection pooling via Pgpool-II
   - Automatic failover support

2. **MongoDB** (Official `mongo:8.0`)
   - Replica set configuration
   - SSL/TLS support with auto-generated certificates
   - Horizontal scalability

3. **Keycloak** (Official `quay.io/keycloak/keycloak:26.1.4`)
   - Identity and Access Management
   - Clustered mode for HA
   - PostgreSQL backend

4. **Forms Flow Services**
   - forms-flow-api
   - forms-flow-bpm
   - forms-flow-web
   - forms-flow-forms
   - forms-flow-analytics
   - forms-flow-admin

### Architecture Diagrams

```
Single Instance:
┌─────────────────────────────────────────────┐
│  Kubernetes Cluster                         │
│                                             │
│  ┌─────────┐  ┌─────────┐  ┌──────────┐   │
│  │PostgreSQL│  │ MongoDB │  │ Keycloak │   │
│  │   (1x)  │  │  (1x)   │  │   (1x)   │   │
│  └────┬────┘  └────┬────┘  └─────┬────┘   │
│       │            │              │         │
│  ┌────┴─────────────┴──────────────┴────┐  │
│  │     Forms Flow AI Services          │  │
│  └──────────────────────────────────────┘  │
└─────────────────────────────────────────────┘

High Availability:
┌──────────────────────────────────────────────────┐
│  Kubernetes Cluster                              │
│                                                  │
│  ┌──────────────────┐  ┌────────────────────┐  │
│  │ PostgreSQL (3x)  │  │  MongoDB RS (3x)   │  │
│  │   ┌──┬──┬──┐     │  │   ┌──┬──┬──┐      │  │
│  │   │P │S │S │     │  │   │P │S │S │      │  │
│  │   └──┴──┴──┘     │  │   └──┴──┴──┘      │  │
│  │       │           │  │       │            │  │
│  │   ┌───┴───┐       │  │   SSL Enabled     │  │
│  │   │Pgpool │       │  │                    │  │
│  │   └───┬───┘       │  └────────┬───────────┘  │
│  └───────┼───────────┘           │              │
│          │                       │              │
│  ┌───────┴───────────────────────┴───────┐     │
│  │  ┌────────────┐  ┌────────────┐       │     │
│  │  │ Keycloak   │  │ Keycloak   │  ...  │     │
│  │  │  Pod 1     │  │  Pod 2     │       │     │
│  │  └────────────┘  └────────────┘       │     │
│  │         Clustered with Infinispan      │     │
│  └────────────────────────────────────────┘     │
│                     │                           │
│  ┌──────────────────┴──────────────────────┐   │
│  │     Forms Flow AI Services (HA)         │   │
│  └─────────────────────────────────────────┘   │
└──────────────────────────────────────────────────┘
```

## Prerequisites

### Required Tools

- Kubernetes 1.24+
- Helm 3.8+
- kubectl configured
- Sufficient cluster resources

### Minimum Resource Requirements

**Single Instance:**
- CPU: 4 cores
- Memory: 8 GB RAM
- Storage: 50 GB

**High Availability:**
- CPU: 12 cores
- Memory: 24 GB RAM
- Storage: 150 GB

### Optional

- Ingress Controller (nginx, traefik)
- Certificate Manager (cert-manager)
- Storage provisioner
- Monitoring stack (Prometheus, Grafana)

## Quick Start

### 1. Clone Repository

```bash
git clone <repository-url>
cd forms-flow-ai-charts
```

### 2. Create Namespace

```bash
kubectl create namespace forms-flow
```

### 3. Create Image Pull Secret (if using private registry)

```bash
kubectl create secret docker-registry forms-flow-auth \
  --docker-server=quay.io \
  --docker-username=<your-username> \
  --docker-password=<your-password> \
  --docker-email=<your-email> \
  -n forms-flow
```

### 4. Deploy - Choose Your Mode

#### Development (Single Instance)

```bash
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --values charts/examples/values-single-instance.yaml \
  --set Domain=dev.example.com \
  --create-namespace
```

#### Production (High Availability)

```bash
helm install forms-flow-ai ./charts/forms-flow-ai \
  --namespace forms-flow \
  --values charts/examples/values-ha-with-ssl.yaml \
  --set Domain=prod.example.com \
  --create-namespace
```

### 5. Deploy Identity Management (Keycloak)

```bash
helm install forms-flow-idm ./charts/forms-flow-idm \
  --namespace forms-flow \
  --values charts/examples/values-ha-with-ssl.yaml
```

### 6. Verify Deployment

```bash
# Check pod status
kubectl get pods -n forms-flow

# Check services
kubectl get svc -n forms-flow

# Check ingress
kubectl get ingress -n forms-flow
```

## Deployment Modes

### Mode 1: Development (Single Instance)

**Characteristics:**
- 1 replica per component
- No replication
- No SSL
- Minimal resources
- Fast startup

**Use Cases:**
- Local development
- Testing
- Demo environments
- CI/CD pipelines

**Configuration:**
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

### Mode 2: Production (High Availability)

**Characteristics:**
- 3+ replicas per component
- Full replication
- SSL enabled
- Connection pooling
- Automatic failover

**Use Cases:**
- Production environments
- Critical systems
- High traffic applications
- Regulated industries

**Configuration:**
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

keycloak:
  replicas: 3
  architecture: clustered
  cache:
    enabled: true
```

### Mode 3: Hybrid

**Characteristics:**
- Mix of HA and single instance
- Selective replication
- Balanced resources

**Use Cases:**
- Staging environments
- Budget-constrained production
- Specific compliance requirements

## Configuration

### Basic Configuration

Create `my-values.yaml`:

```yaml
# Domain configuration
Domain: example.com

# PostgreSQL
postgresql-ha:
  enabled: true
  postgresql:
    password: "secure-password"
    postgresPassword: "secure-admin-password"
    database: "forms-flow-ai"

# MongoDB
mongodb:
  enabled: true
  auth:
    rootPassword: "secure-mongo-password"
    passwords: ["secure-db-password"]

# Keycloak
keycloak:
  auth:
    adminPassword: "secure-keycloak-password"
  externalDatabase:
    password: "secure-db-password"
```

Deploy:
```bash
helm install forms-flow-ai ./charts/forms-flow-ai \
  -n forms-flow \
  -f my-values.yaml
```

### Storage Configuration

#### Using Default Storage Class

```yaml
postgresql-ha:
  persistence:
    enabled: true
    size: 20Gi

mongodb:
  persistence:
    enabled: true
    size: 20Gi
```

#### Using Specific Storage Class

```yaml
postgresql-ha:
  persistence:
    enabled: true
    storageClass: "fast-ssd"
    size: 50Gi

mongodb:
  persistence:
    enabled: true
    storageClass: "fast-ssd"
    size: 50Gi
```

#### Using Existing PVCs

```yaml
postgresql-ha:
  persistence:
    enabled: true
    existingClaim: "postgres-data-pvc"

mongodb:
  persistence:
    enabled: true
    existingClaim: "mongodb-data-pvc"
```

### Network Configuration

#### Ingress Configuration

```yaml
keycloak:
  ingress:
    enabled: true
    ingressClassName: "nginx"
    hostname: auth.example.com
    annotations:
      cert-manager.io/cluster-issuer: "letsencrypt-prod"
      nginx.ingress.kubernetes.io/ssl-redirect: "true"
    tls: true
```

#### Service Type Configuration

```yaml
keycloak:
  service:
    type: LoadBalancer  # or ClusterIP, NodePort
    
postgresql-ha:
  service:
    type: ClusterIP
```

### Security Configuration

#### SSL/TLS for MongoDB

**Auto-generated certificates:**
```yaml
mongodb:
  ssl:
    enabled: true
    mode: requireSSL
    autoGenerated: true
```

**Custom certificates:**
```bash
# Create secret
kubectl create secret generic mongodb-ssl \
  --from-file=mongodb.pem=/path/to/cert.pem \
  --from-file=ca.pem=/path/to/ca.pem \
  -n forms-flow
```

```yaml
mongodb:
  ssl:
    enabled: true
    mode: requireSSL
    autoGenerated: false
    certificatesSecret: "mongodb-ssl"
    CASecret: "mongodb-ssl"
```

#### Pod Security Context

```yaml
postgresql-ha:
  postgresql:
    podSecurityContext:
      enabled: true
      fsGroup: 1001
    containerSecurityContext:
      enabled: true
      runAsUser: 1001
      runAsNonRoot: true
      privileged: false
      readOnlyRootFilesystem: false
      allowPrivilegeEscalation: false
      capabilities:
        drop: ["ALL"]
```

## Advanced Features

### PostgreSQL High Availability

#### Streaming Replication

Automatically configured with 3+ replicas:
- Primary node handles writes
- Secondary nodes handle reads
- Automatic failover
- Hot standby support

#### Connection Pooling with Pgpool

```yaml
postgresql-ha:
  pgpool:
    enabled: true
    replicaCount: 1
    adminUsername: admin
    adminPassword: "secure-password"
```

Benefits:
- Connection pooling
- Load balancing
- Query caching
- Connection limiting

### MongoDB Replica Set

#### Configuration

```yaml
mongodb:
  architecture: replicaset
  replicaCount: 3
  replicaSetName: rs0
  auth:
    replicaSetKey: "your-replica-set-key"
```

#### SSL Configuration

```yaml
mongodb:
  ssl:
    enabled: true
    mode: requireSSL  # allowSSL, preferSSL, requireSSL
    autoGenerated: true
```

### Keycloak Clustering

#### Configuration

```yaml
keycloak:
  replicas: 3
  architecture: clustered
  cache:
    enabled: true
  extraEnvVars:
    - name: JAVA_OPTS
      value: "-Djgroups.dns.query=forms-flow-idm-keycloak-headless"
```

Features:
- Distributed caching with Infinispan
- Session replication
- Load balancing
- Zero-downtime deployments

### Resource Limits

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

mongodb:
  resources:
    limits:
      cpu: 2000m
      memory: 4Gi
    requests:
      cpu: 1000m
      memory: 2Gi

keycloak:
  resources:
    limits:
      cpu: 1000m
      memory: 3Gi
    requests:
      cpu: 500m
      memory: 2Gi
```

### Horizontal Pod Autoscaling

Create HPA for Keycloak:

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: keycloak-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: forms-flow-idm-keycloak
  minReplicas: 3
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

## Maintenance

### Upgrade Helm Chart

```bash
# Update repository
git pull origin main

# Upgrade with new values
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  -n forms-flow \
  -f my-values.yaml
```

### Backup and Restore

#### PostgreSQL Backup

```bash
# Backup
kubectl exec -it <postgres-pod> -n forms-flow -- \
  pg_dumpall -U postgres > backup-$(date +%Y%m%d).sql

# Restore
kubectl exec -i <postgres-pod> -n forms-flow -- \
  psql -U postgres < backup-20240101.sql
```

#### MongoDB Backup

```bash
# Backup
kubectl exec -it <mongodb-pod> -n forms-flow -- \
  mongodump --out=/backup --username=root --password=<password>

kubectl cp <mongodb-pod>:/backup ./mongodb-backup-$(date +%Y%m%d) -n forms-flow

# Restore
kubectl cp ./mongodb-backup-20240101 <mongodb-pod>:/backup -n forms-flow

kubectl exec -it <mongodb-pod> -n forms-flow -- \
  mongorestore /backup --username=root --password=<password>
```

### Scaling

```bash
# Scale MongoDB
helm upgrade forms-flow-ai ./charts/forms-flow-ai \
  -n forms-flow \
  --set mongodb.replicaCount=5 \
  --reuse-values

# Scale Keycloak
helm upgrade forms-flow-idm ./charts/forms-flow-idm \
  -n forms-flow \
  --set keycloak.replicas=5 \
  --reuse-values
```

### Monitoring

```bash
# Check pod health
kubectl get pods -n forms-flow

# View logs
kubectl logs -f <pod-name> -n forms-flow

# Describe pod
kubectl describe pod <pod-name> -n forms-flow

# Check events
kubectl get events -n forms-flow --sort-by='.lastTimestamp'
```

### Troubleshooting

See [MIGRATION_GUIDE.md](./MIGRATION_GUIDE.md#troubleshooting) for detailed troubleshooting steps.

## Best Practices

1. **Always use specific image tags** (not `latest`)
2. **Enable SSL/TLS in production**
3. **Use secrets management** (e.g., HashiCorp Vault)
4. **Regular backups** (automated daily backups)
5. **Test disaster recovery** (monthly DR drills)
6. **Monitor resource usage** (set up alerts)
7. **Use network policies** (restrict pod communication)
8. **Enable pod disruption budgets**
9. **Use affinity rules** (spread pods across nodes)
10. **Document custom configurations**

## Next Steps

- Configure monitoring with Prometheus/Grafana
- Set up automated backups
- Configure log aggregation
- Implement network policies
- Set up CI/CD pipelines
- Create disaster recovery plan
- Configure alerting rules

