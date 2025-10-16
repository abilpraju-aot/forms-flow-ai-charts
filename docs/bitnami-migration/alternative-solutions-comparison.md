# Bitnami Migration - Alternative Solutions Comparison

## Executive Summary

This document provides a comprehensive comparison of alternative container images to replace Bitnami images for PostgreSQL, MongoDB, and Keycloak. Each option is evaluated based on cost, features, complexity, and long-term viability.

**Recommendations:**
- **PostgreSQL:** CloudNativePG Operator
- **MongoDB:** MongoDB Community Kubernetes Operator
- **Keycloak:** Official Keycloak Image (quay.io/keycloak/keycloak)

---

## 1. PostgreSQL Comparison

### Current State
- **Image:** `bitnami/postgresql-repmgr:17.4.0-debian-12-r14`
- **Chart:** `postgresql-ha` from Bitnami (version 15.3.11)
- **Features:** High availability with Repmgr, Pgpool load balancing, 3 replicas
- **Use Case:** Primary database for forms-flow-api, forms-flow-bpm, forms-flow-admin, forms-flow-analytics

### Option A: Official PostgreSQL Image

**Image:** `postgres:17.2` or `postgres:16.6`

**Pros:**
- ✓ Free and open-source
- ✓ Official Docker image, directly from PostgreSQL team
- ✓ Extensive documentation and community support
- ✓ Lightweight and minimal footprint
- ✓ Regular security updates
- ✓ Industry standard

**Cons:**
- ✗ No built-in high availability
- ✗ Manual replication setup required
- ✗ No automated failover
- ✗ Need to implement Pgpool separately
- ✗ No built-in backup/restore automation
- ✗ Requires significant custom configuration

**Cost:** Free

**Migration Complexity:** High
- Need to rebuild HA architecture from scratch
- Custom StatefulSet with init containers for replication
- Separate Pgpool deployment required
- Complex failover scripting

**Resource Requirements:**
- CPU: ~300-500m per replica
- Memory: ~512Mi-1Gi per replica
- Storage: Same as current (8Gi per replica)

**Recommendation:** Not recommended due to high complexity and lack of HA features

---

### Option B: CloudNativePG Operator ⭐ RECOMMENDED

**Image:** `ghcr.io/cloudnative-pg/postgresql:17.2`

**Pros:**
- ✓ Free and open-source (Apache 2.0 license)
- ✓ Kubernetes-native design (operator pattern)
- ✓ Built-in high availability with automated failover
- ✓ Automated backup and restore (supports multiple backends: S3, Azure, GCS)
- ✓ Point-in-time recovery (PITR)
- ✓ Connection pooling built-in (PgBouncer)
- ✓ Declarative configuration via CRDs
- ✓ Rolling updates with zero downtime
- ✓ Excellent monitoring integration (Prometheus metrics)
- ✓ Active development and community
- ✓ CNCF Sandbox project
- ✓ Replica management (read replicas, synchronous replication)

**Cons:**
- ✗ Requires operator installation (one-time setup)
- ✗ Learning curve for operator concepts
- ✗ Different configuration approach than Helm values

**Cost:** Free

**Migration Complexity:** Medium
- Install CloudNativePG operator (simple Helm chart)
- Create Cluster CRD with similar configuration
- Migrate data using logical backup/restore or pg_dump
- Update connection strings (simplified, single service)

**Resource Requirements:**
- Operator: CPU: 100m, Memory: 256Mi
- Per replica: CPU: 300-500m, Memory: 512Mi-1Gi
- Storage: Same as current (8Gi per replica)

**Configuration Example:**
```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: forms-flow-ai-postgresql
spec:
  instances: 3
  postgresql:
    parameters:
      max_connections: "200"
  storage:
    size: 8Gi
  bootstrap:
    initdb:
      database: forms-flow-ai
      owner: postgres
```

**Recommendation:** ⭐ **HIGHLY RECOMMENDED** - Best balance of features, ease of use, and Kubernetes-native design

---

### Option C: Percona PostgreSQL Operator

**Image:** Percona Distribution for PostgreSQL Operator

**Pros:**
- ✓ Free and open-source
- ✓ Enterprise-grade features
- ✓ Built-in high availability (Patroni)
- ✓ Automated backups (pgBackRest)
- ✓ Connection pooling (Pgpool or PgBouncer)
- ✓ Commercial support available (optional)
- ✓ Good documentation

