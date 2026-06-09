-- ============================================================================
-- PeopleSoft Custom Module: Supplier Contract Management (ZZ_SCM)
-- FSCM 9.2 Custom Development
-- 
-- Schema DDL - Oracle
-- 
-- Original Author: R. Krishnamurthy
-- Created: 2018-03-14 (IMFSD-1001 - Initial module deployment)
-- 
-- Change History:
--   2018-03-14  rkrishna  IMFSD-1001  Initial creation
--   2019-06-20  rkrishna  IMFSD-1540  Added PS_ZZ_SCM_RELEASE table
--   2020-11-04  mbartlett IMFSD-1923  Added VENDOR_RISK_SCORE col (deprecated)
--   2021-08-15  jchen     IMFSD-2401  Multi-line amendments support
--   2022-09-10  jchen     IMFSD-3102  KK integration columns
--   2023-11-22  mbartlett IMFSD-4201  E-signature support columns
--   2024-01-08  jchen     IMFSD-4380  Notification performance columns
-- ============================================================================

-- -----------------------------------------------
-- PS_ZZ_SCM_CNTRCT - Contract Header
-- Core table holding all supplier contracts
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_CNTRCT (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    SETID               VARCHAR2(5)     NOT NULL,
    VENDOR_ID           VARCHAR2(10)    NOT NULL,
    DESCR254            VARCHAR2(254),
    ZZ_CNTRCT_STATUS    VARCHAR2(3)     NOT NULL,  -- DFT/PND/ACT/EXP/CLS/CAN
    ZZ_CNTRCT_TYPE      VARCHAR2(4)     NOT NULL,  -- MSTR/BLNK/FXP/OPEN
    CURRENCY_CD         VARCHAR2(3)     NOT NULL,
    ZZ_TOTAL_AMT        NUMBER(18,3)    DEFAULT 0,
    ZZ_CONSUMED_AMT     NUMBER(18,3)    DEFAULT 0,
    ZZ_START_DT         DATE            NOT NULL,
    ZZ_END_DT           DATE,
    ZZ_ORIG_START_DT    DATE,
    ZZ_AUTO_RENEW_FLG   VARCHAR2(1)     DEFAULT 'N',
    ZZ_RENEW_TERM_MTHS  NUMBER(3)       DEFAULT 0,
    ZZ_ESIGN_REQD       VARCHAR2(1)     DEFAULT 'N',  -- IMFSD-4201
    ZZ_ESIGN_STATUS     VARCHAR2(3),                   -- IMFSD-4201: PND/SNT/CMP/ERR
    ZZ_ESIGN_ENVLP_ID   VARCHAR2(64),                  -- IMFSD-4201: DocuSign envelope
    ZZ_APPROVAL_PATH    VARCHAR2(3)     DEFAULT 'LEG', -- LEG=legacy, AWE=AWE (IMFSD-3055)
    ZZ_BUDGET_STATUS    VARCHAR2(3),                    -- IMFSD-3102: VLD/ERR/PND/NA
    ZZ_KK_TRAN_ID       VARCHAR2(20),                   -- IMFSD-3102: commitment ctrl ref
    ZZ_AMENDMENT_CNT    NUMBER(4)       DEFAULT 0,
    ZZ_PARENT_CNTRCT    VARCHAR2(15),                   -- populated on renewals
    -- DEPRECATED: IMFSD-4015 removed risk scoring feature, column kept for history
    ZZ_VENDOR_RISK_SCR  NUMBER(3),
    EFFDT               DATE            NOT NULL,
    EFF_STATUS          VARCHAR2(1)     DEFAULT 'A',
    COMMENTS_2000       VARCHAR2(2000),
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    DTTM_CREATED        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    CREATED_BY          VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_CNTRCT PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, EFFDT)
);

-- Performance index: lookup by vendor across BUs
-- Added IMFSD-1455 after slow vendor search page reported by procurement team
CREATE INDEX PS_ZZ_SCM_CNTR_01 ON PS_ZZ_SCM_CNTRCT 
    (SETID, VENDOR_ID, ZZ_CNTRCT_STATUS);

-- Index for renewal batch job (IMFSD-2103) - finds expiring contracts
CREATE INDEX PS_ZZ_SCM_CNTR_02 ON PS_ZZ_SCM_CNTRCT 
    (ZZ_AUTO_RENEW_FLG, ZZ_END_DT, ZZ_CNTRCT_STATUS);

-- IMFSD-4380: speeds up the approval worklist query
CREATE INDEX PS_ZZ_SCM_CNTR_03 ON PS_ZZ_SCM_CNTRCT 
    (ZZ_CNTRCT_STATUS, ZZ_APPROVAL_PATH, BUSINESS_UNIT);


