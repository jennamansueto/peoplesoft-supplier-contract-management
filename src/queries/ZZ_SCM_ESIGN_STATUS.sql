-- PS Query: ZZ_SCM_ESIGN_STATUS
-- Description: E-signature status tracking across contracts
-- Created: 2024-01  IMFSD-4201
-- Purpose: Monitor DocuSign envelope status and identify stuck items
-- Access: ZZ_SCM_ADMIN role

SELECT 
    C.BUSINESS_UNIT,
    C.ZZ_CONTRACT_ID,
    V.NAME1 AS VENDOR_NAME,
    C.ZZ_CNTRCT_STATUS AS CONTRACT_STATUS,
    C.ZZ_ESIGN_STATUS,
    DECODE(C.ZZ_ESIGN_STATUS, 
        'PND', 'Pending', 
        'SNT', 'Sent for Signature',
        'CMP', 'Completed',
        'ERR', 'Error',
        C.ZZ_ESIGN_STATUS) AS ESIGN_STATUS_DESC,
    C.ZZ_ESIGN_ENVLP_ID AS DOCUSIGN_ENVELOPE,
    C.LASTUPDDTTM AS LAST_UPDATED,
    ROUND(SYSDATE - C.LASTUPDDTTM, 1) AS DAYS_SINCE_UPDATE
FROM PS_ZZ_SCM_CNTRCT C
    JOIN PS_VENDOR V ON V.SETID = C.SETID AND V.VENDOR_ID = C.VENDOR_ID
WHERE C.ZZ_ESIGN_REQD = 'Y'
    AND C.ZZ_ESIGN_STATUS IN ('PND', 'SNT', 'ERR')
    AND C.EFFDT = (SELECT MAX(B.EFFDT) 
                   FROM PS_ZZ_SCM_CNTRCT B 
                   WHERE B.BUSINESS_UNIT = C.BUSINESS_UNIT 
                   AND B.ZZ_CONTRACT_ID = C.ZZ_CONTRACT_ID 
                   AND B.EFFDT <= SYSDATE)
ORDER BY C.ZZ_ESIGN_STATUS, C.LASTUPDDTTM ASC
