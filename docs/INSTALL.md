# ZZ_SCM Installation / Deployment

## Prerequisites

- PeopleSoft FSCM 9.2
- PeopleTools 8.57 or higher
- Oracle 19c database
- Access to the PS application designer
- DBA access for DDL execution

## Steps

### 1. Database Objects

Run `sql/ZZ_SCM_TABLES.sql` as the SYSADM schema owner:

```
sqlplus sysadm/****@PSDB @sql/ZZ_SCM_TABLES.sql
```

For upgrades, apply scripts in `migrations/` in date order.

### 2. Import Project

Import the PeopleSoft project `ZZ_SCM` via Application Designer:

- File → Import from File
- Select the project export file
- Compare and copy all objects

**Note:** If you get security errors on the import, ensure your ID has the `ZZ_SCM_DEVELOPER` permission list.

### 3. Build Schema

After import, build the project in App Designer:
- Build → Project → Create Tables (if first install)
- Build → Project → Alter Tables (if upgrade)

### 4. Security

Grant the following permission lists:
- `ZZ_SCM_USER` — standard end users (search, view, create drafts)
- `ZZ_SCM_APPROVER` — approval worklist access
- `ZZ_SCM_ADMIN` — full access + config maintenance
- `ZZ_SCM_RPT` — reporting/query access only

### 5. Configuration

Insert initial config rows into `PS_ZZ_SCM_CONFIG`:

```sql
-- Required config keys (adjust values for your environment)
INSERT INTO PS_ZZ_SCM_CONFIG VALUES ('SHARE', 'NOTIF_FROM_EMAIL', 'noreply-scm@yourorg.org', 'Notification sender address', SYSDATE, 'A', SYSTIMESTAMP, 'INSTALL');
INSERT INTO PS_ZZ_SCM_CONFIG VALUES ('SHARE', 'DEBUG_MODE', 'N', 'Enable debug logging', SYSDATE, 'A', SYSTIMESTAMP, 'INSTALL');
INSERT INTO PS_ZZ_SCM_CONFIG VALUES ('SHARE', 'ESIGN_ENABLED', 'N', 'Enable DocuSign integration', SYSDATE, 'A', SYSTIMESTAMP, 'INSTALL');
INSERT INTO PS_ZZ_SCM_CONFIG VALUES ('SHARE', 'APPROVAL_ENGINE', 'LEGACY', 'LEGACY or AWE', SYSDATE, 'A', SYSTIMESTAMP, 'INSTALL');
```

### 6. Integration Broker (if using inbound interface)

Register service operations in IB:
- `ZZ_SCM_CNTRCT_IN` — inbound contract creation
- `ZZ_SCM_SMTP_OUT` — outbound SMTP notifications
- `ZZ_SCM_DOCUSIGN_OUT` — outbound DocuSign API calls (if e-sign enabled)

Configure SMTP node `SMTP_NOTIFY` with your mail relay.

### 7. Process Scheduler

Register App Engine programs:
- ZZ_SCM_NOTIF (recurring, every 15 min)
- ZZ_SCM_RENEW (recurring, daily at 02:00)
- ZZ_SCM_RECON (recurring, daily at 03:00)
- ZZ_SCM_VALID (recurring, daily at 04:00)
- ZZ_SCM_CACHE (on-demand only)

### 8. Verify

Navigate to: Supplier Contracts > Contract Management > Manage Contracts

If the navigation doesn't appear, check portal registry.

---

## Troubleshooting

**Q: Config changes not taking effect?**  
Run ZZ_SCM_CACHE via Process Scheduler.

**Q: Notifications not sending?**  
Check the SMTP node connectivity and verify ZZ_SCM_NOTIF is running. Look at PS_ZZ_SCM_NOTFQ for rows in ERR status.

**Q: AWE not working?**  
Verify the approval process definition `ZZ_SCM_CONTRACT_APPR` exists in AWE setup. If not configured, set APPROVAL_ENGINE config to 'LEGACY'.
