# Single Instance and SSL/TLS Configuration Guide

## Overview

This guide explains how to configure the migrated charts for different environments, covering both single-instance (development/test) and multi-instance (production) deployments, along with SSL/TLS configuration options.

---

## Configuration Matrix

| Environment | PostgreSQL | MongoDB | Keycloak | SSL/TLS |
|-------------|------------|---------|----------|---------|
| **Development** | 1 instance | Standalone (1 instance) | 1 replica | Optional (self-signed) |
| **Testing** | 1-3 instances | Standalone or 3-member RS | 1-2 replicas | Recommended (self-signed) |
| **Staging** | 3 instances | 3-member replica set | 2+ replicas | Required (valid cert) |
| **Production** | 3+ instances | 3-member replica set | 3+ replicas | Required (valid cert) |

---

## PostgreSQL CloudNativePG Configuration

### Single Instance (Development/Test)

**Use Case:** Development, testing, resource-constrained environments

**Configuration:**
```yaml
cloudnative-pg:
  enabled: true
  cluster:
    instances: 1  # Single instance, no HA
    imageName: ghcr.io/cloudnative-pg/postgresql:17.2
    
    # No SSL/TLS for development
    certificates: {}
    
    storage:
      size: 8Gi
      storageClass: "standard"  # Use faster storage for local dev
    
    resources:
      requests:
        memory: "256Mi"  # Lower resources for dev
        cpu: "200m"
      limits:
        memory: "512Mi"
        cpu: "500m"
    
    backup:
      enabled: false  # Disable backups in dev
```

**Service Access:**
- **Read-Write:** `<release-name>-postgresql-rw:5432`
- **Read-Only:** `<release-name>-postgresql-ro:5432` (same as RW for single instance)

### Multi-Instance High Availability (Production)

**Use Case:** Production, staging, business-critical environments

**Configuration:**
```yaml
cloudnative-pg:
  enabled: true
  cluster:
    instances: 3  # HA with automatic failover
    imageName: ghcr.io/cloudnative-pg/postgresql:17.2
    
    # SSL/TLS enabled for production
    certificates:
      serverCASecret: "postgresql-server-ca"      # CA for server certs
      serverTLSSecret: "postgresql-server-tls"    # Server certificate
      clientCASecret: "postgresql-client-ca"      # CA for client auth
      replicationTLSSecret: "postgresql-repl-tls" # Replication cert
    
    storage:
      size: 50Gi
      storageClass: "fast-ssd"  # Use high-performance storage
    
    resources:
      requests:
        memory: "1Gi"
        cpu: "500m"
      limits:
        memory: "2Gi"
        cpu: "2000m"
    
    backup:
      enabled: true
      destinationPath: "s3://my-backups/postgresql/"
      retentionPolicy: "30d"
      s3Credentials:
        accessKeyId:
          name: s3-credentials
          key: ACCESS_KEY_ID
        secretAccessKey:
          name: s3-credentials
          key: SECRET_ACCESS_KEY
```

**Service Access:**
- **Read-Write (Primary):** `<release-name>-postgresql-rw:5432`
- **Read-Only (Replicas):** `<release-name>-postgresql-ro:5432`
- **Any Instance:** `<release-name>-postgresql-r:5432`

### Creating SSL/TLS Certificates for PostgreSQL

#### Option 1: Self-Signed Certificates (Development/Testing)

```bash
# Generate CA
openssl req -new -x509 -days 365 -nodes -text \
  -out postgresql-ca.crt \
  -keyout postgresql-ca.key \
  -subj "/CN=PostgreSQL CA"

# Generate server certificate
openssl req -new -nodes -text \
  -out postgresql-server.csr \
  -keyout postgresql-server.key \
  -subj "/CN=postgresql-server"

openssl x509 -req -in postgresql-server.csr \
  -text -days 365 \
  -CA postgresql-ca.crt \
  -CAkey postgresql-ca.key \
  -CAcreateserial \
  -out postgresql-server.crt

# Create Kubernetes secrets
kubectl create secret generic postgresql-server-ca \
  --from-file=ca.crt=postgresql-ca.crt

kubectl create secret tls postgresql-server-tls \
  --cert=postgresql-server.crt \
  --key=postgresql-server.key
```

