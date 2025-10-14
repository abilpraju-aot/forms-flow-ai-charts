# Custom Database Configuration Support - Quick Answer

## ✅ YES - Full Support for Custom Database Configuration

The Patroni-based PostgreSQL HA implementation **fully supports** custom database configurations, including:

1. **External Database Support** ✅
2. **Managed (Built-in) Database** ✅  
3. **Hybrid Configurations** ✅

---

## How It Works

### Option 1: Use Built-in Patroni HA Database (Default)

```yaml
postgresql-ha:
  enabled: true  # Deploy Patroni PostgreSQL cluster
  postgresql:
    database: "my-custom-db"
    username: "my-user"
    password: "my-password"
```

### Option 2: Use External/Custom Database

```yaml
postgresql-ha:
  enabled: false  # Don't deploy Patroni - use external database
```

Then configure each service to point to your custom database:

#### For forms-flow-api:
```yaml
database:
  username: "custom-user"
  password: "custom-password"
  dbName: "custom-forms-flow-api"
  host: "your-custom-db.example.com"
  port: 5432
```

#### For forms-flow-idm:
```yaml
keycloak:
  externalDatabase:
    host: "your-custom-db.example.com"
    port: 5432
    user: "custom-user"
    database: "custom-keycloak-db"
    password: "custom-password"
```

#### For forms-flow-bpm:
```yaml
database:
  username: "custom-user"
  password: "custom-password"
  jdbcUrl: "jdbc:postgresql://your-custom-db.example.com:5432/custom-bpm-db"
  databaseName: "custom-bpm-db"
```

#### For forms-flow-analytics:
```yaml
database:
  username: "custom-user"
  password: "custom-password"
  servicename: "your-custom-db.example.com"
  port: 5432
  dbName: "custom-analytics-db"
```

---

## What Was Changed to Support This

### 1. Added `enabled` Flag

**File**: `charts/postgresql-patroni/values.yaml`

```yaml
## @param enabled Enable/disable the PostgreSQL HA deployment
## Set to false to use an external PostgreSQL database
##
enabled: true
```

### 2. Conditional Template Rendering

All Patroni chart templates now check the `enabled` flag:

```yaml
{{- if .Values.enabled }}
# Template content only renders if enabled is true
{{- end }}
```

**Affected templates**:
- `statefulset.yaml` - PostgreSQL+Patroni pods
- `service.yaml` - PostgreSQL services
- `secret.yaml` - Database credentials
- `configmap.yaml` - Patroni configuration
- `serviceaccount.yaml` - Service account
- `role.yaml` / `rolebinding.yaml` - RBAC
- `etcd-statefulset.yaml` - etcd cluster
- `etcd-service.yaml` - etcd service
- `poddisruptionbudget.yaml` - PDB

### 3. Preserved Application Database Configurations

Each application chart retains its own database configuration:

- **forms-flow-api**: `database.*` values
- **forms-flow-bpm**: `database.*` values
- **forms-flow-analytics**: `database.*` and `redash.database.*` values
- **forms-flow-admin**: `database.*` values
- **forms-flow-idm**: `keycloak.externalDatabase.*` values

---

## Supported Custom Database Scenarios

### ✅ Cloud Managed Databases

```yaml
# AWS RDS
postgresql-ha:
  enabled: false
database:
  host: "mydb.123456.us-east-1.rds.amazonaws.com"
  port: 5432

# Azure Database for PostgreSQL
postgresql-ha:
  enabled: false
database:
  host: "myserver.postgres.database.azure.com"
  port: 5432
  username: "user@myserver"

# Google Cloud SQL
postgresql-ha:
  enabled: false
database:
  host: "10.x.x.x"  # Private IP or Cloud SQL Proxy
  port: 5432
```

### ✅ On-Premise PostgreSQL

```yaml
postgresql-ha:
  enabled: false
database:
  host: "postgres.internal.company.com"
  port: 5432
  username: "formsflow"
  password: "secure-password"
```

### ✅ Existing Kubernetes PostgreSQL

```yaml
postgresql-ha:
  enabled: false
database:
  host: "my-existing-postgres-service"
  port: 5432
```

### ✅ Different Database per Service

```yaml
postgresql-ha:
  enabled: false

# Each service can use a different database
forms-flow-api:
  database:
    host: "api-db.example.com"
    
forms-flow-bpm:
  database:
    jdbcUrl: "jdbc:postgresql://bpm-db.example.com:5432/bpm"
    
forms-flow-analytics:
  database:
    servicename: "analytics-db.example.com"
```

### ✅ Using Kubernetes Secrets

