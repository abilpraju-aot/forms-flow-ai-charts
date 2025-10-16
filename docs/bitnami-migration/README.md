# Bitnami Image Migration Documentation

## Overview

This directory contains complete documentation for migrating forms-flow-ai-charts from Bitnami container images to official/community-supported alternatives before the September 28, 2025 deadline.

**Migration Status:** Implementation Complete ✓

**Target Deadline:** September 28, 2025

---

## Quick Links

### Planning & Analysis
- [**Alternative Solutions Comparison**](alternative-solutions-comparison.md) - Detailed comparison of migration options
- [**Stakeholder Communication**](stakeholder-communication.md) - Communication templates and customer impact

### Implementation
- [**Migration Guide**](migration-guide.md) - Step-by-step migration instructions
- [**Single Instance & SSL Guide**](SINGLE_INSTANCE_AND_SSL_GUIDE.md) - ⭐ **NEW:** Configuration for dev/prod with SSL/TLS
- [**Deployment Runbook**](deployment-runbook.md) - Production deployment procedures
- [**Testing Guide**](testing-guide.md) - Comprehensive testing procedures
- [**Rollback Procedures**](rollback-procedures.md) - Emergency rollback instructions

### Reference
- [**Main Plan**](../../bitnami-image-migration.plan.md) - Complete migration plan with timeline
- **Helm Charts** - Updated chart files in `charts/` directory

---

## Document Index

| Document | Purpose | Audience | When to Use |
|----------|---------|----------|-------------|
| [alternative-solutions-comparison.md](alternative-solutions-comparison.md) | Comparison of image alternatives with recommendations | Technical leadership, architects | During planning and decision-making |
| [stakeholder-communication.md](stakeholder-communication.md) | Communication templates for internal/external stakeholders | Project managers, DevOps leads | When notifying teams and customers |
| [migration-guide.md](migration-guide.md) | Detailed step-by-step migration instructions | DevOps engineers, DBAs | During actual migration execution |
| [deployment-runbook.md](deployment-runbook.md) | Production deployment procedures with checklists | Deployment team, on-call engineers | During production deployment |
| [testing-guide.md](testing-guide.md) | Comprehensive testing procedures and scripts | QA engineers, DevOps | During all testing phases |
| [rollback-procedures.md](rollback-procedures.md) | Emergency rollback instructions | On-call engineers, incident response | Only if migration issues occur |

---

## Migration Summary

### What Changed

**PostgreSQL:**
- **From:** Bitnami PostgreSQL-HA chart (`bitnami/postgresql-repmgr:17.4.0`)
- **To:** CloudNativePG Operator (`ghcr.io/cloudnative-pg/postgresql:17.2`)
- **Benefits:** Better Kubernetes integration, automated backups, simplified operations
- **Flexibility:** Single instance (dev/test) or multi-instance HA (production)
- **SSL/TLS:** Optional certificates configuration for production

**MongoDB:**
- **From:** Bitnami MongoDB chart (`bitnami/mongodb:8.0.6`)
- **To:** Two options available:
  - MongoDB Community Operator (HA replica set, 3+ members)
  - MongoDB Standalone (single instance for dev/test)
- **Benefits:** Official support, automated replica set management, better HA
- **Flexibility:** Choose between HA (3+ members) or standalone (1 member)
- **SSL/TLS:** Optional certificates configuration for production

**Keycloak:**
- **From:** Bitnami Keycloak chart (`bitnami/keycloak:26.1.4`)
- **To:** Official Keycloak image (`quay.io/keycloak/keycloak:26.1.4`)
- **Benefits:** Official image, latest features, simplified deployment
- **Flexibility:** Single replica (dev) or multi-replica HA (production)
- **SSL/TLS:** Always enabled via ingress (mandatory for production)

### Key Benefits

1. **Cost Savings:** All new solutions are free and open-source
2. **Future-Proof:** No dependency on Bitnami's paid offerings
3. **Better Integration:** Kubernetes-native operators provide better integration
4. **Enhanced Features:** Improved HA, automated backups, better monitoring
5. **Official Support:** Direct community support from project maintainers

### Migration Phases

| Phase | Component | Status | Timeline |
|-------|-----------|--------|----------|
| 1 | Analysis & Planning | ✓ Complete | Week 1-2 |
| 2 | Implementation | ✓ Complete | Week 3-5 |
| 3 | Dev Testing | Pending | Week 6-7 |
| 4 | Staging Deployment | Pending | Week 8 |
| 5 | Production Rollout | Pending | Week 9-10 |
| 6 | Documentation | In Progress | Week 11 |

