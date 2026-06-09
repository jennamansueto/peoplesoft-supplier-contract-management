-- PS Query: ZZ_SCM_AMENDMENT_AUDIT
-- Description: Amendment audit trail with approval details
-- Created: 2021-10  IMFSD-2401
-- Purpose: Compliance reporting - shows all amendments and their approvals
-- Used by: Internal audit team quarterly
-- Access: ZZ_SCM_ADMIN role only

SELECT 
    A.BUSINESS_UNIT,
    A.ZZ_CONTRACT_ID,
    A.ZZ_AMEND_SEQ,
    A.ZZ_AMEND_TYPE,
    DECODE(A.ZZ_AMEND_TYPE, 'AMT', 'Amount', 'TRM', 'Term', 'SCP', 'Scope', 'OTH', 'Other') AS TYPE_DESC,
    A.ZZ_AMEND_STATUS,
    A.ZZ_AMEND_REASON,
    A.ZZ_PREV_AMT,
    A.ZZ_NEW_AMT,
    A.ZZ_NEW_AMT - A.ZZ_PREV_AMT AS AMOUNT_CHANGE,
    A.CURRENCY_CD,
    A.ZZ_PREV_END_DT,
    A.ZZ_NEW_END_DT,
    A.ZZ_REQUESTOR_ID,
    A.ZZ_APPROVED_BY,
    A.ZZ_APPROVED_DT,
    A.DTTM_CREATED AS CREATED_DTTM,
    A.CREATED_BY,
    -- Days to approve
    CASE WHEN A.ZZ_APPROVED_DT IS NOT NULL 
         THEN A.ZZ_APPROVED_DT - TRUNC(A.DTTM_CREATED)
         ELSE NULL END AS DAYS_TO_APPROVE,
    -- Line item count
    (SELECT COUNT(*) FROM PS_ZZ_SCM_AMDLN AL 
     WHERE AL.BUSINESS_UNIT = A.BUSINESS_UNIT 
     AND AL.ZZ_CONTRACT_ID = A.ZZ_CONTRACT_ID 
     AND AL.ZZ_AMEND_SEQ = A.ZZ_AMEND_SEQ) AS LINE_CHANGES
FROM PS_ZZ_SCM_AMEND A
WHERE A.ZZ_AMEND_STATUS IN ('APR', 'REJ', 'PND')
    -- Prompt: Business Unit
    AND (:1 IS NULL OR A.BUSINESS_UNIT = :1)
    -- Prompt: Date range
    AND A.DTTM_CREATED >= NVL(:2, ADD_MONTHS(SYSDATE, -12))
    AND A.DTTM_CREATED <= NVL(:3, SYSDATE)
ORDER BY A.BUSINESS_UNIT, A.ZZ_CONTRACT_ID, A.ZZ_AMEND_SEQ