-- -----------------------------------------------
-- PS_ZZ_SCM_LINES - Contract Line Items
-- Individual line items (goods/services) on each contract
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_LINES (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_LINE_NBR         NUMBER(5)       NOT NULL,
    DESCR               VARCHAR2(30),
    DESCR254            VARCHAR2(254),
    ITM_ID              VARCHAR2(18),
    ITM_ID_VNDR         VARCHAR2(25),
    CATEGORY_ID         VARCHAR2(5),
    ZZ_LINE_AMT         NUMBER(18,3)    DEFAULT 0,
    ZZ_CONSUMED_AMT     NUMBER(18,3)    DEFAULT 0,
    UNIT_OF_MEASURE     VARCHAR2(3),
    QTY                 NUMBER(16,4),
    PRICE               NUMBER(16,4),
    CURRENCY_CD         VARCHAR2(3)     NOT NULL,
    ZZ_LINE_STATUS      VARCHAR2(3)     DEFAULT 'ACT',
    TAX_CD              VARCHAR2(8),
    BUSINESS_UNIT_GL    VARCHAR2(5),
    ACCOUNT             VARCHAR2(10),
    DEPTID              VARCHAR2(10),
    FUND_CODE           VARCHAR2(5),
    PROGRAM_CODE        VARCHAR2(5),
    -- KK fields (IMFSD-3102)
    ZZ_KK_AMOUNT        NUMBER(18,3)    DEFAULT 0,
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_LINES PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_LINE_NBR)
);

CREATE INDEX PS_ZZ_SCM_LINE_01 ON PS_ZZ_SCM_LINES 
    (ITM_ID, BUSINESS_UNIT);


-- -----------------------------------------------
-- PS_ZZ_SCM_AMEND - Amendment Header
-- Tracks modifications to active contracts
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_AMEND (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_AMEND_SEQ        NUMBER(4)       NOT NULL,
    ZZ_AMEND_TYPE       VARCHAR2(3)     NOT NULL,   -- AMT/TRM/SCP/OTH
    ZZ_AMEND_STATUS     VARCHAR2(3)     NOT NULL,   -- DFT/PND/APR/REJ/CAN
    ZZ_AMEND_REASON     VARCHAR2(254),
    ZZ_PREV_AMT         NUMBER(18,3),
    ZZ_NEW_AMT          NUMBER(18,3),
    ZZ_PREV_END_DT      DATE,
    ZZ_NEW_END_DT       DATE,
    CURRENCY_CD         VARCHAR2(3),
    -- multi-currency support (IMFSD-2401)
    ZZ_AMEND_RATE_TYPE  VARCHAR2(5),
    ZZ_AMEND_RATE       NUMBER(14,8),
    ZZ_AMEND_BASE_AMT   NUMBER(18,3),    -- amount in base currency
    ZZ_REQUESTOR_ID     VARCHAR2(30),
    ZZ_APPROVED_BY      VARCHAR2(30),
    ZZ_APPROVED_DT      DATE,
    DTTM_CREATED        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    CREATED_BY          VARCHAR2(30),
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_AMEND PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_AMEND_SEQ)
);


-- -----------------------------------------------
-- PS_ZZ_SCM_AMDLN - Amendment Line Items  (IMFSD-2401)
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_AMDLN (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_AMEND_SEQ        NUMBER(4)       NOT NULL,
    ZZ_LINE_NBR         NUMBER(5)       NOT NULL,
    ZZ_AMDLN_ACTION     VARCHAR2(3)     NOT NULL,   -- ADD/CHG/DEL
    ZZ_PREV_LINE_AMT    NUMBER(18,3),
    ZZ_NEW_LINE_AMT     NUMBER(18,3),
    DESCR254            VARCHAR2(254),
    ITM_ID              VARCHAR2(18),
    CATEGORY_ID         VARCHAR2(5),
    UNIT_OF_MEASURE     VARCHAR2(3),
    QTY                 NUMBER(16,4),
    PRICE               NUMBER(16,4),
    CURRENCY_CD         VARCHAR2(3),
    ZZ_AMEND_RATE       NUMBER(14,8),
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_AMDLN PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_AMEND_SEQ, ZZ_LINE_NBR)
);


-- -----------------------------------------------
-- PS_ZZ_SCM_RELEASE - Releases / Call-Offs
-- Purchase orders placed against blanket/open contracts
-- IMFSD-1540 initial; IMFSD-2819 added PO reference
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_RELEASE (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_RELEASE_NBR      NUMBER(6)       NOT NULL,
    ZZ_RELEASE_DT       DATE            NOT NULL,
    ZZ_RELEASE_AMT      NUMBER(18,3)    NOT NULL,
    CURRENCY_CD         VARCHAR2(3)     NOT NULL,
    ZZ_LINE_NBR         NUMBER(5),       -- optional: ties to specific contract line
    PO_ID               VARCHAR2(10),    -- IMFSD-2819: cross-ref to PO
    BUSINESS_UNIT_PO    VARCHAR2(5),     -- IMFSD-2819
    ZZ_RELEASE_STATUS   VARCHAR2(3)     DEFAULT 'ACT',
    REQUESTOR_ID        VARCHAR2(30),
    DTTM_CREATED        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    CREATED_BY          VARCHAR2(30),
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_RELEASE PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_RELEASE_NBR)
);