**Cons:**
- ✗ Heavier footprint than CloudNativePG
- ✗ More complex configuration
- ✗ Requires operator installation
- ✗ Less active community than official PostgreSQL or CloudNativePG
- ✗ Additional components (Patroni, pgBackRest separate pods)

**Cost:** Free (commercial support optional, ~$5000+/year if needed)

**Migration Complexity:** Medium-High
- Install Percona operator
- Configure PerconaPostgreSQL CRD
- Multiple components to configure
- More moving parts

**Resource Requirements:**
- Operator: CPU: 200m, Memory: 512Mi
- Per replica: CPU: 500m-1000m, Memory: 1Gi-2Gi
- Additional pods for Patroni and pgBackRest
- Storage: Same as current plus backup storage

**Recommendation:** Good option if commercial support is needed, but heavier than CloudNativePG

---

### PostgreSQL Comparison Matrix

| Feature | Official Image | CloudNativePG ⭐ | Percona Operator |
|---------|---------------|-----------------|------------------|
| **Cost** | Free | Free | Free (support optional) |
| **HA Built-in** | ❌ | ✅ | ✅ |
| **Automated Failover** | ❌ | ✅ | ✅ |
| **Backup/Restore** | Manual | Automated | Automated |
| **PITR** | Manual | ✅ | ✅ |
| **Connection Pooling** | Manual | Built-in | Built-in |
| **K8s Native** | ❌ | ✅ | ✅ |
| **Resource Footprint** | Low | Low-Medium | Medium-High |
| **Complexity** | High | Medium | Medium-High |
| **Community Support** | Excellent | Good | Moderate |
| **Migration Effort** | High | Medium | Medium-High |
| **Maintenance** | High | Low | Medium |

**Final Recommendation:** **CloudNativePG** - Provides the best combination of features, simplicity, and Kubernetes-native operations without additional cost.

---

## 2. MongoDB Comparison

### Current State
- **Image:** `bitnami/mongodb:8.0.6-debian-12-r1`
- **Chart:** `mongodb` from Bitnami (version 16.5.0)
- **Features:** Replica set with 3 nodes, authentication enabled
- **Use Case:** Forms storage for forms-flow-forms service

### Option A: Official MongoDB Image

**Image:** `mongo:8.0` or `mongo:7.0`

**Pros:**
- ✓ Free (Community Edition)
- ✓ Official Docker image
- ✓ Well-documented
- ✓ Regular updates
- ✓ Lightweight
- ✓ Industry standard

**Cons:**
- ✗ No built-in HA in Community Edition
- ✗ Manual replica set configuration required
- ✗ No automated failover management
- ✗ Complex StatefulSet setup
- ✗ Manual backup/restore procedures
- ✗ No operator convenience

**Cost:** Free

**Migration Complexity:** Medium
- Create custom StatefulSet with proper init containers
- Configure replica set initialization scripts
- Manual replica set member management
- Custom backup scripts

**Resource Requirements:**
- CPU: ~300-500m per replica
- Memory: ~512Mi-1Gi per replica
- Storage: 8Gi per replica

**Recommendation:** Viable but requires significant manual configuration

---

### Option B: Percona MongoDB Operator

**Image:** Percona Server for MongoDB (via operator)

**Pros:**
- ✓ Free and open-source
- ✓ Drop-in replacement for MongoDB
- ✓ Kubernetes-native operator
- ✓ Built-in high availability
- ✓ Automated backups (supports S3, Azure, GCS)
- ✓ Point-in-time recovery
- ✓ Sharding support
- ✓ Commercial support available (optional)
- ✓ Enhanced security features
- ✓ Performance improvements

**Cons:**
- ✗ Operator overhead
- ✗ Different brand (though compatible)
- ✗ Slightly larger footprint than official
- ✗ Learning curve

**Cost:** Free (commercial support ~$10,000+/year if needed)

**Migration Complexity:** Medium
- Install Percona operator
- Create PerconaServerMongoDB CRD
- Data migration via dump/restore
- Test compatibility

**Resource Requirements:**
- Operator: CPU: 200m, Memory: 512Mi
- Per replica: CPU: 500m, Memory: 512Mi-1Gi
- Storage: 8Gi per replica + backup storage

