-- ============================================================
-- Data Fix: IMFSD-2890
-- Date: 2022-03-15
-- Author: J.Chen (run by DBA_SUPPORT)
-- Description: Fix contracts that were cancelled but still have
--              active releases and/or pending workflow items.
--              
-- This happened because the old cancellation code (pre-IMFSD-2890)
-- didn't clean up child records. Found 14 contracts in this state.
-- ============================================================

-- First, identify affected contracts (for audit/verification)
-- SELECT C.BUSINESS_UNIT, C.ZZ_CONTRACT_ID, C.ZZ_CNTRCT_STATUS,
--        (SELECT COUNT(*) FROM PS_ZZ_SCM_RELEASE R WHERE R.BUSINESS_UNIT = C.BUSINESS_UNIT AND R.ZZ_CONTRACT_ID = C.ZZ_CONTRACT_ID AND R.ZZ_RELEASE_STATUS = 'ACT') AS ACTIVE_RELEASES
-- FROM PS_ZZ_SCM_CNTRCT C
-- WHERE C.ZZ_CNTRCT_STATUS = 'CAN'
-- AND EXISTS (SELECT 1 FROM PS_ZZ_SCM_RELEASE R WHERE R.BUSINESS_UNIT = C.BUSINESS_UNIT AND R.ZZ_CONTRACT_ID = C.ZZ_CONTRACT_ID AND R.ZZ_RELEASE_STATUS = 'ACT')
-- Result: 14 rows

-- Cancel active releases on cancelled contracts
UPDATE PS_ZZ_SCM_RELEASE R 
SET R.ZZ_RELEASE_STATUS = 'CAN', 
    R.LASTUPDDTTM = SYSTIMESTAMP, 
    R.LASTUPDOPRID = 'DBA_DATAFIX'
WHERE R.ZZ_RELEASE_STATUS = 'ACT'
AND EXISTS (
    SELECT 1 FROM PS_ZZ_SCM_CNTRCT C
    WHERE C.BUSINESS_UNIT = R.BUSINESS_UNIT
    AND C.ZZ_CONTRACT_ID = R.ZZ_CONTRACT_ID
    AND C.ZZ_CNTRCT_STATUS = 'CAN'
    AND C.EFFDT = (SELECT MAX(EFFDT) FROM PS_ZZ_SCM_CNTRCT
        WHERE BUSINESS_UNIT = C.BUSINESS_UNIT
        AND ZZ_CONTRACT_ID = C.ZZ_CONTRACT_ID)
);
-- Expected: 23 rows updated (14 contracts, some have multiple releases)

-- Close out any pending workflow for cancelled contracts
UPDATE PS_ZZ_SCM_WFHST W
SET W.ZZ_WF_ACTION = 'CAN',
    W.LASTUPDDTTM = SYSTIMESTAMP,
    W.LASTUPDOPRID = 'DBA_DATAFIX'
WHERE W.ZZ_WF_ACTION = 'PND'
AND EXISTS (
    SELECT 1 FROM PS_ZZ_SCM_CNTRCT C
    WHERE C.BUSINESS_UNIT = W.BUSINESS_UNIT
    AND C.ZZ_CONTRACT_ID = W.ZZ_CONTRACT_ID
    AND C.ZZ_CNTRCT_STATUS = 'CAN'
);

COMMIT;

-- Verify
-- SELECT COUNT(*) FROM PS_ZZ_SCM_RELEASE R
-- WHERE R.ZZ_RELEASE_STATUS = 'ACT'
-- AND EXISTS (SELECT 1 FROM PS_ZZ_SCM_CNTRCT C WHERE C.BUSINESS_UNIT = R.BUSINESS_UNIT AND C.ZZ_CONTRACT_ID = R.ZZ_CONTRACT_ID AND C.ZZ_CNTRCT_STATUS = 'CAN');
-- Expected: 0