-- Index for PO cross-reference lookup
CREATE INDEX PS_ZZ_SCM_REL_01 ON PS_ZZ_SCM_RELEASE 
    (BUSINESS_UNIT_PO, PO_ID);


-- -----------------------------------------------
-- PS_ZZ_SCM_WFHST - Workflow/Approval History
-- Tracks all approval actions across both legacy and AWE paths
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_WFHST (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_WF_SEQ           NUMBER(6)       NOT NULL,
    ZZ_WF_ACTION        VARCHAR2(3)     NOT NULL,   -- SUB/APR/REJ/RET/DLG/ESC
    ZZ_WF_PATH          VARCHAR2(3)     NOT NULL,   -- LEG/AWE
    ZZ_WF_LEVEL         NUMBER(2),
    ZZ_ACTOR_OPRID      VARCHAR2(30),
    ZZ_DELEGATE_FROM    VARCHAR2(30),               -- populated if acting as delegate
    ZZ_ACTION_DT        DATE            NOT NULL,
    ZZ_ACTION_DTTM      TIMESTAMP       DEFAULT SYSTIMESTAMP,
    COMMENTS_2000       VARCHAR2(2000),
    CONSTRAINT PK_ZZ_SCM_WFHST PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_WF_SEQ)
);

CREATE INDEX PS_ZZ_SCM_WFHST01 ON PS_ZZ_SCM_WFHST 
    (ZZ_ACTOR_OPRID, ZZ_ACTION_DT);


-- -----------------------------------------------
-- PS_ZZ_SCM_NOTFQ - Notification Queue
-- Holds pending notifications for batch processing
-- IMFSD-4380: added RETRY_CNT and PROC_INST for perf
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_NOTFQ (
    ZZ_NOTIF_ID         NUMBER(10)      NOT NULL,
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_NOTIF_TYPE       VARCHAR2(4)     NOT NULL,   -- APRV/EXPR/RNWL/ESIG/RJCT
    ZZ_NOTIF_STATUS     VARCHAR2(3)     DEFAULT 'NEW', -- NEW/PRC/SNT/ERR
    ZZ_RECIPIENT_ID     VARCHAR2(30)    NOT NULL,
    ZZ_RECIPIENT_EMAIL  VARCHAR2(70),
    ZZ_SUBJECT          VARCHAR2(254),
    ZZ_BODY_TEXT        CLOB,
    ZZ_RETRY_CNT        NUMBER(2)       DEFAULT 0,     -- IMFSD-4380
    ZZ_PROC_INSTANCE    NUMBER(10),                     -- IMFSD-4380: batch run ID
    ZZ_ERROR_MSG        VARCHAR2(254),
    DTTM_CREATED        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    ZZ_SENT_DTTM        TIMESTAMP,
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_NOTFQ PRIMARY KEY (ZZ_NOTIF_ID)
);

-- IMFSD-4380: replaces full table scan in notification batch
CREATE INDEX PS_ZZ_SCM_NOTFQ01 ON PS_ZZ_SCM_NOTFQ 
    (ZZ_NOTIF_STATUS, DTTM_CREATED);

-- Sequence for notification IDs
CREATE SEQUENCE ZZ_SCM_NOTIF_SEQ START WITH 100001 INCREMENT BY 1 NOCACHE;


-- -----------------------------------------------
-- PS_ZZ_SCM_RUNCTRL - Run Control
-- Standard PeopleSoft run control for batch jobs
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_RUNCTRL (
    OPRID               VARCHAR2(30)    NOT NULL,
    RUN_CNTL_ID         VARCHAR2(30)    NOT NULL,
    BUSINESS_UNIT       VARCHAR2(5),
    ZZ_CONTRACT_ID      VARCHAR2(15),
    ZZ_PROCESS_TYPE     VARCHAR2(4),    -- NOTF/RENW/RECN/VALD/CACH
    ZZ_DATE_FROM        DATE,
    ZZ_DATE_TO          DATE,
    ZZ_VENDOR_ID        VARCHAR2(10),
    ZZ_CNTRCT_STATUS    VARCHAR2(3),
    ZZ_DAYS_BEFORE_EXP  NUMBER(4)       DEFAULT 90,
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_RUNCTRL PRIMARY KEY (OPRID, RUN_CNTL_ID)
);


