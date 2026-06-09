# ZZ_SCM — Supplier Contract Management: Reverse Engineering Documentation

> **Module:** ZZ_SCM (Custom FSCM 9.2 module)
> **Platform:** PeopleSoft FSCM 9.2 / PeopleTools 8.57+ / Oracle 19c
> **Primary Author:** R. Krishnamurthy (2018), with significant contributions from J. Chen and M. Bartlett
> **Generated:** Reverse-engineered from source code

---

## Table of Contents

| Section | Audience | Description |
|---------|----------|-------------|
| [1. Business Requirements](#1-business-requirements) | Executives, BA | What the system does and why |
| [2. Business Process Flow](#2-business-process-flow) | Executives, BA | End-to-end workflows with diagrams |
| [3. Architecture Documentation](#3-architecture-documentation) | Architects, Developers | Components, data model, integrations |
| [4. Technical Specification](#4-technical-specification) | Developers | Detailed module-by-module breakdown |
| [5. Code Annotation / Task Breakdown](#5-code-annotation--task-breakdown) | Developers | Line-level walkthrough and analysis |
| [6. Audit Trail Analysis](#6-audit-trail-analysis) | Security, Compliance | What is logged, where, and gaps |
| [7. Risk Assessment](#7-risk-assessment) | Security, Compliance, Mgmt | Security, performance, data integrity risks |

---

## 1. Business Requirements

### 1.1 Business Problem

The organization needs to manage the full lifecycle of supplier contracts — from creation through approval, activation, amendment, release (call-off), renewal, and eventual closure or cancellation. Before this module, contract management was handled outside PeopleSoft (likely in spreadsheets or a separate system), leading to:

- No integration with PeopleSoft's budgetary controls (Commitment Control / KK)
- No automated approval routing
- No visibility into contract consumption or expiration
- No connection between contracts and purchase orders

The `ZZ_SCM` module brings supplier contract management inside PeopleSoft FSCM, providing native integration with the General Ledger, Budget, Procurement, and Vendor modules.

### 1.2 Functional Requirements

| ID | Requirement | Code Reference |
|----|------------|----------------|
| FR-01 | Create and maintain supplier contracts with header, line items, and financial details | `ZZ_SCM_CNTRCT_CI.ppl`, `ZZ_SCM_CNTRCT.SavePreChange.ppl` |
| FR-02 | Support four contract types: Master (MSTR), Blanket (BLNK), Fixed Price (FXP), Open/Call-Off (OPEN) | `PS_ZZ_SCM_CNTRCT.ZZ_CNTRCT_TYPE` |
| FR-03 | Enforce a defined lifecycle: Draft → Pending Approval → Active → Expired/Closed/Cancelled | `ZZ_SCM_CNTRCT.ZZ_CNTRCT_STATUS.FieldChange.ppl` |
| FR-04 | Route contracts for approval based on amount thresholds (≤$50K / ≤$200K / >$200K) via Legacy or AWE paths | `ContractWorkflow.ppl` |
| FR-05 | Support approval delegation with date-range and BU scoping | `PS_ZZ_SCM_DLGATE`, `ContractWorkflow.CheckDelegation()` |
| FR-06 | Track contract amendments (amount, term, scope, other) with multi-line detail | `PS_ZZ_SCM_AMEND`, `PS_ZZ_SCM_AMDLN`, `Validator.ValidateAmendment()` |
| FR-07 | Manage releases (call-offs) against blanket/open contracts with ceiling checks | `ZZ_SCM_RELEASE.SavePreChange.ppl` |
| FR-08 | Integrate with Commitment Control (KK) for budget availability checks and encumbrance posting | `CommitmentCheck.ppl`, `CommitmentPost.ppl` |
| FR-09 | Auto-renew eligible contracts before expiry | `RenewalProcessor.ppl`, `ZZ_SCM_RENEW` App Engine |
| FR-10 | Send email notifications for approvals, expirations, renewals, budget errors, and e-signature events | `NotificationHelper.ppl`, `ZZ_SCM_NOTIF` App Engine |
| FR-11 | Integrate with DocuSign for e-signatures on contracts | `DocuSignAdapter.ppl` (IMFSD-4201) |
| FR-12 | Perform nightly data integrity reconciliation | `ZZ_SCM_RECON` App Engine |
| FR-13 | Provide SQR reports for contract status, expiring contracts, vendor spend, and amendment history | `ZZ_SCM_RPT01`–`RPT04` |
| FR-14 | Accept inbound contract creation from upstream procurement systems via Integration Broker | `ZZ_SCM_CNTRCT_IN.handler.ppl` |
| FR-15 | Support multi-currency contracts with exchange rate lookups and triangulation | `CurrencyConverter.ppl` |

### 1.3 Non-Functional Requirements

| ID | Requirement | Evidence |
|----|------------|----------|
| NFR-01 | **Performance:** Notification batch must complete in < 1 minute for typical queue size | IMFSD-4380 rewrote from 12 min to 45 sec via process-instance stamping |
| NFR-02 | **Performance:** Batch renewal commits every 10 rows to avoid long-running transactions | `RenewalProcessor.ppl:129` — `CommitWork()` every 10 |
| NFR-03 | **Security:** Status changes cannot bypass approval workflow via Component Interface | `ZZ_SCM_CNTRCT_CI.ppl` — `ZZ_CNTRCT_STATUS` is Get-only (IMFSD-2600) |
| NFR-04 | **Security:** DocuSign auth token stored encrypted in IB node configuration, not in code | `DocuSignAdapter.getAuthToken()` |
| NFR-05 | **Compliance:** All notifications retained indefinitely (compliance requirement per IMFSD-3401) | `ZZ_SCM_NOTIF.ppl:144–146` — deletion code commented out |
| NFR-06 | **Compliance:** Full audit trail on status changes and field-level changes | `PS_ZZ_SCM_AUDITLOG`, `ZZ_SCM_CNTRCT.SavePostChange.ppl` |
| NFR-07 | **Availability:** Notification retry logic (max 3 attempts, 7-day window for errors) | `ZZ_SCM_NOTIF.ppl:44` |
| NFR-08 | **Data Integrity:** Nightly reconciliation auto-fixes known issues (expired contracts, amendment count mismatches) | `ZZ_SCM_RECON` App Engine |

### 1.4 Assumptions

- **UNKNOWN:** The exact organizational structure and approval chain beyond what is coded (Dept Manager → Division Head → CFO Delegate). The mapping from EMPLID to these roles relies on `PS_JOB.SUPERVISOR_ID` and config-table entries.
- **UNKNOWN:** How the upstream procurement system (Oracle Procurement Cloud / legacy SAP bridge referenced in `ZZ_SCM_CNTRCT_IN.service.xml`) discovers the IB endpoint and what middleware sits between them.
- **ASSUMPTION:** Business units map to SetIDs via the standard `PS_SET_CNTRL_REC` mechanism; the code queries this table for config lookups.
- **ASSUMPTION:** The "OFFCL" exchange rate type in `PS_RT_RATE_TBL` is maintained by a separate treasury or finance process.
- **ASSUMPTION:** The `PSBATCH` Oracle account used by batch processes has restricted DML access (confirmed by `GRANT` statements in `ZZ_SCM_TABLES.sql`).

---

## 2. Business Process Flow

### 2.1 Contract Lifecycle — State Machine

```mermaid
stateDiagram-v2
    [*] --> DFT: Create New Contract
    DFT --> PND: Submit for Approval
    DFT --> CAN: Cancel Draft
    PND --> ACT: Approve (all levels)
    PND --> REJ: Reject
    PND --> DFT: Return for Rework
    PND --> CAN: Cancel Pending
    ACT --> EXP: Auto-expire (end date passed)
    ACT --> CLS: Close (manual)
    ACT --> CAN: Cancel (no active releases)
    EXP --> CLS: Close
    EXP --> ACT: Renewal Activation
    REJ --> DFT: Revise and Resubmit
```

> **Source:** `ZZ_SCM_CNTRCT.ZZ_CNTRCT_STATUS.FieldChange.ppl` — explicit transition matrix at lines 27–52.

### 2.2 End-to-End Contract Creation & Approval Flow

```mermaid
flowchart TD
    A[User creates contract in ZZ_SCM_CNTRCT_DTL page] --> B{Contract Type?}
    B -->|FXP| C[Validate: lines must sum to header total]
    B -->|MSTR/BLNK/OPEN| D[Lines are informational]
    C --> E[SavePreChange: Validator.ValidateHeaderForSave]
    D --> E
    E --> F{Auto-Renew enabled?}
    F -->|Yes| G[Require: end date + term months > 0]
    F -->|No| H[Continue]
    G --> H
    H --> I[User sets status DFT → PND]
    I --> J{E-Sign Required?}
    J -->|Yes| K[SavePostChange: DocuSignAdapter.CreateEnvelope]
    J -->|No| L[Skip e-sign]
    K --> L
    L --> M{Approval Path?}
    M -->|Legacy| N[ContractWorkflow.SubmitLegacy<br/>Determine level by amount threshold]
    M -->|AWE| O[ContractWorkflow.SubmitToAWE<br/>Launch via EOAW_CORE Reflect]
    N --> P[Queue approval notification]
    O --> P
    P --> Q[Approver receives notification]
    Q --> R{Approver decision}
    R -->|Approve| S{All levels approved?}
    R -->|Reject| T[Status → REJ, notify owner]
    R -->|Return| U[Status → DFT, notify owner]
    S -->|No| V[Route to next level approver]
    S -->|Yes| W{E-sign complete?}
    V --> Q
    W -->|No| X[Block activation until CMP]
    W -->|Yes / N/A| Y[Status → ACT]
    Y --> Z[SavePreChange: CommitmentCheck.CheckAvailability]
    Z --> AA{Budget OK?}
    AA -->|Yes| AB[SavePostChange: CommitmentPost.PostEncumbrance]
    AA -->|No| AC[Error: insufficient funds]
    AB --> AD[Contract Active - ready for releases]
```

### 2.3 Release / Call-Off Flow

```mermaid
flowchart TD
    A[User opens ZZ_SCM_RELEASE_ENTRY page] --> B[Enter release: amount, date, line, currency]
    B --> C{Contract status = ACT?}
    C -->|No| D[Error: releases only against active contracts]
    C -->|Yes| E{Cross-currency?}
    E -->|Yes| F[CurrencyConverter.Convert to contract currency]
    E -->|No| G[Use release amount directly]
    F --> H{Conversion OK?}
    H -->|No| I[Error: exchange rate not found]
    H -->|Yes| G
    G --> J[Sum all existing releases + this one]
    J --> K{Exceeds contract ceiling?}
    K -->|No| L[Save release, update consumed amount on header]
    K -->|Yes| M{OVER_RELEASE_MODE config?}
    M -->|BLOCK| N[Error: cannot exceed ceiling]
    M -->|WARN| O[Warning only, save proceeds]
    O --> L
```

### 2.4 Auto-Renewal Batch Flow

```mermaid
flowchart TD
    A[ZZ_SCM_RENEW App Engine<br/>Nightly 02:00] --> B[Read run control: days before expiry, BU filter]
    B --> C[Query ACT contracts where<br/>auto_renew=Y AND end_dt within window]
    C --> D{For each contract}
    D --> E[CheckRenewalEligibility<br/>Status ACT/EXP, has auto-renew or MSTR type, has end date]
    E --> F{Eligible?}
    F -->|No| G[Log error, skip]
    F -->|Yes| H[Generate new contract ID: BU-YYYY-NNNNNN]
    H --> I[Copy header with status=DFT, consumed=0]
    I --> J[Copy active lines with consumed=0]
    J --> K[Set source contract ZZ_PARENT_CNTRCT link]
    K --> L[Mark source as EXP]
    L --> M[Queue renewal notification]
    M --> N[CommitWork every 10 contracts]
    N --> D
```

### 2.5 Notification Processing Flow

```mermaid
flowchart TD
    A[ZZ_SCM_NOTIF App Engine<br/>Every 15 minutes] --> B[INIT: Lock NEW notifications<br/>Stamp with process instance<br/>Max 500 per run]
    B --> C[Also pick up ERR notifications<br/>retry < 3, within 7 days<br/>Max 100 per run]
    C --> D{For each locked notification}
    D --> E{Has email address?}
    E -->|No| F[Mark ERR: 'No email address']
    E -->|Yes| G[Send via IB SMTP connector<br/>ZZ_SCM_SMTP_OUT]
    G --> H{Send OK?}
    H -->|Yes| I[Mark SNT, record sent timestamp]
    H -->|No| J[Mark ERR, increment retry count,<br/>clear process instance for next run]
    I --> K[CommitWork every 25]
    J --> K
    K --> D
    D -->|Done| L[CLEANUP: Reset stuck PRC→NEW]
```

---

## 3. Architecture Documentation

### 3.1 Component Overview

```
ZZ_SCM Module
├── Online Components (Pages)
│   ├── ZZ_SCM_CNTRCT (Contract Detail + Lines)
│   ├── ZZ_SCM_AMEND (Amendment Entry + Lines)
│   ├── ZZ_SCM_RELEASE (Release / Call-Off Entry)
│   ├── ZZ_SCM_SEARCH (Contract Search)
│   └── ZZ_SCM_APPR_WRKLT (Approval Worklist)
│
├── Application Package: ZZ_SCM_APP
│   ├── ContractValidation/
│   │   └── Validator.ppl
│   ├── Workflow/
│   │   └── ContractWorkflow.ppl
│   ├── BudgetIntegration/
│   │   ├── CommitmentCheck.ppl
│   │   └── CommitmentPost.ppl
│   ├── ESignature/
│   │   └── DocuSignAdapter.ppl
│   ├── Renewal/
│   │   └── RenewalProcessor.ppl
│   ├── Notifications/
│   │   └── NotificationHelper.ppl
│   └── Utilities/
│       ├── CurrencyConverter.ppl
│       └── Logger.ppl
│
├── Application Engine Programs (Batch)
│   ├── ZZ_SCM_NOTIF   (Notification Sender - every 15 min)
│   ├── ZZ_SCM_RENEW   (Auto-Renewal - nightly 02:00)
│   ├── ZZ_SCM_RECON   (Reconciliation - nightly 03:00)
│   ├── ZZ_SCM_VALID   (Batch Validation - nightly 04:00)
│   └── ZZ_SCM_CACHE   (Cache Flush - on-demand)
│
├── Component Interface
│   └── ZZ_SCM_CNTRCT_CI (CRUD for header + lines)
│
├── Integration Broker
│   ├── ZZ_SCM_CNTRCT_IN (Inbound: contract creation from procurement)
│   ├── ZZ_SCM_DOCUSIGN_IN (Inbound: DocuSign webhook events)
│   ├── ZZ_SCM_DOCUSIGN_OUT (Outbound: DocuSign REST API calls)
│   └── ZZ_SCM_SMTP_OUT (Outbound: SMTP email dispatch)
│
├── SQR Reports
│   ├── ZZ_SCM_RPT01 (Contract Status Report)
│   ├── ZZ_SCM_RPT02 (Expiring Contracts Report)
│   ├── ZZ_SCM_RPT03 (Vendor Spend Summary)
│   └── ZZ_SCM_RPT04 (Amendment History Report)
│
├── PS Queries
│   ├── ZZ_SCM_ACTIVE_CONTRACTS
│   ├── ZZ_SCM_OVER_CONSUMED
│   ├── ZZ_SCM_PENDING_APPROVALS
│   ├── ZZ_SCM_ESIGN_STATUS
│   └── ZZ_SCM_AMENDMENT_AUDIT
│
└── Database Objects
    ├── Tables: PS_ZZ_SCM_CNTRCT, _LINES, _AMEND, _AMDLN,
    │           _RELEASE, _WFHST, _NOTFQ, _RUNCTRL, _CONFIG,
    │           _DLGATE, _AUDITLOG
    ├── Sequences: ZZ_SCM_NOTIF_SEQ, ZZ_SCM_AUDIT_SEQ
    └── Grants: PSUSER (full DML), PSBATCH (restricted)
```

### 3.2 Entity-Relationship Diagram

```mermaid
erDiagram
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_LINES : "has lines"
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_AMEND : "has amendments"
    PS_ZZ_SCM_AMEND ||--o{ PS_ZZ_SCM_AMDLN : "has amendment lines"
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_RELEASE : "has releases"
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_WFHST : "has workflow history"
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_NOTFQ : "triggers notifications"
    PS_ZZ_SCM_CNTRCT ||--o{ PS_ZZ_SCM_AUDITLOG : "has audit entries"
    PS_ZZ_SCM_CNTRCT }o--|| PS_VENDOR : "vendor_id via setid"
    PS_ZZ_SCM_CNTRCT }o--o| PS_ZZ_SCM_CNTRCT : "ZZ_PARENT_CNTRCT (renewal chain)"
    PS_ZZ_SCM_DLGATE ||--o| PS_ZZ_SCM_WFHST : "delegation lookup"
    PS_ZZ_SCM_CONFIG ||--o{ PS_ZZ_SCM_CNTRCT : "module config (SETID-scoped)"
    PS_ZZ_SCM_RUNCTRL ||--o{ PS_ZZ_SCM_CNTRCT : "batch run control"

    PS_ZZ_SCM_CNTRCT {
        string BUSINESS_UNIT PK
        string ZZ_CONTRACT_ID PK
        date EFFDT PK
        string SETID
        string VENDOR_ID
        string ZZ_CNTRCT_STATUS
        string ZZ_CNTRCT_TYPE
        string CURRENCY_CD
        number ZZ_TOTAL_AMT
        number ZZ_CONSUMED_AMT
        date ZZ_START_DT
        date ZZ_END_DT
        string ZZ_APPROVAL_PATH
        string ZZ_BUDGET_STATUS
        string ZZ_ESIGN_STATUS
        string ZZ_PARENT_CNTRCT
        number ZZ_AMENDMENT_CNT
    }

    PS_ZZ_SCM_LINES {
        string BUSINESS_UNIT PK
        string ZZ_CONTRACT_ID PK
        number ZZ_LINE_NBR PK
        number ZZ_LINE_AMT
        number ZZ_CONSUMED_AMT
        string ACCOUNT
        string DEPTID
        string FUND_CODE
    }

    PS_ZZ_SCM_RELEASE {
        string BUSINESS_UNIT PK
        string ZZ_CONTRACT_ID PK
        number ZZ_RELEASE_NBR PK
        number ZZ_RELEASE_AMT
        string PO_ID
        string BUSINESS_UNIT_PO
    }
```

### 3.3 Integration Architecture

```mermaid
flowchart LR
    subgraph External
        OPC[Oracle Procurement Cloud<br/>/ SAP Bridge]
        DS[DocuSign]
        SMTP[SMTP Server]
    end

    subgraph PeopleSoft Integration Broker
        IB_IN[ZZ_SCM_CNTRCT_IN<br/>Sync Req/Resp]
        IB_DS_IN[ZZ_SCM_DOCUSIGN_IN<br/>Async One-Way]
        IB_DS_OUT[ZZ_SCM_DOCUSIGN_OUT<br/>Sync HTTP]
        IB_SMTP[ZZ_SCM_SMTP_OUT<br/>Sync SMTP]
    end

    subgraph ZZ_SCM Module
        CI[ZZ_SCM_CNTRCT_CI<br/>Component Interface]
        COMP[ZZ_SCM_CNTRCT<br/>Online Component]
        AE_NOTIF[ZZ_SCM_NOTIF<br/>Batch Notification]
        ADAPTER[DocuSignAdapter]
    end

    subgraph PeopleSoft Core
        KK[Commitment Control<br/>PS_KK_BD_EXP_AET<br/>PS_KK_ACTIVITY_LOG]
        VENDOR[PS_VENDOR]
        JOB[PS_JOB<br/>Org hierarchy]
        FX[PS_RT_RATE_TBL<br/>Exchange rates]
        AWE[EOAW_CORE<br/>Approval Framework]
    end

    OPC -->|XML| IB_IN
    IB_IN --> CI
    DS -->|Webhook XML| IB_DS_IN
    IB_DS_IN --> ADAPTER
    ADAPTER -->|REST API| IB_DS_OUT
    IB_DS_OUT --> DS
    AE_NOTIF -->|Email| IB_SMTP
    IB_SMTP --> SMTP

    COMP --> KK
    COMP --> VENDOR
    COMP --> JOB
    COMP --> FX
    COMP --> AWE
```

### 3.4 Batch Job Schedule

| Job | Program | Schedule | Run Control Type | Purpose |
|-----|---------|----------|-----------------|---------|
| Notification Sender | `ZZ_SCM_NOTIF` | Every 15 min | `NOTF` | Process notification queue, send emails |
| Auto-Renewal | `ZZ_SCM_RENEW` | Nightly 02:00 | `RENW` | Generate renewal contracts for expiring ones |
| Reconciliation | `ZZ_SCM_RECON` | Nightly 03:00 | `RECN` | Data integrity checks, auto-expire, escalate stale workflows |
| Batch Validation | `ZZ_SCM_VALID` | Nightly 04:00 | `VALD` | Proactive validation of all active contracts |
| Cache Flush | `ZZ_SCM_CACHE` | On-demand | `CACH` | Clear cached config after config table changes |

### 3.5 Database Tables Summary

| Table | PK | Purpose | Row Growth |
|-------|----|---------|------------|
| `PS_ZZ_SCM_CNTRCT` | BU + Contract ID + EFFDT | Contract header (effective-dated) | Low-Med |
| `PS_ZZ_SCM_LINES` | BU + Contract ID + Line Nbr | Contract line items | Medium |
| `PS_ZZ_SCM_AMEND` | BU + Contract ID + Amend Seq | Amendment header | Low |
| `PS_ZZ_SCM_AMDLN` | BU + Contract ID + Amend Seq + Line Nbr | Amendment line detail | Low |
| `PS_ZZ_SCM_RELEASE` | BU + Contract ID + Release Nbr | Releases / call-offs | High |
| `PS_ZZ_SCM_WFHST` | BU + Contract ID + WF Seq | Workflow action history | Medium |
| `PS_ZZ_SCM_NOTFQ` | ZZ_NOTIF_ID (sequence) | Notification queue | High (never purged) |
| `PS_ZZ_SCM_RUNCTRL` | OPRID + RUN_CNTL_ID | Batch run control parameters | Static |
| `PS_ZZ_SCM_CONFIG` | SETID + Config Key + EFFDT | Module configuration | Static |
| `PS_ZZ_SCM_DLGATE` | Delegator ID + Delegate ID + Start Dt | Approval delegation | Low |
| `PS_ZZ_SCM_AUDITLOG` | ZZ_AUDIT_SEQ (sequence) | Field-level change history | High |

---

## 4. Technical Specification

### 4.1 Application Package: `ZZ_SCM_APP:ContractValidation:Validator`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/ContractValidation/Validator.ppl` (304 lines)

**Purpose:** Centralized validation class introduced in IMFSD-3501 to consolidate inline checks. Migration from legacy inline validation is **incomplete** (see TODO IMFSD-4650 — some checks still duplicated in `SavePreChange`).

| Method | Parameters | Returns | Logic Summary |
|--------|-----------|---------|---------------|
| `Validator(&bu, &contractId)` | BU, Contract ID | void | Constructor; initializes member variables, creates Logger |
| `ValidateHeaderForSave(&recHeader)` | Record | boolean | Checks: vendor exists and is active (via `PS_VENDOR`), BU exists (via `PS_BUS_UNIT_TBL_FS`), currency exists (via `PS_CURRENCY_CD_TBL`), amendment count matches actual count in `PS_ZZ_SCM_AMEND` (acknowledges race condition IMFSD-3780) |
| `ValidateAmendment(&recAmend)` | Record | boolean | Contract must be ACT; amount amendments must change value; term amendments require future date; reason always required |
| `ValidateMultiCurrencyAmendment(&recAmend, &recHeader)` | Record, Record | boolean | For cross-currency amendments: requires rate type and positive rate; validates conversion within 2% tolerance |
| `CheckRenewalEligibility()` | none | boolean | Status must be ACT or EXP; must have auto-renew flag OR be MSTR type; must have end date set |
| `ValidateRelease(&recRelease)` | Record | boolean | Delegates to `Validator` instance-level checks (minimal in current code) |
| `RunBatchValidation()` | none | number | Iterates all ACT contracts; flags: active past end date, consumed > 110% of total. Returns issue count |

**Key SQL:**
```sql
-- Vendor active check
SELECT NAME1 FROM PS_VENDOR
WHERE SETID = :1 AND VENDOR_ID = :2
  AND EFF_STATUS = 'A'
  AND EFFDT = (SELECT MAX(EFFDT) FROM PS_VENDOR
               WHERE SETID = :3 AND VENDOR_ID = :4
               AND EFFDT <= %DateIn(:5))
```

### 4.2 Application Package: `ZZ_SCM_APP:Workflow:ContractWorkflow`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/Workflow/ContractWorkflow.ppl` (338 lines)

**Purpose:** Dual-path approval routing supporting both legacy (table-based) and AWE (Approval Workflow Engine) paths.

| Method | Logic |
|--------|-------|
| `SubmitLegacy(&submitterId)` | Determines required level via `determineRequiredLevel()`, records SUB action, gets first approver via `getNextApprover()`, queues notification |
| `SubmitToAWE(&submitterId)` | Uses `CreateObjectReflect("EOAW_CORE:LaunchManager", ...)` due to PT version differences; falls back to Legacy on exception |
| `Approve(&approverId, &comments)` | Checks delegation via `CheckDelegation()`; if all levels approved → status ACT; otherwise routes to next level |
| `Reject(&approverId, &comments)` | Status → REJ, queues rejection notification |
| `ReturnForRework(&approverId, &comments)` | Status → DFT, queues return notification |
| `Escalate(&contractId)` | Auto-escalate if pending > 7 calendar days (approximation of 5 business days; TODO IMFSD-4650 for proper business calendar) |

**Approval Thresholds (hardcoded in `determineRequiredLevel`):**

| Level | Amount (contract currency) | Approver Source |
|-------|---------------------------|-----------------|
| 1 | ≤ $50,000 | `getDeptManager()` — `PS_JOB.SUPERVISOR_ID` |
| 2 | ≤ $200,000 | `getDivisionHead()` — `PS_ZZ_SCM_CONFIG.DIV_HEAD_{BU}` |
| 3 | > $200,000 | `getCFODelegate()` — `PS_ZZ_SCM_CONFIG.CFO_DELEGATE` |

> **Note:** IMFSD-2601 requested making thresholds configurable; it was deprioritized.

### 4.3 Application Package: `ZZ_SCM_APP:BudgetIntegration:CommitmentCheck`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/BudgetIntegration/CommitmentCheck.ppl` (134 lines)

**Purpose:** Checks budget availability against the KK (Commitment Control) ledger before contract activation.

**Key Design Decisions:**
- Uses **direct SQL** to `PS_KK_BD_EXP_AET` rather than Component Interface, for performance (IMFSD-3280)
- FX tolerance: **0.5%** of line amount (increased from 0.1% after IMFSD-3650 complaints)
- Breaks after **first error** — deliberate trade-off: performance over completeness
- Skips lines without GL chartfields (valid for OPEN contract info-only lines)

### 4.4 Application Package: `ZZ_SCM_APP:BudgetIntegration:CommitmentPost`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/BudgetIntegration/CommitmentPost.ppl` (169 lines)

**Purpose:** Posts and reverses encumbrances in the KK activity log when contracts are activated or cancelled.

**Transaction ID format:** `ZSCM` + `YYYYMMDD` + 8-digit sequence from `ZZ_SCM_AUDIT_SEQ.NEXTVAL`

**Error Recovery (IMFSD-4600):** On failure during `PostEncumbrance`, the method reverses any partial posts before returning error. This prevents orphaned budget entries.

| Method | Trigger | Effect |
|--------|---------|--------|
| `PostEncumbrance` | Contract → ACT | Writes one row per line to `PS_KK_ACTIVITY_LOG` |
| `ReverseEncumbrance` | Contract → CAN | Writes reversal entries with negative amounts |
| `PostAmendmentDelta` | Amendment approved | Posts increase/decrease for ADD/CHG lines only |

### 4.5 Application Package: `ZZ_SCM_APP:ESignature:DocuSignAdapter`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/ESignature/DocuSignAdapter.ppl` (290 lines)

**Purpose:** Integration with DocuSign e-signature service, added in 2023 (IMFSD-4201).

**Auth:** Token retrieved from `PS_ZZ_SCM_CONFIG` key `DOCUSIGN_TOKEN_REF` (encrypted in IB node config). The comment acknowledges this is "a bit of a hack" due to DocuSign JWT auth requirements.

**Envelope JSON:** Built by **manual string concatenation** because PT 8.57 does not have native JSON classes. The comment explicitly notes this is "fragile" (TODO: IMFSD-4650 for PT upgrade).

**Webhook handling:** `HandleWebhookEvent` is called by the `ZZ_SCM_DOCUSIGN_IN` IB handler. It maps DocuSign statuses (`Completed` → `CMP`, `Declined`/`Voided` → `ERR`) and updates `PS_ZZ_SCM_CNTRCT.ZZ_ESIGN_STATUS`.

**Retry:** The outbound IB node `ZZ_SCM_DOCUSIGN_OUT` has `RetryCount=2, RetryInterval=5000ms` (IMFSD-4410).

### 4.6 Application Package: `ZZ_SCM_APP:Renewal:RenewalProcessor`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/Renewal/RenewalProcessor.ppl` (200 lines)

**Renewal Contract ID Format:** `{BU}-{YYYY}-{000001}` (e.g., `GL001-2024-000123`)

**Key Logic:**
1. Query eligible contracts: `ZZ_AUTO_RENEW_FLG = 'Y'`, status `ACT`, end date within window
2. For each: `CheckRenewalEligibility()` → generate new ID → `copyContractHeader` → `copyContractLines`
3. New contract starts **day after** current ends; end = start + `ZZ_RENEW_TERM_MTHS` − 1 day (no overlap)
4. Source contract linked via `ZZ_PARENT_CNTRCT`, marked EXP
5. Commit every 10 contracts (was 50 but caused ORA-01555 in production per IMFSD-3780)

### 4.7 Application Package: `ZZ_SCM_APP:Notifications:NotificationHelper`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/Notifications/NotificationHelper.ppl` (181 lines)

**Purpose:** Queue-based notification system. All methods insert into `PS_ZZ_SCM_NOTFQ`; actual email dispatch is handled by the `ZZ_SCM_NOTIF` App Engine.

| Method | Notification Type | Recipients |
|--------|------------------|------------|
| `QueueApprovalNotification` | APRV | Approver(s) at current level |
| `QueueExpirationNotification` | EXPR | Contract owner; includes auto-renew status in body |
| `QueueRenewalNotification` | RNWL | Contract owner |
| `QueueBudgetErrorNotification` | BDER | Contract owner + FINANCE_CONTACT config |
| `QueueESignNotification` | ESIG | Contract owner |
| `QueueCustomNotification` | CUST | Specified recipient |

### 4.8 Application Package: `ZZ_SCM_APP:Utilities:CurrencyConverter`

**File:** `src/peoplecode/app_packages/ZZ_SCM_APP/Utilities/CurrencyConverter.ppl` (138 lines)

**Rate Lookup Strategy:**
1. Direct: `PS_RT_RATE_TBL WHERE FROM_CUR = :1 AND TO_CUR = :2`
2. Inverse: Look up TO→FROM, return `1/rate` (IMFSD-3200)
3. Triangulation via USD: FROM→USD × USD→TO (IMFSD-2401) — only if neither currency is USD

### 4.9 Component PeopleCode Events

#### `ZZ_SCM_CNTRCT.SavePreChange` (146 lines)

Executes in order:
1. Date validation (end ≥ start)
2. FXP type: total amount > 0
3. Auto-renew: requires end date and term months
4. FXP type: line sum must match header total (±0.01 tolerance)
5. `Validator.ValidateHeaderForSave()`
6. E-signature block: ACT requires `ZZ_ESIGN_STATUS = 'CMP'`
7. Budget check on activation: `CommitmentCheck.CheckAvailability()`
8. BLNK/OPEN ceiling warning when consumed > total

#### `ZZ_SCM_CNTRCT.SavePostChange` (137 lines)

Executes in order:
1. Audit log write for status changes → `PS_ZZ_SCM_AUDITLOG`
2. DFT→PND: Submit workflow (Legacy or AWE), queue approval notification
3. →ACT: Post KK encumbrance; on failure → flag `ZZ_BUDGET_STATUS = 'ERR'`, queue budget error notification
4. PND + e-sign required: Create DocuSign envelope
5. →EXP: Queue expiration notification
6. ACT→CAN: Reverse KK encumbrance

#### `ZZ_SCM_CNTRCT.RowInit` (74 lines)

- Calculate and display `% consumed` with color coding (≥90% red, ≥75% orange)
- Calculate `days to expiry` (red if ≤30 and ACT)
- Gray out immutable fields when status is ACT/EXP/CLS/CAN
- Hide e-sign fields if `ESIGN_ENABLED ≠ Y` for the SETID
- Hide deprecated vendor risk score field (IMFSD-4015)

#### `ZZ_SCM_CNTRCT.ZZ_CNTRCT_STATUS.FieldChange` (68 lines)

- Enforces transition matrix (see state diagram in §2.1)
- ACT→CAN blocked if active releases exist (IMFSD-2890)

#### `ZZ_SCM_RELEASE.SavePreChange` (79 lines)

- Validates contract is ACT
- Cross-currency conversion for ceiling check
- Over-release: configurable BLOCK or WARN via `OVER_RELEASE_MODE` config
- Updates `ZZ_CONSUMED_AMT` on parent contract header (acknowledged as "a bit of a hack")

### 4.10 App Engine: `ZZ_SCM_RECON` (Reconciliation)

**File:** `src/peoplecode/app_engine/ZZ_SCM_RECON.ppl` (178 lines)

| Step | Action | Auto-Fix? |
|------|--------|-----------|
| EXPIRED | `UPDATE ... SET ZZ_CNTRCT_STATUS = 'EXP'` for active contracts past end date | **Yes** |
| AMOUNTS | Compare header total vs line sum for FXP contracts; log mismatches | No (report only) |
| WFCHECK | Escalate contracts pending > 7 calendar days | **Yes** (calls `ContractWorkflow.Escalate`) |
| FIXAMEND | Correct `ZZ_AMENDMENT_CNT` where it doesn't match actual count | **Yes** |

> **Removed:** Vendor risk score recalculation (IMFSD-4015) — moved to third-party tool.

### 4.11 Component Interface: `ZZ_SCM_CNTRCT_CI`

**File:** `src/component_interfaces/ZZ_SCM_CNTRCT_CI.ppl` (178 lines)

**Key Security Design:** `ZZ_CNTRCT_STATUS` is **Get-only** (IMFSD-2600). Status changes must go through the component or workflow classes to enforce approval routing.

**PreSave Defaults:**
- `ZZ_CNTRCT_TYPE` → `MSTR` if not specified
- `EFFDT` → `%Date`
- `ZZ_CNTRCT_STATUS` → `DFT`
- Audit fields auto-populated

**Line-level:** `LinePreSave` enforces amount > 0 only for FXP contracts; defaults line status to ACT and currency to header currency.

### 4.12 Integration Broker: `ZZ_SCM_CNTRCT_IN`

**Type:** Synchronous Request/Response, Inbound

**Consumers:** Oracle Procurement Cloud (via middleware), Legacy SAP SRM bridge (scheduled batch push)

**Flow:**
1. Parse XML request: BU, SetID, VendorID, Description, Type, Currency, Amount
2. Validate required fields → return structured error XML if missing
3. Generate contract ID (same format as `RenewalProcessor`)
4. Insert header as DFT with `LASTUPDOPRID = 'IB_INBOUND'`
5. Insert line items if `<ContractLines>` element present
6. Return success XML with generated Contract ID

**Error Handling:** `RollbackWork()` on exception; structured XML error response with error code and message.

### 4.13 SQR Reports

| Report | Output | Key Query Logic |
|--------|--------|----------------|
| `ZZ_SCM_RPT01` | Contract Status (landscape PDF/CSV) | Active contracts with amounts, consumed %, end dates, budget status. Dynamic WHERE from run control. |
| `ZZ_SCM_RPT02` | Expiring Contracts | ACT contracts within N days of expiry. Shows auto-renew flag and renewal eligibility. |
| `ZZ_SCM_RPT03` | Vendor Spend Summary | Aggregated by vendor: total value, consumed, releases, % utilized. Ordered by spend descending. |
| `ZZ_SCM_RPT04` | Amendment History | Amendment detail with type decode, delta calculation, days-to-approve metric. |

---

## 5. Code Annotation / Task Breakdown

### 5.1 Significant Code Patterns

#### 5.1.1 Effective-Date Pattern (Throughout)

Every query against `PS_ZZ_SCM_CNTRCT` uses the standard PeopleSoft effective-date subselect:

```sql
AND EFFDT = (SELECT MAX(EFFDT) FROM PS_ZZ_SCM_CNTRCT B
             WHERE B.BUSINESS_UNIT = A.BUSINESS_UNIT
             AND B.ZZ_CONTRACT_ID = A.ZZ_CONTRACT_ID
             AND B.EFFDT <= %DateIn(:1))
```

This is consistent and correct. The pattern appears in **every** module that reads from the contract header.

#### 5.1.2 Queue-Based Notification Pattern

Notifications are never sent synchronously from the component. All notification methods in `NotificationHelper` insert into `PS_ZZ_SCM_NOTFQ` with status `NEW`. The `ZZ_SCM_NOTIF` App Engine polls this queue every 15 minutes. This decouples save performance from email delivery.

#### 5.1.3 AWE Reflection Pattern

```peoplecode
/* ContractWorkflow.SubmitToAWE */
&oLaunch = CreateObjectReflect("EOAW_CORE:LaunchManager", ...);
```

This uses `CreateObjectReflect` rather than direct instantiation because the EOAW_CORE package may not be available on all PT versions. The catch block falls back to legacy routing.

#### 5.1.4 Config-Table Driven Behavior

Many behaviors are controlled via `PS_ZZ_SCM_CONFIG` key-value pairs:

| Key | Purpose | Used In |
|-----|---------|---------|
| `DOCUSIGN_BASE_URL` | DocuSign API endpoint | `DocuSignAdapter` |
| `DOCUSIGN_ACCOUNT_ID` | DocuSign account | `DocuSignAdapter` |
| `DOCUSIGN_TOKEN_REF` | Auth token reference | `DocuSignAdapter.getAuthToken()` |
| `ESIGN_ENABLED` | Enable/disable e-sign per SETID | `RowInit` |
| `NOTIF_FROM_EMAIL` | Sender address for notifications | `ZZ_SCM_NOTIF` |
| `DIV_HEAD_{BU}` | Division head approver per BU | `ContractWorkflow.getDivisionHead()` |
| `CFO_DELEGATE` | CFO delegate approver | `ContractWorkflow.getCFODelegate()` |
| `ESCALATION_MGR` | Escalation manager for stale workflows | `ContractWorkflow.Escalate()` |
| `FINANCE_CONTACT` | Finance contact for budget errors | `NotificationHelper.QueueBudgetErrorNotification()` |
| `SCM_ADMIN_OPRID` | Admin for batch validation alerts | `ZZ_SCM_VALID` |
| `OVER_RELEASE_MODE` | `BLOCK` or `WARN` for over-ceiling releases | `ZZ_SCM_RELEASE.SavePreChange` |
| `DEBUG_MODE` | Enable debug logging | `Logger.isDebugMode()` |
| `CACHE_TEST_KEY` | Optional verification key for cache flush | `ZZ_SCM_CACHE` |

### 5.2 Non-Obvious Logic and Workarounds

| Location | Observation |
|----------|-------------|
| `ContractWorkflow.Escalate:243` | "5 business days ≈ 7 calendar days" — rough approximation. TODO IMFSD-4650 calls for proper business day calendar. |
| `CommitmentCheck.CheckAvailability` | Breaks after **first error line** for performance. Comment: "deliberate trade-off." |
| `CommitmentPost.PostEncumbrance` | Uses `ZZ_SCM_AUDIT_SEQ.NEXTVAL` for transaction IDs — this is the **audit** sequence being reused for KK transaction IDs. |
| `RenewalProcessor.ProcessBatchRenewals:129` | CommitWork every 10 rows. Was 50, but ORA-01555 ("snapshot too old") in production forced reduction. |
| `ZZ_SCM_RELEASE.SavePreChange:58-60` | Multi-currency release ceiling check only converts the **current** release to contract currency. Existing releases are summed in their raw amounts. This is acknowledged as incorrect (IMFSD-4650 backlog). |
| `ZZ_SCM_RELEASE.SavePreChange:77-79` | Updating parent contract's `ZZ_CONSUMED_AMT` from child component save event. Comment: "a bit of a hack." |
| `ZZ_SCM_NOTIF.ppl:92` | Fallback hardcoded FROM email: `noreply-scm@imf.org` when config is missing. |
| `DocuSignAdapter.buildEnvelopePayload` | Manual JSON string concatenation. Comment: "fragile but works." |
| `ZZ_SCM_CACHE.ppl:9-12` | Candid commentary: "In a perfect world we wouldn't need this." Config caching was added early and removing it requires retesting everything. |
| `Logger.Info:44-47` | Info logging was commented out for production, then re-enabled because "support keeps asking for logs." |

### 5.3 Reusable vs. One-Off Components

**Reusable:**
- `Validator` class — designed for both online and batch use
- `NotificationHelper` — used by components, workflows, and batch jobs
- `CurrencyConverter` — general-purpose FX utility
- `Logger` — used across all modules
- `CommitmentCheck` / `CommitmentPost` — called from components and batch

**One-Off / Specialized:**
- `DocuSignAdapter` — tightly coupled to DocuSign API
- `RenewalProcessor` — specific to renewal logic
- `ZZ_SCM_CNTRCT_IN.handler.ppl` — specific to inbound integration format

### 5.4 Dead / Deprecated Code

| Location | Status | Details |
|----------|--------|---------|
| `PS_ZZ_SCM_CNTRCT.ZZ_VENDOR_RISK_SCR` | **Deprecated** | Column retained in table but field hidden everywhere (IMFSD-4015). Risk scoring moved to third-party tool. |
| `Validator.isAmountThresholdValid` | **Dead** | Placeholder method, returns `True` unconditionally. Was going to be risk-based validation. See IMFSD-4015. |
| `ZZ_SCM_RECON.ppl:155-162` | **Removed** | Vendor risk score recalculation code removed. Comment block retained for history. |
| `ZZ_SCM_NOTIF.ppl:143-146` | **Commented out** | Archive/delete of old sent notifications. Compliance team requires indefinite retention (IMFSD-3401). |
| `RowInit.ppl:72` | **Commented out** | Old code that made risk score visible. |

### 5.5 Open TODO Items Referenced in Code

| IMFSD | Description | Location |
|-------|-------------|----------|
| IMFSD-4650 | Consolidate inline validation into Validator class | `SavePreChange.ppl:43` |
| IMFSD-4650 | Use proper business day calendar for escalation | `ContractWorkflow.ppl:242` |
| IMFSD-4650 | Fix multi-currency release ceiling check | `ZZ_SCM_RELEASE.SavePreChange:58-60` |
| IMFSD-4650 | Use native JSON when PT is upgraded | `DocuSignAdapter.buildEnvelopePayload:266` |
| IMFSD-4650 | Add counter-signer to DocuSign envelope | `DocuSignAdapter.buildEnvelopePayload:279` |
| IMFSD-2601 | Make approval thresholds configurable | `ContractWorkflow.determineRequiredLevel:264` |

---

## 6. Audit Trail Analysis

### 6.1 Audit Mechanisms

#### 6.1.1 `PS_ZZ_SCM_AUDITLOG` — Field-Level Change History

**Triggered by:** `ZZ_SCM_CNTRCT.SavePostChange.ppl` (lines 39–44)

**What is captured:**

| Field | Content |
|-------|---------|
| `ZZ_AUDIT_SEQ` | Sequence-generated unique ID |
| `BUSINESS_UNIT`, `ZZ_CONTRACT_ID` | Contract identifier |
| `ZZ_AUDIT_ACTION` | `INSERT`, `UPDATE`, `DELETE`, `STATUS_CHG` |
| `ZZ_FIELD_NAME` | The field that changed |
| `ZZ_OLD_VALUE`, `ZZ_NEW_VALUE` | Before/after values |
| `ZZ_AUDIT_DTTM` | Timestamp (auto via `SYSTIMESTAMP DEFAULT`) |
| `ZZ_AUDIT_OPRID` | User who made the change |
| `ZZ_AUDIT_COMMENT` | Optional comment |

**Indexed on:**
- `(BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_AUDIT_DTTM)` — for contract-level audit trail
- `(ZZ_AUDIT_OPRID, ZZ_AUDIT_DTTM)` — for user-level audit trail

**Current State:** Only **status changes** trigger audit log writes in `SavePostChange`. The schema supports field-level tracking (`ZZ_FIELD_NAME`, `ZZ_OLD_VALUE`, `ZZ_NEW_VALUE`) but this is only populated for `ZZ_CNTRCT_STATUS`.

#### 6.1.2 `PS_ZZ_SCM_WFHST` — Workflow History

**Triggered by:** `ContractWorkflow.recordWFAction()` on every approval step

**Actions captured:** `SUB` (submit), `APR` (approve), `REJ` (reject), `RET` (return for rework), `DLG` (delegation), `ESC` (escalation)

**Fields:** Actor OPRID, delegate (if delegated), approval level, timestamp, comments

#### 6.1.3 `PS_ZZ_SCM_NOTFQ` — Notification History

Notifications are never purged (compliance requirement IMFSD-3401). Every notification sent or attempted is retained with: recipient, subject, body, status, retry count, sent timestamp, error messages.

#### 6.1.4 Standard PeopleSoft Audit Fields

Every table includes `LASTUPDDTTM` and `LASTUPDOPRID`, providing basic last-touch auditing. The contract header additionally has `DTTM_CREATED` and `CREATED_BY`.

#### 6.1.5 `Logger` Class — Process Monitor Logs

All modules log to the PeopleSoft Process Monitor message log via `MessageBox()`. This is transient (retained per process monitor retention policy, not indefinitely).

### 6.2 Audit Gaps

| Gap | Severity | Details |
|-----|----------|---------|
| **Field-level audit only covers status changes** | **High** | Despite the audit log schema supporting full field-level tracking, only `ZZ_CNTRCT_STATUS` changes are written. Changes to amounts, dates, vendor, description, etc. are NOT audited beyond `LASTUPDDTTM`/`LASTUPDOPRID`. |
| **Line item changes not audited** | **High** | Adding, modifying, or deleting contract lines produces no audit record. Only the parent header's `LASTUPDDTTM` is updated. |
| **Amendment approvals not in audit log** | **Medium** | Amendment approval/rejection is recorded in `PS_ZZ_SCM_AMEND` (via `ZZ_APPROVED_BY`, `ZZ_APPROVED_DT`) but NOT in `PS_ZZ_SCM_AUDITLOG`. |
| **Release creation not audited** | **Medium** | Creating or modifying releases produces no entry in `PS_ZZ_SCM_AUDITLOG`. The consumed amount update on the header is done via direct SQL, bypassing audit triggers. |
| **IB inbound creates bypass component** | **Medium** | Contracts created via `ZZ_SCM_CNTRCT_IN` (Integration Broker) insert directly into the table with `LASTUPDOPRID = 'IB_INBOUND'`. No audit log row is created, no workflow event is recorded. |
| **Batch operations use generic OPRIDs** | **Low** | Batch processes stamp `ZZ_SCM_RENEW`, `ZZ_SCM_RECON`, `DOCUSIGN_WH` as the OPRID. While identifiable, there is no individual user attribution. |
| **Config table changes not audited** | **Medium** | Changes to `PS_ZZ_SCM_CONFIG` (which controls approval routing, feature flags, DocuSign settings) are not tracked beyond `LASTUPDDTTM`. |
| **Delegation changes not audited** | **Medium** | Adding/modifying/removing approval delegates in `PS_ZZ_SCM_DLGATE` is not logged. |

### 6.3 Compliance-Relevant Queries

The following PS Queries exist for audit/compliance use:

| Query | Purpose | Access |
|-------|---------|--------|
| `ZZ_SCM_AMENDMENT_AUDIT` | Amendment trail with approvals, days-to-approve metric | `ZZ_SCM_ADMIN` only |
| `ZZ_SCM_PENDING_APPROVALS` | Contracts pending approval with age | `ZZ_SCM_ADMIN` (all), `ZZ_SCM_APPROVER` (own) |
| `ZZ_SCM_ESIGN_STATUS` | E-sign tracking, identifies stuck envelopes | `ZZ_SCM_ADMIN` |

---

## 7. Risk Assessment

### 7.1 Security Risks

| ID | Risk | Severity | Location | Details |
|----|------|----------|----------|---------|
| SEC-01 | **SQL Injection in SQR** | **High** | `ZZ_SCM_RPT01.sqr:109–117` | Dynamic WHERE clause built via string concatenation from run control values: `$where_clause = ... || '''' || $rc_bu || ''''`. If `$rc_bu` is not sanitized, SQL injection is possible. Standard PS run control should limit this to authenticated users, but it is still a risk. |
| SEC-02 | **Hardcoded fallback email** | **Low** | `ZZ_SCM_NOTIF.ppl:92` | `&sFromAddr = "noreply-scm@imf.org"` — not a credential, but hardcoded org-specific values make the code less portable and could leak internal domain info. |
| SEC-03 | **DocuSign token in config table** | **Medium** | `DocuSignAdapter.getAuthToken()` | Auth token stored in `PS_ZZ_SCM_CONFIG` as an encrypted reference. The code comment calls this "a bit of a hack." If the encryption is weak or the config table is broadly readable, the token could be exposed. |
| SEC-04 | **No input validation on IB inbound** | **Medium** | `ZZ_SCM_CNTRCT_IN.handler.ppl` | The inbound handler checks for required fields but does **not** validate the content of those fields (e.g., no SETID existence check, no BU access check, no vendor status check). A caller could create a contract with an invalid or inactive vendor. |
| SEC-05 | **PSUSER has full DML on all tables** | **Low** | `ZZ_SCM_TABLES.sql:341–353` | Standard PS pattern, but means any user with `PSUSER` access can directly manipulate any ZZ_SCM table. Row-level security depends on PeopleSoft's application-layer controls. |

### 7.2 Data Integrity Risks

| ID | Risk | Severity | Location | Details |
|----|------|----------|----------|---------|
| INT-01 | **Amendment count race condition** | **Medium** | `Validator.ValidateHeaderForSave`, README | Known issue: `ZZ_AMENDMENT_CNT` on the header can become out of sync with actual amendment count. The `ZZ_SCM_RECON` batch auto-fixes this nightly, but a window exists for incorrect data. |
| INT-02 | **Multi-currency release ceiling check is incorrect** | **Medium** | `ZZ_SCM_RELEASE.SavePreChange:58–60` | Acknowledged in code: existing releases are summed in their raw currencies, not converted to a common base. Only the *current* release is converted. This means the ceiling check can be wrong for multi-currency release portfolios. |
| INT-03 | **Parent consumed amount updated via direct SQL** | **Medium** | `ZZ_SCM_RELEASE.SavePreChange:79` | The consumed amount on the contract header is updated directly from the release save event via `SQLExec UPDATE`, bypassing any component-level validation or audit logging. |
| INT-04 | **No referential integrity constraints** | **Low** | `ZZ_SCM_TABLES.sql` | The DDL defines primary keys and indexes but **no foreign key constraints**. Referential integrity between contract → lines, amendments → amendment lines, etc. is enforced only by application logic. Orphaned records are possible if application logic has bugs. |
| INT-05 | **Renewal commit window** | **Low** | `RenewalProcessor:126–131` | Commit every 10 rows means a crash between commits could leave partially processed renewals. The NOT EXISTS check in `ZZ_SCM_RENEW` Step 02 prevents duplicate renewals on re-run, which mitigates this. |
| INT-06 | **Budget posting failure is non-blocking** | **Medium** | `ZZ_SCM_CNTRCT.SavePostChange:81–90` | If KK posting fails, the contract is still activated with `ZZ_BUDGET_STATUS = 'ERR'`. This means contracts can be active without proper budget encumbrance. A budget error notification is queued, but manual intervention is required. |

### 7.3 Performance Risks

| ID | Risk | Severity | Location | Details |
|----|------|----------|----------|---------|
| PERF-01 | **Full table scan in batch validation** | **Medium** | `ZZ_SCM_VALID.ppl:52–54` | The batch validation query selects all active contracts (`ZZ_CNTRCT_STATUS = 'ACT'`). There is an index on `(ZZ_CNTRCT_STATUS, ZZ_APPROVAL_PATH, BUSINESS_UNIT)` which should help, but as the contract volume grows, this could become slow. |
| PERF-02 | **Row-by-row processing in all batch jobs** | **Medium** | All App Engines | All batch jobs use row-by-row `Fetch` loops with periodic `CommitWork()`. None use PeopleSoft Set Processing (`%InsertSelect`, `%UpdateStats`). For large volumes, this will be significantly slower than set-based approaches. The `ZZ_SCM_RENEW` Step 02 defines a `%InsertSelect` SQL but the actual processing in Step 03 is still row-by-row. |
| PERF-03 | **Notification queue unbounded growth** | **Medium** | `PS_ZZ_SCM_NOTFQ` | Notifications are never deleted (compliance requirement). The queue table will grow indefinitely. The index on `(ZZ_NOTIF_STATUS, DTTM_CREATED)` helps for batch processing, but table maintenance (statistics, storage) will be needed. |
| PERF-04 | **Config table read on every Logger instantiation** | **Low** | `Logger.isDebugMode()` | Every time a Logger is created, it queries `PS_ZZ_SCM_CONFIG` for the `DEBUG_MODE` flag. In batch loops creating many Logger instances, this could add up. The `ZZ_SCM_CACHE` utility exists partly because of this caching concern. |
| PERF-05 | **Correlated subquery in RPT03 vendor releases** | **Low** | `ZZ_SCM_RPT03.sqr:121–137` | For each vendor, a separate `Get-Vendor-Releases` procedure executes a SUM query. This is an N+1 pattern; a single query with a join or subselect would be more efficient. |
| PERF-06 | **Missing index on notification retry** | **Low** | `ZZ_SCM_NOTIF.ppl:44` | The retry query filters on `ZZ_NOTIF_STATUS = 'ERR' AND ZZ_PROC_INSTANCE IS NULL AND ZZ_RETRY_CNT < 3`. The existing index is `(ZZ_NOTIF_STATUS, DTTM_CREATED)`. Adding `ZZ_RETRY_CNT` to the index would help. |

### 7.4 Maintainability Risks

| ID | Risk | Severity | Details |
|----|------|----------|---------|
| MAINT-01 | **Duplicated validation logic** | **Medium** | Validation exists in both `SavePreChange.ppl` (inline checks from 2018) and `Validator` class (IMFSD-3501 refactoring). The migration is explicitly incomplete (TODO IMFSD-4650). This means fixes must be applied in two places. |
| MAINT-02 | **Hardcoded approval thresholds** | **Medium** | `$50K / $200K` thresholds are hardcoded in `ContractWorkflow.determineRequiredLevel()`. Comment acknowledges IMFSD-2601 was deprioritized. Any threshold change requires a code change. |
| MAINT-03 | **Manual JSON construction** | **Medium** | `DocuSignAdapter.buildEnvelopePayload()` builds JSON via string concatenation. Any change to the DocuSign API payload structure requires careful string manipulation. No escaping of special characters in contract IDs. |
| MAINT-04 | **IMFSD-4650 omnibus backlog** | **High** | At least 5 different code TODOs reference IMFSD-4650 as the catch-all backlog item. This suggests deferred tech debt is accumulating without prioritization. |
| MAINT-05 | **No unit test infrastructure** | **High** | The repository contains no tests. PeopleSoft does not have native unit testing, but there are no PTF (PeopleSoft Test Framework) scripts or external test harnesses visible. All validation is manual. |
| MAINT-06 | **Scattered configuration** | **Low** | Module behavior is controlled by `PS_ZZ_SCM_CONFIG` entries, but there is no documentation of required configuration keys or their valid values. Discoverability relies on reading the code. |

### 7.5 Compliance Concerns

| ID | Concern | Details |
|----|---------|---------|
| COMP-01 | **Audit coverage gaps** | As detailed in §6.2, field-level changes (amounts, dates, vendors), line item changes, and release creation are not audited. For SOX or similar compliance, this may be insufficient. |
| COMP-02 | **Budget bypass on KK failure** | Contracts can be activated without successful budget encumbrance (INT-06). This could allow spending beyond approved budgets. |
| COMP-03 | **No segregation of duties enforcement** | The code does not check whether the approver is different from the submitter. `ContractWorkflow.Approve()` accepts any OPRID that maps to the required level. |
| COMP-04 | **IB inbound bypasses approval** | Contracts created via `ZZ_SCM_CNTRCT_IN` are inserted as DFT, which is correct. However, there is no validation that the caller is authorized beyond the IB security profile (`ZZ_SCM_IB_SECURITY`). |
| COMP-05 | **Notification retention** | Notifications (including those containing contract details in the body text) are retained indefinitely per compliance requirement. However, there is no data classification or access restriction on `PS_ZZ_SCM_NOTFQ` beyond standard PS security. |

---

## Appendix A: File Inventory

| Path | Type | Lines | Key IMFSD |
|------|------|-------|-----------|
| `sql/ZZ_SCM_TABLES.sql` | DDL | 360 | 1001, 1540, 1780, 2401, 3102, 3401, 4201, 4380 |
| `src/peoplecode/app_packages/.../Validator.ppl` | App Class | 304 | 3501, 4520, 4650 |
| `src/peoplecode/app_packages/.../ContractWorkflow.ppl` | App Class | 338 | 1001, 3055, 4555 |
| `src/peoplecode/app_packages/.../CommitmentCheck.ppl` | App Class | 134 | 3102, 3280, 3650 |
| `src/peoplecode/app_packages/.../CommitmentPost.ppl` | App Class | 169 | 3102, 4600 |
| `src/peoplecode/app_packages/.../DocuSignAdapter.ppl` | App Class | 290 | 4201, 4410 |
| `src/peoplecode/app_packages/.../RenewalProcessor.ppl` | App Class | 200 | 1600, 4520 |
| `src/peoplecode/app_packages/.../NotificationHelper.ppl` | App Class | 181 | 1050, 4380 |
| `src/peoplecode/app_packages/.../CurrencyConverter.ppl` | App Class | 138 | 1050, 2401, 3200 |
| `src/peoplecode/app_packages/.../Logger.ppl` | App Class | 77 | 1001, 3501 |
| `src/peoplecode/components/ZZ_SCM_CNTRCT.SavePreChange.ppl` | Comp PC | 146 | 1001, 3102, 3501, 4201 |
| `src/peoplecode/components/ZZ_SCM_CNTRCT.SavePostChange.ppl` | Comp PC | 137 | 1001, 3055, 3102, 4201, 4380 |
| `src/peoplecode/components/ZZ_SCM_CNTRCT.RowInit.ppl` | Comp PC | 74 | 1001, 4201 |
| `src/peoplecode/components/ZZ_SCM_CNTRCT.ZZ_CNTRCT_STATUS.FieldChange.ppl` | Comp PC | 68 | 1001, 2890, 4201 |
| `src/peoplecode/components/ZZ_SCM_RELEASE.SavePreChange.ppl` | Comp PC | 79 | 1540, 3200 |
| `src/peoplecode/app_engine/ZZ_SCM_NOTIF.ppl` | App Engine | 149 | 1050, 4380 |
| `src/peoplecode/app_engine/ZZ_SCM_RENEW.ppl` | App Engine | 128 | 1600, 4520 |
| `src/peoplecode/app_engine/ZZ_SCM_RECON.ppl` | App Engine | 178 | 1250, 3102, 4555 |
| `src/peoplecode/app_engine/ZZ_SCM_VALID.ppl` | App Engine | 100 | 4401 |
| `src/peoplecode/app_engine/ZZ_SCM_CACHE.ppl` | App Engine | 76 | 1700 |
| `src/component_interfaces/ZZ_SCM_CNTRCT_CI.ppl` | CI | 178 | 1200, 2600 |
| `src/integration_broker/ZZ_SCM_CNTRCT_IN.handler.ppl` | IB Handler | 126 | 1200, 3650 |
| `src/integration_broker/ZZ_SCM_DOCUSIGN_IN.handler.ppl` | IB Handler | 43 | 4201 |
| `src/sqr/ZZ_SCM_RPT01.sqr` | SQR | 208 | 1100, 3150 |
| `src/sqr/ZZ_SCM_RPT02.sqr` | SQR | 168 | 1150, 4520 |
| `src/sqr/ZZ_SCM_RPT03.sqr` | SQR | 158 | 1300, 2500 |
| `src/sqr/ZZ_SCM_RPT04.sqr` | SQR | 156 | 2401 |

## Appendix B: Glossary

| Term | Definition |
|------|-----------|
| AWE | Approval Workflow Engine — PeopleSoft's standard approval framework |
| BU | Business Unit |
| CI | Component Interface — PeopleSoft API for programmatic component access |
| DFT / PND / ACT / EXP / CLS / CAN / REJ | Contract lifecycle statuses |
| EFFDT | Effective Date — PeopleSoft's mechanism for time-versioned records |
| FSCM | Financials and Supply Chain Management |
| IB | Integration Broker — PeopleSoft's middleware/messaging platform |
| KK | Commitment Control — PeopleSoft's budgetary control module |
| MSTR / BLNK / FXP / OPEN | Contract types: Master, Blanket, Fixed Price, Open/Call-Off |
| PT | PeopleTools — the PeopleSoft development platform |
| SETID | Set ID — PeopleSoft's mechanism for sharing data across business units |
| SQR | Structured Query Report — PeopleSoft reporting language |
| ZZ_SCM | Module prefix for all custom Supplier Contract Management objects |