---

## Quick Start Guides

### For DevOps Engineers

1. **Read First:**
   - [Alternative Solutions Comparison](alternative-solutions-comparison.md) - Understand what changed and why
   - [Migration Guide](migration-guide.md) - Step-by-step instructions

2. **Before Migration:**
   - Review [Deployment Runbook](deployment-runbook.md) pre-deployment checklist
   - Test in dev environment using [Testing Guide](testing-guide.md)

3. **During Migration:**
   - Follow [Deployment Runbook](deployment-runbook.md) phase by phase
   - Keep [Rollback Procedures](rollback-procedures.md) ready

4. **After Migration:**
   - Complete all validation in [Testing Guide](testing-guide.md)
   - Monitor for 24-48 hours minimum

### For Project Managers

1. **Read First:**
   - [Alternative Solutions Comparison](alternative-solutions-comparison.md) - Executive summary
   - [Stakeholder Communication](stakeholder-communication.md) - Communication templates

2. **Key Actions:**
   - Send notifications using templates in stakeholder-communication.md
   - Coordinate maintenance windows
   - Track progress against timeline in main plan

3. **Risk Management:**
   - Review rollback criteria in [Rollback Procedures](rollback-procedures.md)
   - Ensure backup procedures tested
   - Verify team training completed

### For DBAs

1. **Read First:**
   - [Migration Guide](migration-guide.md) - PostgreSQL and MongoDB sections
   - [Testing Guide](testing-guide.md) - Database validation procedures

2. **Key Responsibilities:**
   - Verify backup and restore procedures
   - Validate data integrity after migration
   - Monitor database performance metrics

3. **Reference:**
   - New PostgreSQL service names in migration guide
   - Connection string formats
   - Backup configuration examples

---

## Implementation Files

### Updated Helm Charts

**forms-flow-ai:**
```
charts/forms-flow-ai/
├── Chart.yaml                                    # Updated dependencies
├── values.yaml                                   # Added new configurations
└── templates/
    ├── cloudnative-pg-cluster.yaml              # NEW: PostgreSQL cluster
    ├── cloudnative-pg-secrets.yaml              # NEW: PostgreSQL secrets
    ├── cloudnative-pg-pooler.yaml               # NEW: Connection pooler
    └── mongodb-community.yaml                    # NEW: MongoDB replica set
```

**forms-flow-idm:**
```
charts/forms-flow-idm/
├── Chart.yaml                                    # Updated dependencies
├── values.yaml                                   # Added new configurations
└── templates/
    ├── _helpers.tpl                              # NEW: Template helpers
    ├── keycloak-deployment.yaml                  # NEW: Keycloak deployment
    ├── keycloak-service.yaml                     # NEW: Keycloak service
    ├── keycloak-ingress.yaml                     # NEW: Keycloak ingress
    ├── keycloak-secrets.yaml                     # NEW: Keycloak secrets
    ├── keycloak-serviceaccount.yaml              # NEW: Service account
    └── cloudnative-pg-cluster.yaml               # NEW: PostgreSQL cluster
```

### Configuration Changes

Key configuration changes in `values.yaml`:

```yaml
# Enable new solutions
cloudnative-pg:
  enabled: true

mongodb-community:
  enabled: true

keycloak-official:
  enabled: true

# Disable legacy
postgresql-ha:
  enabled: false

mongodb:
  enabled: false

keycloak:
  enabled: false
```

---

## Migration Workflow

### Standard Migration Path

```mermaid
graph TD
    A[Planning Phase] --> B[Dev Testing]
    B --> C{Tests Pass?}
    C -->|No| D[Fix Issues]
    D --> B
    C -->|Yes| E[Staging Deployment]
    E --> F{Staging Stable?}
    F -->|No| G[Rollback & Fix]
    G --> B
    F -->|Yes| H[Production Deployment]
    H --> I[Monitoring]
    I --> J{Issues?}
    J -->|Yes| K{Critical?}
    K -->|Yes| L[Emergency Rollback]
    K -->|No| M[Fix Forward]
    J -->|No| N[Complete]
```

### Rollback Decision Tree

```
Issue Detected
    │
    ├─ P1 (Critical) → Immediate Rollback
    │
    ├─ P2 (High) → Attempt Quick Fix (15 min)
    │   ├─ Fixed → Continue
    │   └─ Not Fixed → Rollback
    │
    ├─ P3 (Medium) → Attempt Fix (1 hour)
    │   ├─ Fixed → Continue
    │   └─ Not Fixed → Rollback
    │
    └─ P4 (Low) → Document & Fix Later
```