-- -----------------------------------------------
-- PS_ZZ_SCM_CONFIG - Module Configuration
-- Key-value config pairs for the SCM module
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_CONFIG (
    SETID               VARCHAR2(5)     NOT NULL,
    ZZ_CONFIG_KEY       VARCHAR2(30)    NOT NULL,
    ZZ_CONFIG_VALUE     VARCHAR2(254),
    ZZ_CONFIG_DESC      VARCHAR2(100),
    EFFDT               DATE            NOT NULL,
    EFF_STATUS          VARCHAR2(1)     DEFAULT 'A',
    LASTUPDDTTM        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_CONFIG PRIMARY KEY (SETID, ZZ_CONFIG_KEY, EFFDT)
);


-- -----------------------------------------------
-- PS_ZZ_SCM_DLGATE - Approval Delegation
-- Allows approvers to delegate authority for a time period
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_DLGATE (
    ZZ_DELEGATOR_ID     VARCHAR2(30)    NOT NULL,
    ZZ_DELEGATE_ID      VARCHAR2(30)    NOT NULL,
    ZZ_DLG_START_DT     DATE            NOT NULL,
    ZZ_DLG_END_DT       DATE            NOT NULL,
    ZZ_DLG_LEVEL        NUMBER(2),      -- NULL = all levels
    ZZ_DLG_BU           VARCHAR2(5),    -- NULL = all BUs
    ZZ_DLG_STATUS       VARCHAR2(1)     DEFAULT 'A',
    DTTM_CREATED        TIMESTAMP       DEFAULT SYSTIMESTAMP,
    CREATED_BY          VARCHAR2(30),
    CONSTRAINT PK_ZZ_SCM_DLGATE PRIMARY KEY (ZZ_DELEGATOR_ID, ZZ_DELEGATE_ID, ZZ_DLG_START_DT)
);


-- -----------------------------------------------
-- PS_ZZ_SCM_AUDITLOG - Audit/Change History (IMFSD-3401)
-- Added for compliance after 2022 audit finding
-- -----------------------------------------------
CREATE TABLE PS_ZZ_SCM_AUDITLOG (
    ZZ_AUDIT_SEQ        NUMBER(12)      NOT NULL,
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(15)    NOT NULL,
    ZZ_AUDIT_ACTION     VARCHAR2(10)    NOT NULL,   -- INSERT/UPDATE/DELETE/STATUS_CHG
    ZZ_FIELD_NAME       VARCHAR2(30),
    ZZ_OLD_VALUE        VARCHAR2(254),
    ZZ_NEW_VALUE        VARCHAR2(254),
    ZZ_AUDIT_DTTM       TIMESTAMP       DEFAULT SYSTIMESTAMP,
    ZZ_AUDIT_OPRID      VARCHAR2(30)    NOT NULL,
    ZZ_AUDIT_COMMENT    VARCHAR2(254),
    CONSTRAINT PK_ZZ_SCM_AUDIT PRIMARY KEY (ZZ_AUDIT_SEQ)
);

CREATE SEQUENCE ZZ_SCM_AUDIT_SEQ START WITH 1 INCREMENT BY 1 NOCACHE;

-- For compliance reporting: who changed what and when
CREATE INDEX PS_ZZ_SCM_AUD_01 ON PS_ZZ_SCM_AUDITLOG 
    (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_AUDIT_DTTM);

CREATE INDEX PS_ZZ_SCM_AUD_02 ON PS_ZZ_SCM_AUDITLOG 
    (ZZ_AUDIT_OPRID, ZZ_AUDIT_DTTM);


-- -----------------------------------------------
-- GRANTS - Application schema grants
-- The PS app ID (PSUSER) needs DML access.
-- Batch accounts get read-only plus specific tables.
-- -----------------------------------------------
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_CNTRCT TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_LINES TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_AMEND TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_AMDLN TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_RELEASE TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_WFHST TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_NOTFQ TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_RUNCTRL TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_CONFIG TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_DLGATE TO PSUSER;
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_AUDITLOG TO PSUSER;
GRANT SELECT ON ZZ_SCM_NOTIF_SEQ TO PSUSER;
GRANT SELECT ON ZZ_SCM_AUDIT_SEQ TO PSUSER;

-- Batch processing account (read + queue table write)
GRANT SELECT ON PS_ZZ_SCM_CNTRCT TO PSBATCH;
GRANT SELECT ON PS_ZZ_SCM_LINES TO PSBATCH;
GRANT SELECT, INSERT, UPDATE ON PS_ZZ_SCM_NOTFQ TO PSBATCH;
GRANT SELECT ON PS_ZZ_SCM_CONFIG TO PSBATCH;
GRANT SELECT ON ZZ_SCM_NOTIF_SEQ TO PSBATCH;