**Recommendation:** Excellent choice if enterprise features or support are desired

---

### Option C: MongoDB Community Kubernetes Operator ⭐ RECOMMENDED

**Image:** MongoDB Community Edition (via official operator)

**Pros:**
- ✓ Free and official from MongoDB
- ✓ Kubernetes-native operator pattern
- ✓ Automated replica set management
- ✓ Built-in failover
- ✓ Simple declarative configuration
- ✓ TLS/authentication automation
- ✓ Official MongoDB support through community
- ✓ Regular updates aligned with MongoDB releases
- ✓ Good documentation

**Cons:**
- ✗ Basic features compared to Enterprise Operator
- ✗ No built-in backup automation (need separate solution)
- ✗ No sharding support in Community Operator
- ✗ Operator installation required

**Cost:** Free

**Migration Complexity:** Medium-Low
- Install MongoDB Community Operator (simple)
- Create MongoDBCommunity CRD
- Data migration via mongodump/mongorestore
- Similar configuration to current setup

**Resource Requirements:**
- Operator: CPU: 100m, Memory: 256Mi
- Per replica: CPU: 300-500m, Memory: 512Mi-1Gi
- Storage: 8Gi per replica

**Configuration Example:**
```yaml
apiVersion: mongodbcommunity.mongodb.com/v1
kind: MongoDBCommunity
metadata:
  name: forms-flow-ai-mongodb
spec:
  members: 3
  type: ReplicaSet
  version: "8.0.0"
  security:
    authentication:
      modes: ["SCRAM"]
  users:
    - name: mongodb
      db: formsflow
      passwordSecretRef:
        name: mongodb-password
      roles:
        - name: readWrite
          db: formsflow
```

**Recommendation:** ⭐ **RECOMMENDED** - Official, free, provides necessary HA features with minimal overhead

---

### MongoDB Comparison Matrix

| Feature | Official Image | Percona Operator | MongoDB Community ⭐ |
|---------|---------------|------------------|---------------------|
| **Cost** | Free | Free (support optional) | Free |
| **Official MongoDB** | ✅ | Compatible | ✅ |
| **HA Built-in** | ❌ | ✅ | ✅ |
| **Automated Failover** | Manual | ✅ | ✅ |
| **Backup/Restore** | Manual | Automated | Manual/External |
| **K8s Native** | ❌ | ✅ | ✅ |
| **Resource Footprint** | Low | Medium | Low-Medium |
| **Complexity** | Medium | Medium | Medium-Low |
| **Migration Effort** | Medium | Medium | Medium-Low |
| **Sharding Support** | Manual | ✅ | ❌ |
| **Enterprise Features** | ❌ | ✅ | ❌ |

**Final Recommendation:** **MongoDB Community Kubernetes Operator** - Official solution with good balance of features and simplicity. If enterprise features (automated backups, sharding) are needed later, Percona is a good alternative.

---

## 3. Keycloak Comparison

### Current State
- **Image:** `bitnami/keycloak:26.1.4-debian-12-r2`
- **Chart:** `keycloak` from Bitnami (version 24.5.0)
- **Features:** Custom themes, realm import, provider installations
- **Use Case:** Identity and access management for all forms-flow services

### Option A: Official Keycloak Image ⭐ RECOMMENDED

**Image:** `quay.io/keycloak/keycloak:26.1.4`

**Pros:**
- ✓ Free and open-source
- ✓ Official image from Keycloak team
- ✓ Latest features available first
- ✓ Best documentation
- ✓ Direct community support
- ✓ Regular security updates
- ✓ Optimized build
- ✓ Industry standard

**Cons:**
- ✗ Different directory structure (`/opt/keycloak` vs `/opt/bitnami/keycloak`)
- ✗ Different environment variable names
- ✗ Need to create own Helm templates
- ✗ No built-in chart (need custom deployment)

**Cost:** Free

**Migration Complexity:** Medium
- Create new Deployment and Service templates
- Update volume mount paths
- Adjust environment variables
- Update init container paths
- Test realm import and themes
- Minimal architectural changes

