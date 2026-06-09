# Supplier Contract Management — Functional Specification

**Document Version:** 1.0  
**Last Updated:** 2018-03-01  
**Author:** R. Krishnamurthy  
**Status:** DRAFT (never finalized)  

> **⚠️ NOTE:** This document describes the original 2018 design. Many features have been added or changed since then. For current behavior, refer to the code and release notes.

---

## 1. Introduction

### 1.1 Purpose
This document describes the functional requirements for the Supplier Contract Management (ZZ_SCM) custom module to be built on PeopleSoft FSCM 9.2.

### 1.2 Scope
The module will manage the full lifecycle of supplier contracts: creation, approval, activation, amendments, and close-out.

### 1.3 Background
The organization currently manages supplier contracts using a combination of Excel spreadsheets and email-based approval workflows. This results in:
- No central visibility into contract status
- Missed renewal deadlines
- Budget overruns due to lack of consumption tracking
- Compliance gaps due to missing audit trail

## 2. Business Requirements

### 2.1 Contract Types
- **Master Agreement (MSTR):** Umbrella contract with no specific amount ceiling
- **Blanket Order (BLNK):** Contract with a spending ceiling, releases drawn against it
- **Fixed Price (FXP):** Defined scope and fixed amount with line items
- **Open/Call-Off (OPEN):** Framework agreement with no predefined lines

### 2.2 Lifecycle States
```
Draft → Pending Approval → Active → Expired/Closed/Cancelled
                        ↑ (rejected → back to Draft)
```

### 2.3 Approval Workflow
Single-tier approval based on amount:
- Up to $50,000: Department manager approval
- Over $50,000: Department manager + Division head

> **[OUTDATED]** The actual implementation added a third tier (>$200K → CFO delegate) and later added AWE support. See IMFSD-3055.

### 2.4 Amendments
Contracts can be amended after activation to change:
- Total amount
- End date/term
- Scope (add/remove lines)

Amendments require the same approval as the original contract.

> **[OUTDATED]** Multi-line amendments (IMFSD-2401) significantly expanded this feature beyond what's described here.

### 2.5 Releases / Call-Offs
Blanket and Open contracts support releases — individual purchase orders placed against the contract ceiling.

### 2.6 Auto-Renewal
Contracts flagged for auto-renewal will be automatically renewed by a batch process when they reach their expiry date. A new contract is created in Draft status.

### 2.7 Notifications
Email notifications will be sent for:
- Approval required
- Contract expiring (30 days before)
- Contract expired
- Renewal created

> **[OUTDATED]** Additional notification types were added: budget errors, e-signature updates, rejection notices, escalation alerts.

## 3. Technical Design

### 3.1 Database
Custom records (tables) prefixed with `ZZ_SCM_`:
- `PS_ZZ_SCM_CNTRCT` — Contract header
- `PS_ZZ_SCM_LINES` — Contract line items
- `PS_ZZ_SCM_RELEASE` — Releases/call-offs
- `PS_ZZ_SCM_WFHST` — Workflow history
- `PS_ZZ_SCM_NOTFQ` — Notification queue
- `PS_ZZ_SCM_RUNCTRL` — Run control
- `PS_ZZ_SCM_CONFIG` — Module configuration

> **[OUTDATED]** Additional tables added later: PS_ZZ_SCM_AMEND, PS_ZZ_SCM_AMDLN, PS_ZZ_SCM_DLGATE, PS_ZZ_SCM_AUDITLOG

### 3.2 Components
- **ZZ_SCM_CNTRCT:** Main contract management component
- **ZZ_SCM_RELEASE:** Release entry component

### 3.3 Batch Processing
- **ZZ_SCM_NOTIF:** Send queued notifications (every 15 min)
- **ZZ_SCM_RENEW:** Process auto-renewals (nightly)

> **[OUTDATED]** Additional batch jobs added: ZZ_SCM_RECON, ZZ_SCM_VALID, ZZ_SCM_CACHE

### 3.4 Integration
- Inbound interface from procurement system to create contracts
- Outbound SMTP for email notifications

> **[OUTDATED]** DocuSign integration added in 2023 (IMFSD-4201)

### 3.5 Vendor Risk Scoring
Each vendor will receive a risk score (1-100) based on:
- Contract compliance history
- Delivery performance
- Financial stability rating

The score will be displayed on the contract page and used to flag high-risk vendors.

> **[REMOVED]** This feature was implemented in 2020 (IMFSD-1923) and then removed in 2023 (IMFSD-4015). Scoring moved to a third-party risk management tool.

## 4. Security

### 4.1 Roles
| Role | Access |
|------|--------|
| ZZ_SCM_USER | Create/edit drafts, view active contracts |
| ZZ_SCM_APPROVER | Approve/reject contracts |
| ZZ_SCM_ADMIN | Full access + configuration |
| ZZ_SCM_RPT | Read-only reporting access |

## 5. Reports
- Contract Status Report (active contracts)
- Expiring Contracts Report (contracts expiring within N days)
- Vendor Spend Summary

> **[OUTDATED]** Additional reports added: Amendment History (RPT04)

## 6. Open Questions

1. ~~Should amendments require the same approval level as the original?~~ Yes - confirmed by steering committee.
2. ~~How to handle multi-currency contracts?~~ Resolved: contracts are single-currency, amendments can have different currency with conversion.
3. What is the retention period for expired contracts? **Still open — currently kept indefinitely.**
4. Should we integrate with the existing vendor management module for risk scoring? **Resolved: separate tool (IMFSD-4015)**

---

*End of Document*

*This specification was never updated past v1.0. For current functionality, see release notes and code.*
