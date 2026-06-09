-- ============================================================
-- Migration: IMFSD-2401 - Multi-Line Amendments
-- Date: 2021-08-15
-- Author: J.Chen
-- Description: Adds amendment line-level table and modifies
--              amendment header to support the new multi-line model
-- ============================================================

-- New table for amendment line items
CREATE TABLE PS_ZZ_SCM_AMDLN (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_CONTRACT_ID      VARCHAR2(20)    NOT NULL,
    ZZ_AMEND_SEQ        NUMBER(4)       NOT NULL,
    ZZ_LINE_NBR         NUMBER(5)       NOT NULL,
    ZZ_AMDLN_ACTION     VARCHAR2(3)     NOT NULL,  -- ADD/CHG/DEL
    DESCR254            VARCHAR2(254),
    ZZ_PREV_LINE_AMT    NUMBER(18,2),
    ZZ_NEW_LINE_AMT     NUMBER(18,2),
    CURRENCY_CD         VARCHAR2(3),
    ZZ_AMEND_RATE_TYPE  VARCHAR2(5),
    ZZ_AMEND_RATE       NUMBER(16,8),
    ZZ_AMEND_BASE_AMT   NUMBER(18,2),
    LASTUPDDTTM         TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30)
);

ALTER TABLE PS_ZZ_SCM_AMDLN ADD CONSTRAINT PK_ZZ_SCM_AMDLN 
    PRIMARY KEY (BUSINESS_UNIT, ZZ_CONTRACT_ID, ZZ_AMEND_SEQ, ZZ_LINE_NBR);

-- Add multi-currency columns to amendment header
ALTER TABLE PS_ZZ_SCM_AMEND ADD (
    CURRENCY_CD         VARCHAR2(3),
    ZZ_AMEND_RATE_TYPE  VARCHAR2(5),
    ZZ_AMEND_RATE       NUMBER(16,8),
    ZZ_AMEND_BASE_AMT   NUMBER(18,2)
);

-- Backfill currency from parent contract
UPDATE PS_ZZ_SCM_AMEND A SET CURRENCY_CD = (
    SELECT C.CURRENCY_CD FROM PS_ZZ_SCM_CNTRCT C
    WHERE C.BUSINESS_UNIT = A.BUSINESS_UNIT
    AND C.ZZ_CONTRACT_ID = A.ZZ_CONTRACT_ID
    AND C.EFFDT = (SELECT MAX(EFFDT) FROM PS_ZZ_SCM_CNTRCT
        WHERE BUSINESS_UNIT = C.BUSINESS_UNIT
        AND ZZ_CONTRACT_ID = C.ZZ_CONTRACT_ID)
) WHERE A.CURRENCY_CD IS NULL;

COMMIT;

-- Grant access
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_AMDLN TO PSUSER;