#### Option 2: cert-manager (Production)

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: postgresql-server-tls
spec:
  secretName: postgresql-server-tls
  duration: 2160h # 90 days
  renewBefore: 360h # 15 days
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
    - postgresql-server.default.svc.cluster.local
```

---

## MongoDB Configuration

### Option A: Standalone (Single Instance - Dev/Test)

**Use Case:** Development, testing, non-critical data

⚠️ **Important:** Use `mongodb-standalone` for single instance, NOT `mongodb-community`

**Configuration:**
```yaml
# Disable all other MongoDB options
mongodb:
  enabled: false
mongodb-community:
  enabled: false
community-operator:
  enabled: false

# Enable standalone MongoDB
mongodb-standalone:
  enabled: true
  
  image:
    repository: mongo
    tag: "8.0.0"
    pullPolicy: IfNotPresent
  
  auth:
    rootUsername: root
    rootPassword: "dev-password-123"
    database: formsflow
    username: mongodb
    password: "dev-mongo-pass"
  
  # No SSL for development
  tls:
    enabled: false
  
  storage:
    size: 8Gi
    storageClass: "standard"
  
  resources:
    requests:
      memory: "256Mi"
      cpu: "200m"
    limits:
      memory: "512Mi"
      cpu: "500m"
```

**Service Access:**
- **Connection String:** `mongodb://mongodb:dev-mongo-pass@<release-name>-mongodb:27017/formsflow?authSource=admin`

### Option B: Replica Set (Multi-Instance - Production)

**Use Case:** Production, high availability required

⚠️ **Important:** MongoDB Community Operator requires **MINIMUM 3 members**

**Configuration:**
```yaml
# Disable legacy MongoDB
mongodb:
  enabled: false

# Enable MongoDB Community Operator
community-operator:
  enabled: true

mongodb-community:
  enabled: true
  name: forms-flow-ai-mongodb
  members: 3  # Minimum 3 required
  version: "8.0.0"
  
  auth:
    enabled: true
    database: admin
    username: mongodb
    password: "prod-secure-password-xyz"
    rootPassword: "prod-root-pass-abc"
  
  # SSL/TLS enabled for production
  security:
    tls:
      enabled: true
      certificateKeySecretRef:
        name: mongodb-tls-cert
      caConfigMapRef:
        name: mongodb-tls-ca
  
  storage:
    size: 50Gi
    storageClass: "fast-ssd"
  
  resources:
    requests:
      memory: "1Gi"
      cpu: "500m"
    limits:
      memory: "2Gi"
      cpu: "2000m"
```

**Service Access:**
- **Connection String:** `mongodb://mongodb:password@forms-flow-ai-mongodb-svc:27017/formsflow?replicaSet=forms-flow-ai-mongodb&authSource=admin&tls=true`

### Creating SSL/TLS Certificates for MongoDB

#### Self-Signed Certificate

```bash
# Generate CA
openssl req -new -x509 -days 365 -out mongodb-ca.crt -keyout mongodb-ca.key \
  -subj "/CN=MongoDB CA"

# Generate server certificate
openssl req -newkey rsa:4096 -nodes -out mongodb-server.csr -keyout mongodb-server.key \
  -subj "/CN=mongodb-server"

openssl x509 -req -in mongodb-server.csr -CA mongodb-ca.crt -CAkey mongodb-ca.key \
  -CAcreateserial -out mongodb-server.crt -days 365

# Combine cert and key for MongoDB
cat mongodb-server.crt mongodb-server.key > mongodb.pem

# Create Kubernetes resources
kubectl create secret generic mongodb-tls-cert \
  --from-file=tls.crt=mongodb-server.crt \
  --from-file=tls.key=mongodb-server.key

kubectl create configmap mongodb-tls-ca \
  --from-file=ca.crt=mongodb-ca.crt
```

