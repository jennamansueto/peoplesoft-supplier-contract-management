-- ============================================================
-- Migration: IMFSD-3102 - Commitment Control (KK) Integration
-- Date: 2022-09-15
-- Author: J.Chen
-- Description: Adds budget-related columns to contract header
--              for integration with KK pre-encumbrance ledger
-- ============================================================

-- Add KK integration columns
ALTER TABLE PS_ZZ_SCM_CNTRCT ADD (
    ZZ_BUDGET_STATUS    VARCHAR2(10) DEFAULT 'N/A',
    ZZ_KK_TRAN_ID       VARCHAR2(30)
);

COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_BUDGET_STATUS IS 'V=Valid, E=Error, P=Pending, N/A=Not Applicable';
COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_KK_TRAN_ID IS 'Reference to KK_BD_EXP_AET transaction';

-- Only contracts from BUs with KK enabled need budget checking
-- Default all existing to N/A
UPDATE PS_ZZ_SCM_CNTRCT SET ZZ_BUDGET_STATUS = 'N/A' WHERE ZZ_BUDGET_STATUS IS NULL;

-- Add config for KK-enabled business units
INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'KK_ENABLED_BUS', 'GL001,GL002,TR001', 'Comma-separated list of BUs with KK budget checking enabled', DATE '2022-09-15', 'A', SYSTIMESTAMP, 'DBA_JCHEN');

INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'KK_TOLERANCE', '0.005', 'Budget check tolerance (0.5%) for FX rounding', DATE '2022-09-15', 'A', SYSTIMESTAMP, 'DBA_JCHEN');

-- Add chartfield columns to lines (needed for KK posting)
ALTER TABLE PS_ZZ_SCM_LINES ADD (
    ACCOUNT     VARCHAR2(10),
    DEPTID      VARCHAR2(10),
    FUND_CODE   VARCHAR2(5)
);

COMMIT;
