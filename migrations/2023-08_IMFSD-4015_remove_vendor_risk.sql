-- ============================================================
-- Migration: IMFSD-4015 - Remove Vendor Risk Scoring
-- Date: 2023-08-14
-- Author: J.Chen
-- Description: Deprecate vendor risk scoring feature.
--              Column is kept for backward compatibility but
--              no longer populated. UI field hidden.
-- ============================================================

-- DO NOT DROP the column - old reports may reference it
-- and we need the historical data for audit purposes.
-- Just stop writing to it and hide from the page.

-- Mark it as deprecated via comment
COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_VENDOR_RISK_SCR IS 'DEPRECATED IMFSD-4015: No longer populated. Risk scoring moved to third-party tool. Column retained for historical data.';

-- Remove the related config entries
UPDATE PS_ZZ_SCM_CONFIG 
SET EFF_STATUS = 'I', LASTUPDDTTM = SYSTIMESTAMP, LASTUPDOPRID = 'DBA_JCHEN'
WHERE ZZ_CONFIG_KEY IN ('RISK_CALC_ENABLED', 'RISK_THRESHOLD_HIGH', 'RISK_THRESHOLD_MED')
AND SETID = 'SHARE';

COMMIT;

-- NOTE: The ZZ_SCM_RECON batch job step that recalculated risk scores
-- has been removed from the PeopleCode. No DB changes needed for that.
-- Also the field on ZZ_SCM_CNTRCT_DTL page has been hidden (visible=N).