---

## Keycloak Configuration

### Single Replica (Development)

**Use Case:** Development, testing

**Configuration:**
```yaml
keycloak-official:
  enabled: true
  replicaCount: 1  # Single replica for dev
  
  image:
    registry: quay.io
    repository: keycloak/keycloak
    tag: "26.1.4"
  
  auth:
    adminUser: admin
    adminPassword: "dev-admin-pass"
  
  hostname: "keycloak-dev.local"
  httpRelativePath: "/auth"
  
  # SSL via ingress (self-signed acceptable)
  ingress:
    enabled: true
    hostname: "keycloak-dev.local"
    tls: true
    tlsSecret: ""  # Let cert-manager generate self-signed
    annotations:
      cert-manager.io/cluster-issuer: "selfsigned-issuer"
  
  resources:
    requests:
      memory: "1Gi"
      cpu: "300m"
    limits:
      memory: "2Gi"
      cpu: "700m"
```

### Multiple Replicas (Production)

**Use Case:** Production, high availability

⚠️ **Important:** Keycloak REQUIRES SSL/TLS in production (handles sensitive auth data)

**Configuration:**
```yaml
keycloak-official:
  enabled: true
  replicaCount: 3  # Multiple replicas for HA
  
  image:
    registry: quay.io
    repository: keycloak/keycloak
    tag: "26.1.4"
  
  auth:
    adminUser: admin
    adminPassword: "prod-secure-admin-password"
  
  hostname: "keycloak.production.com"
  httpRelativePath: "/auth"
  
  # SSL via ingress (production certificate required)
  ingress:
    enabled: true
    hostname: "keycloak.production.com"
    tls: true
    tlsSecret: "keycloak-production-tls"  # Valid certificate
    annotations:
      cert-manager.io/cluster-issuer: "letsencrypt-prod"
      nginx.ingress.kubernetes.io/proxy-buffer-size: "300k"
  
  # Database connection
  externalDatabase:
    host: "forms-flow-idm-postgresql-rw"
    port: "5432"
    user: "postgres"
    database: "forms-flow-idm"
    password: "prod-db-password"
  
  resources:
    requests:
      memory: "2Gi"
      cpu: "500m"
    limits:
      memory: "3Gi"
      cpu: "1000m"
```

### SSL/TLS Certificate for Keycloak

#### Using cert-manager with Let's Encrypt (Production)

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: keycloak-production-tls
spec:
  secretName: keycloak-production-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
    - keycloak.production.com
```

#### Self-Signed for Development

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: selfsigned-issuer
spec:
  selfSigned: {}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: keycloak-dev-tls
spec:
  secretName: keycloak-dev-tls
  issuerRef:
    name: selfsigned-issuer
    kind: ClusterIssuer
  dnsNames:
    - keycloak-dev.local
```

---

## Complete Environment Examples

### Development Environment Values

```yaml
# values-dev.yaml

# PostgreSQL - Single instance, no SSL
cloudnative-pg:
  enabled: true
  cluster:
    instances: 1
    certificates: {}
    backup:
      enabled: false

# MongoDB - Standalone, no SSL
mongodb:
  enabled: false
mongodb-standalone:
  enabled: true
  tls:
    enabled: false

# Keycloak - Single replica, self-signed SSL
keycloak-official:
  enabled: true
  replicaCount: 1
  ingress:
    tls: true
    annotations:
      cert-manager.io/cluster-issuer: "selfsigned-issuer"
```

### Production Environment Values

```yaml
# values-production.yaml

# PostgreSQL - HA with SSL
cloudnative-pg:
  enabled: true
  cluster:
    instances: 3
    certificates:
      serverCASecret: "postgresql-server-ca"
      serverTLSSecret: "postgresql-server-tls"
      clientCASecret: "postgresql-client-ca"
    backup:
      enabled: true
      destinationPath: "s3://prod-backups/postgresql/"

# MongoDB - Replica set with SSL
mongodb:
  enabled: false
community-operator:
  enabled: true
mongodb-community:
  enabled: true
  members: 3
  security:
    tls:
      enabled: true
      certificateKeySecretRef:
        name: mongodb-tls-cert

# Keycloak - HA with production SSL
keycloak-official:
  enabled: true
  replicaCount: 3
  ingress:
    tls: true
    tlsSecret: "keycloak-production-tls"
    annotations:
      cert-manager.io/cluster-issuer: "letsencrypt-prod"
```