---

## Prerequisites

### Required Software

- Helm 3.8+
- kubectl 1.23+
- PostgreSQL client (psql) 14+
- MongoDB client (mongosh) 6.0+

### Required Access

- Kubernetes cluster admin access
- Helm chart repository access
- Backup storage access
- Container registry access

### Required Operators

Install before migration:

```bash
# CloudNativePG Operator
helm repo add cnpg https://cloudnative-pg.github.io/charts
helm install cnpg cnpg/cloudnative-pg -n cnpg-system --create-namespace

# MongoDB Community Operator
helm repo add mongodb https://mongodb.github.io/helm-charts
helm install community-operator mongodb/community-operator -n mongodb --create-namespace
```

---

## Environment-Specific Notes

### Development Environment

- Lower resource requirements acceptable
- Can test rollback procedures safely
- Faster iteration on fixes
- Backup retention: 7 days

### Staging Environment

- Must mirror production configuration
- Full resource allocation
- Complete testing required
- 48-hour stability monitoring
- Backup retention: 30 days

### Production Environment

- Maximum resource allocation
- Redundancy and HA critical
- Comprehensive monitoring required
- Maintenance window coordination
- Backup retention: 90 days
- Multiple backup copies (on-site + off-site)

---

## Success Criteria

### Technical Success

- [ ] All pods running and healthy
- [ ] All databases migrated with zero data loss
- [ ] All services responding correctly
- [ ] Performance meets or exceeds baseline
- [ ] Backup and restore procedures working
- [ ] Monitoring and alerting functional
- [ ] No critical errors in logs

### Business Success

- [ ] No user-reported issues
- [ ] Downtime within acceptable window
- [ ] All critical workflows functioning
- [ ] Customer satisfaction maintained
- [ ] Cost savings realized
- [ ] Team confidence in new architecture

---

## Support & Resources

### Internal Contacts

- **DevOps Team:** devops@organization.com
- **DBA Team:** dba@organization.com
- **Support:** support@organization.com
- **Emergency:** [On-call phone]

### External Resources

- **CloudNativePG:** https://cloudnative-pg.io/documentation/
- **MongoDB Community Operator:** https://github.com/mongodb/mongodb-kubernetes-operator
- **Official Keycloak:** https://www.keycloak.org/documentation

### Community Support

- **CloudNativePG Slack:** https://cloudnativepg.slack.com
- **MongoDB Forums:** https://www.mongodb.com/community/forums/
- **Keycloak Mailing List:** https://www.keycloak.org/community.html

---

## Troubleshooting Quick Reference

### PostgreSQL Issues

**Cluster not starting:**
```bash
kubectl describe cluster forms-flow-ai-postgresql -n <namespace>
kubectl logs -n cnpg-system -l app.kubernetes.io/name=cloudnative-pg
```

**Replication lag:**
```bash
kubectl exec -n <namespace> <primary-pod> -- \
  psql -U postgres -c "SELECT * FROM pg_stat_replication;"
```

### MongoDB Issues

**Replica set not forming:**
```bash
kubectl logs -n mongodb -l app.kubernetes.io/name=mongodb-kubernetes-operator
kubectl describe mongodbcommunity forms-flow-ai-mongodb -n <namespace>
```

**Authentication failures:**
```bash
kubectl get secret forms-flow-ai-mongodb-password -n <namespace> -o yaml
```

### Keycloak Issues

**Themes not loading:**
```bash
kubectl exec -n <namespace> <keycloak-pod> -- ls -la /opt/keycloak/themes
kubectl logs -n <namespace> <keycloak-pod> -c formsflow-themes
```

**Database connection failed:**
```bash
kubectl logs -n <namespace> <keycloak-pod> | grep -i database
kubectl exec -n <namespace> <keycloak-pod> -- \
  psql -h forms-flow-idm-postgresql-rw -U postgres -d forms-flow-idm -c "SELECT 1;"
```

---

## Version History

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2025-10-16 | DevOps Team | Initial implementation complete |
| 0.9 | 2025-10-10 | DevOps Team | Documentation created |
| 0.5 | 2025-10-05 | DevOps Team | Comparison analysis completed |
| 0.1 | 2025-10-01 | DevOps Team | Project initiated |

---

## License

Copyright 2025 AppsOnTime-Technologies

Licensed under the Apache License, Version 2.0. See the main repository LICENSE file for details.

---

## Feedback

Questions or suggestions? Please contact:
- DevOps Team: devops@organization.com
- Create an issue in the repository
- Slack: #forms-flow-devops