```yaml
postgresql-ha:
  enabled: false

ExternalDatabase:
  ExistingSecretName: "my-db-secret"
  ExistingDatabaseNameKey: "db-name"
  ExistingDatabaseUserNameKey: "db-user"
  ExistingDatabasePasswordKey: "db-password"
```

---

## Quick Comparison

| Feature | Supported | Notes |
|---------|-----------|-------|
| External PostgreSQL | ✅ Yes | Set `postgresql-ha.enabled: false` |
| Cloud Databases (RDS, Azure, GCP) | ✅ Yes | Fully supported |
| On-premise PostgreSQL | ✅ Yes | Any accessible PostgreSQL server |
| Custom database names | ✅ Yes | Configure per service |
| Custom usernames | ✅ Yes | Configure per service |
| Different databases per service | ✅ Yes | Each service independently configurable |
| SSL/TLS connections | ✅ Yes | Configure via connection parameters |
| Connection pooling (PgBouncer) | ✅ Yes | Point services to PgBouncer |
| Read replicas | ✅ Yes | Use replica service or external replicas |
| Secrets from Kubernetes | ✅ Yes | `ExistingSecretName` support |
| ConfigMaps for config | ✅ Yes | `ExistingConfigmapName` support |

---

## Migration Examples

### Scenario 1: Start with Patroni, Move to RDS Later

**Initial deployment:**
```yaml
postgresql-ha:
  enabled: true  # Use Patroni
```

**Later, migrate to RDS:**
```yaml
postgresql-ha:
  enabled: false  # Disable Patroni
database:
  host: "production.rds.amazonaws.com"
  port: 5432
```

### Scenario 2: Start with External, Add Patroni Later

**Initial deployment:**
```yaml
postgresql-ha:
  enabled: false  # Use external DB
database:
  host: "existing-db.example.com"
```

**Later, add Patroni:**
```yaml
postgresql-ha:
  enabled: true  # Deploy Patroni
  # Migrate data, then switch applications
```

---

## Complete Example: Custom Configuration

```yaml
# values.yaml for forms-flow-ai with custom database

# Disable Patroni PostgreSQL HA
postgresql-ha:
  enabled: false

# Custom database for forms-flow-api
database:
  username: "formsflow_api"
  password: "api_secure_password"
  dbName: "production_api"
  host: "postgres-primary.internal.company.com"
  port: 5432

# Custom database for forms-flow-bpm
forms-flow-bpm:
  database:
    username: "formsflow_bpm"
    password: "bpm_secure_password"
    jdbcUrl: "jdbc:postgresql://postgres-primary.internal.company.com:5432/production_bpm"
    databaseName: "production_bpm"

# Custom database for forms-flow-analytics  
forms-flow-analytics:
  database:
    username: "formsflow_analytics"
    password: "analytics_secure_password"
    servicename: "postgres-primary.internal.company.com"
    port: 5432
    dbName: "production_analytics"
  redash:
    database:
      url: "postgresql://formsflow_analytics:analytics_secure_password@postgres-primary.internal.company.com:5432/production_analytics"

# Custom database for forms-flow-admin
forms-flow-admin:
  database:
    username: "formsflow_admin"
    password: "admin_secure_password"
    dbName: "production_admin"
    host: "postgres-primary.internal.company.com"
    port: 5432
```

---

## Answer Summary

**Q: Does the changes support custom database configuration?**

**A: YES - Complete support for:**

1. ✅ **Custom external databases** - Set `postgresql-ha.enabled: false`
2. ✅ **Custom database names** - Configure in each service's `database.*` values
3. ✅ **Custom credentials** - Per-service username/password configuration
4. ✅ **Cloud databases** - AWS RDS, Azure PostgreSQL, Google Cloud SQL
5. ✅ **On-premise databases** - Any accessible PostgreSQL server
6. ✅ **Hybrid setups** - Mix of managed and external databases
7. ✅ **Secrets management** - Kubernetes Secrets integration
8. ✅ **SSL/TLS connections** - Full connection string customization
9. ✅ **Different databases per service** - Each component independently configurable
10. ✅ **Backward compatibility** - All existing configurations still work

**The implementation provides maximum flexibility while maintaining backward compatibility with existing deployments.**

---

## Documentation References

- **External Database Guide**: See `EXTERNAL_DATABASE_CONFIGURATION.md`
- **Migration Guide**: See `PATRONI_MIGRATION_GUIDE.md`
- **Full Summary**: See `SUMMARY.md`
- **Chart README**: See `charts/postgresql-patroni/README.md`

