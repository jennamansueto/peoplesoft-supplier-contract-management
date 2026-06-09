-- ============================================================
-- Migration: IMFSD-1250 - Approval Delegation
-- Date: 2019-01-10
-- Author: R.Krishnamurthy
-- Description: Add delegation support for approval workflow
-- ============================================================

CREATE TABLE PS_ZZ_SCM_DLGATE (
    BUSINESS_UNIT       VARCHAR2(5)     NOT NULL,
    ZZ_DELEGATOR_ID     VARCHAR2(30)    NOT NULL,
    ZZ_DELEGATE_ID      VARCHAR2(30)    NOT NULL,
    ZZ_DLGATE_FROM_DT   DATE            NOT NULL,
    ZZ_DLGATE_TO_DT     DATE            NOT NULL,
    ZZ_DLGATE_STATUS    VARCHAR2(1)     DEFAULT 'A',  -- A=Active, I=Inactive
    LASTUPDDTTM         TIMESTAMP       DEFAULT SYSTIMESTAMP,
    LASTUPDOPRID        VARCHAR2(30)
);

ALTER TABLE PS_ZZ_SCM_DLGATE ADD CONSTRAINT PK_ZZ_SCM_DLGATE
    PRIMARY KEY (BUSINESS_UNIT, ZZ_DELEGATOR_ID, ZZ_DELEGATE_ID, ZZ_DLGATE_FROM_DT);

-- Grant
GRANT SELECT, INSERT, UPDATE, DELETE ON PS_ZZ_SCM_DLGATE TO PSUSER;

COMMIT;
