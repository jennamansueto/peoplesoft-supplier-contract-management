# ZZ_SCM Release Notes — 2024

## January 2024

### IMFSD-4401 - Nightly Batch Validation
- Added new App Engine `ZZ_SCM_VALID`
- Runs all active contracts through the Validator class
- Sends summary notification to SCM admin if issues found
- Schedule: Daily at 04:00

### IMFSD-4380 - Notification Performance
- Complete rewrite of `ZZ_SCM_NOTIF` App Engine
- Replaced `SELECT FOR UPDATE` locking with process instance stamping
- Added `ZZ_PROC_INSTANCE` and `ZZ_RETRY_CNT` columns to PS_ZZ_SCM_NOTFQ
- Created index `PS_ZZ_SCM_NOTFQ01` on (ZZ_NOTIF_STATUS, DTTM_CREATED)
- Result: batch runtime reduced from ~12 min to ~45 sec for typical volume
- **Migration required:** Run `migrations/2024-01_IMFSD-4380_notification_perf.sql`

## February 2024

### IMFSD-4410 - DocuSign Retry Logic
- Added retry count (2) and interval (5s) to ZZ_SCM_DOCUSIGN_OUT service operation
- Handles transient IB/network failures without erroring the envelope creation
- No schema changes required

## March 2024

### IMFSD-4520 - Renewal Eligibility Checks
- New method `CheckRenewalEligibility()` on Validator class
- RenewalProcessor now calls eligibility check before generating renewals
- RPT02 (Expiring Contracts) now shows eligibility column
- Rules: must be active/expired, must have auto-renew flag or be MSTR type

## April 2024

### IMFSD-4555 - Approval Escalation
- Contracts pending approval > 5 business days are auto-escalated
- ZZ_SCM_RECON now checks for stale workflows and calls Escalate()
- Notification sent to escalation manager (configured in PS_ZZ_SCM_CONFIG)
- New config key: `ESCALATION_MGR` (OPRID of escalation manager)

## May/June 2024

### IMFSD-4600 - KK Error Recovery
- CommitmentPost now attempts rollback of partial encumbrance on failure
- Previously, if posting failed mid-way through lines, partial encumbrances were left orphaned
- Added try/catch around individual line posts with cleanup logic

---

## Pending / Backlog (IMFSD-4650)

Items tracked under the umbrella ticket IMFSD-4650 that haven't been scheduled:
- Consolidate all inline SavePreChange validation into Validator class
- Add proper business day calendar for escalation timing
- Multi-currency release ceiling check (currently only checks raw amounts)
- Counter-signing support in DocuSign integration
- JSON handling upgrade (requires PT 8.59+)
- Configurable approval thresholds (currently hardcoded at 50K/200K)
- Send alert notification when no approver can be found