---

## Migration from Bitnami

### If You Currently Have Single Instance

**From:** Bitnami with 1 replica/instance
**To:** Standalone/Single instance configurations

```bash
# PostgreSQL - Already supports single instance
helm upgrade forms-flow-ai charts/forms-flow-ai \
  --set postgresql-ha.enabled=false \
  --set cloudnative-pg.enabled=true \
  --set cloudnative-pg.cluster.instances=1

# MongoDB - Use standalone template
helm upgrade forms-flow-ai charts/forms-flow-ai \
  --set mongodb.enabled=false \
  --set mongodb-standalone.enabled=true
```

### If You Currently Have HA Setup

**From:** Bitnami with 3+ replicas
**To:** HA configurations with SSL

```bash
# PostgreSQL - Multi-instance with SSL
helm upgrade forms-flow-ai charts/forms-flow-ai \
  --set postgresql-ha.enabled=false \
  --set cloudnative-pg.enabled=true \
  --set cloudnative-pg.cluster.instances=3 \
  -f values-production-ssl.yaml

# MongoDB - Replica set with SSL
helm upgrade forms-flow-ai charts/forms-flow-ai \
  --set mongodb.enabled=false \
  --set community-operator.enabled=true \
  --set mongodb-community.enabled=true \
  --set mongodb-community.members=3 \
  -f values-production-ssl.yaml
```

---

## Troubleshooting

### MongoDB Community Operator Error: "requires minimum 3 members"

**Error:**
```
MongoDB Community Operator requires minimum 3 members for replica sets. 
For single-instance deployments, use mongodb-standalone
```

**Solution:**
Either increase members to 3 or use standalone:
```yaml
# Option 1: Use standalone for single instance
mongodb-community:
  enabled: false
mongodb-standalone:
  enabled: true

# Option 2: Increase to 3 members
mongodb-community:
  enabled: true
  members: 3
```

### SSL Certificate Not Found

**Error:**
```
Secret "postgresql-server-tls" not found
```

**Solution:**
Create the certificate secret before deploying, or disable SSL:
```yaml
# Disable SSL
cloudnative-pg:
  cluster:
    certificates: {}
```

### Keycloak Not Accessible (SSL Issues)

**Error:**
```
HTTP 502 Bad Gateway
```

**Solution:**
1. Verify ingress has valid TLS secret
2. Check cert-manager certificate status:
```bash
kubectl get certificate
kubectl describe certificate keycloak-tls
```

---

## Best Practices

### Development
- ✅ Single instances acceptable
- ✅ Self-signed SSL certificates OK
- ✅ Disable backups to save resources
- ✅ Use lower resource limits
- ⚠️ Never use production passwords

### Production
- ✅ Always use 3+ instances for databases
- ✅ Always enable SSL/TLS with valid certificates
- ✅ Enable automated backups
- ✅ Use appropriate resource limits
- ✅ Use strong, unique passwords
- ✅ Regular security audits
- ⚠️ Test failover procedures regularly

---

## Quick Reference

### PostgreSQL Instances
- **Dev:** `instances: 1`, no SSL
- **Prod:** `instances: 3`, SSL required

### MongoDB Deployment
- **Dev:** `mongodb-standalone.enabled: true`
- **Prod:** `mongodb-community.enabled: true, members: 3`, SSL required

### Keycloak Replicas
- **Dev:** `replicaCount: 1`, self-signed SSL
- **Prod:** `replicaCount: 3`, valid SSL certificate

### SSL/TLS
- **Dev:** Optional, self-signed acceptable
- **Prod:** Mandatory, valid certificates required


