# ZZ_SCM - Supplier Contract Management

Custom PeopleSoft FSCM 9.2 module for managing supplier/vendor contracts.

**Module Prefix:** `ZZ_SCM`  
**PeopleTools Version:** 8.57+  
**Database:** Oracle 19c  

## Deployment

See `docs/INSTALL.md` for deployment steps.

## Change History

| Date | Ticket | Description | Author |
|------|--------|-------------|--------|
| 2024-06 | IMFSD-4650 | Backlog: multiple refactoring items (open) | - |
| 2024-04 | IMFSD-4555 | Auto-escalation for stale approvals | M.Bartlett |
| 2024-03 | IMFSD-4520 | Renewal eligibility checks | J.Chen |
| 2024-02 | IMFSD-4410 | DocuSign retry logic | M.Bartlett |
| 2024-01 | IMFSD-4401 | Batch validation App Engine | J.Chen |
| 2024-01 | IMFSD-4380 | Notification performance rewrite | J.Chen |
| 2023-11 | IMFSD-4201 | DocuSign e-signature integration | M.Bartlett |
| 2023-08 | IMFSD-4015 | Removed vendor risk scoring feature | J.Chen |
| 2023-04 | IMFSD-3501 | Validator class refactoring | M.Bartlett |
| 2023-01 | IMFSD-3290 | Delegation date check fix | J.Chen |
| 2022-09 | IMFSD-3102 | Commitment Control (KK) integration | J.Chen |
| 2022-06 | IMFSD-3055 | AWE workflow engine support | J.Chen |
| 2022-01 | IMFSD-2890 | Cancellation rules | J.Chen |
| 2021-08 | IMFSD-2401 | Multi-line amendments | J.Chen |
| 2020-11 | IMFSD-1923 | Vendor risk scoring (deprecated) | M.Bartlett |
| 2020-09 | IMFSD-2819 | PO cross-reference on releases | R.Krishnamurthy |
| 2019-07 | IMFSD-1600 | Auto-renewal batch | R.Krishnamurthy |
| 2019-06 | IMFSD-1540 | Releases / call-offs | R.Krishnamurthy |
| 2019-01 | IMFSD-1250 | Reconciliation batch job | R.Krishnamurthy |
| 2018-08 | IMFSD-1200 | Integration Broker inbound CI | R.Krishnamurthy |
| 2018-06 | IMFSD-1100 | SQR reports | R.Krishnamurthy |
| 2018-04 | IMFSD-1001 | Initial module creation | R.Krishnamurthy |

## Batch Jobs

| App Engine | Schedule | Description |
|-----------|----------|-------------|
| ZZ_SCM_NOTIF | Every 15 min | Sends queued email notifications |
| ZZ_SCM_RENEW | Nightly 02:00 | Processes auto-renewals |
| ZZ_SCM_RECON | Nightly 03:00 | Data integrity checks + auto-expire |
| ZZ_SCM_VALID | Nightly 04:00 | Batch validation of active contracts |
| ZZ_SCM_CACHE | On-demand | Cache flush after config changes |

## Key Contacts

- Module owner: Procurement Systems team
- Technical lead: J.Chen (jchen@imf.org)
- Original developer: R.Krishnamurthy (retired 2021)

## Known Issues

- Amendment count can get out of sync (race condition) — ZZ_SCM_RECON fixes nightly
- KK budget posting occasionally fails if GL period not open — requires manual intervention
- DocuSign webhook can be delayed up to 30 minutes during high-volume periods
- AWE fallback to legacy path in non-PROD environments (AWE not fully configured in DEV/QA)
