-- ============================================================
-- Migration: IMFSD-3055 - AWE Workflow Engine Support
-- Date: 2022-06-20
-- Author: J.Chen
-- Description: Adds approval path column to contract header
--              and supporting configuration for AWE integration
-- ============================================================

-- Add approval path selector to contract header
ALTER TABLE PS_ZZ_SCM_CNTRCT ADD (
    ZZ_APPROVAL_PATH VARCHAR2(3) DEFAULT 'LEG' NOT NULL
);

COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_APPROVAL_PATH IS 'LEG=Legacy custom, AWE=Approval Workflow Engine';

-- Update existing active contracts to use legacy path
UPDATE PS_ZZ_SCM_CNTRCT SET ZZ_APPROVAL_PATH = 'LEG' WHERE ZZ_APPROVAL_PATH IS NULL;

-- Add config entries for AWE
INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'APPROVAL_ENGINE', 'LEGACY', 'LEGACY = use custom workflow tables, AWE = use Approval Framework', DATE '2022-06-20', 'A', SYSTIMESTAMP, 'DBA_JCHEN');

INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'AWE_PROCESS_ID', 'ZZ_SCM_CONTRACT_APPR', 'AWE process definition ID for contract approval', DATE '2022-06-20', 'A', SYSTIMESTAMP, 'DBA_JCHEN');

COMMIT;

-- Note: After running this, the AWE process definition must be configured 
-- in PeopleTools > Approval Framework > Process Definitions
-- Process ID: ZZ_SCM_CONTRACT_APPR
-- This is a manual step - see internal wiki for configuration guide