**Key Path Changes:**
- Themes: `/opt/bitnami/keycloak/themes` → `/opt/keycloak/themes`
- Providers: `/opt/bitnami/keycloak/providers` → `/opt/keycloak/providers`
- Import: `/opt/bitnami/keycloak/data/import` → `/opt/keycloak/data/import`

**Environment Variable Changes:**
- `KEYCLOAK_ADMIN_USER` → `KC_ADMIN` or `KEYCLOAK_ADMIN`
- `KEYCLOAK_ADMIN_PASSWORD` → `KC_ADMIN_PASSWORD` or `KEYCLOAK_ADMIN_PASSWORD`
- Command structure: `kc.sh start` vs bitnami scripts

**Resource Requirements:**
- CPU: 500-700m (similar to current)
- Memory: 2-3Gi (similar to current)
- Storage: Minimal (themes/providers)

**Recommendation:** ⭐ **RECOMMENDED** - Direct replacement, official support, future-proof

---

### Option B: Keycloak Operator

**Image:** Official Keycloak (managed by Keycloak Operator)

**Pros:**
- ✓ Free and open-source
- ✓ Kubernetes-native management
- ✓ Automated upgrades and rollbacks
- ✓ Declarative configuration via CRDs
- ✓ TLS certificate management
- ✓ Database management
- ✓ Official from Keycloak team

**Cons:**
- ✗ Operator overhead
- ✗ Complete redesign of deployment
- ✗ Different configuration paradigm
- ✗ Theme and provider management more complex
- ✗ Realm import requires different approach
- ✗ Higher learning curve

**Cost:** Free

**Migration Complexity:** High
- Install Keycloak Operator
- Redesign configuration as Keycloak CRD
- Adapt realm import strategy
- Rework theme/provider installation
- Complete architectural change

**Resource Requirements:**
- Operator: CPU: 100m, Memory: 256Mi
- Keycloak: CPU: 500-700m, Memory: 2-3Gi
- Additional complexity overhead

**Recommendation:** Not recommended for this migration due to complexity; consider for future major refactoring

---

### Keycloak Comparison Matrix

| Feature | Official Image ⭐ | Keycloak Operator |
|---------|------------------|-------------------|
| **Cost** | Free | Free |
| **Official** | ✅ | ✅ |
| **Latest Features** | ✅ | ✅ |
| **K8s Native** | Manual | ✅ |
| **Resource Footprint** | Medium | Medium+ |
| **Complexity** | Medium | High |
| **Migration Effort** | Medium | High |
| **Custom Themes** | ✅ Easy | ⚠️ Complex |
| **Realm Import** | ✅ Easy | ⚠️ Different |
| **Flexibility** | High | Medium |
| **Automated Mgmt** | Manual | ✅ |

**Final Recommendation:** **Official Keycloak Image** - Direct replacement with minimal architectural changes, full feature compatibility, and easier migration path.

---

## Overall Migration Strategy Recommendation

### Recommended Stack

1. **PostgreSQL:** CloudNativePG Operator
   - Best K8s-native HA solution
   - Minimal operational overhead
   - Excellent features-to-complexity ratio

2. **MongoDB:** MongoDB Community Kubernetes Operator
   - Official solution
   - Adequate HA features
   - Simplest migration path

3. **Keycloak:** Official Keycloak Image
   - Direct Bitnami replacement
   - Full feature compatibility
   - Straightforward migration

### Cost Summary

**Current Cost:** $0 (but at risk after Sept 28, 2025)

**Proposed Cost:** $0 (all free, open-source solutions)

**Optional Commercial Support (if desired):**
- CloudNativePG: Community support only
- Percona PostgreSQL: ~$5,000-10,000/year
- Percona MongoDB: ~$10,000-15,000/year
- Keycloak: Red Hat SSO support if needed

**Recommendation:** Start with free community-supported options. Evaluate commercial support after 6-12 months if needed.

### Risk Assessment

**Low Risk:**
- All solutions are production-grade
- Active communities and maintenance
- Clear migration paths
- Full feature parity or enhancement

**Mitigation:**
- Comprehensive testing in dev/staging
- Phased rollout approach
- Maintain rollback capability
- Document all configuration changes

### Next Steps

1. Review and approve recommendations
2. Begin PostgreSQL migration implementation
3. Proceed with MongoDB migration
4. Complete Keycloak migration
5. Comprehensive testing
6. Staged deployment (dev → staging → production)


