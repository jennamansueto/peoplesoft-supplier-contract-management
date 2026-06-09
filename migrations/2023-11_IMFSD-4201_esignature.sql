-- ============================================================
-- Migration: IMFSD-4201 - DocuSign E-Signature Integration
-- Date: 2023-11-22
-- Author: M.Bartlett
-- Description: Adds e-signature fields to contract header and
--              config entries for DocuSign integration
-- ============================================================

-- Add e-signature columns to contract header
ALTER TABLE PS_ZZ_SCM_CNTRCT ADD (
    ZZ_ESIGN_REQD       VARCHAR2(1)  DEFAULT 'N',
    ZZ_ESIGN_STATUS     VARCHAR2(3),
    ZZ_ESIGN_ENVLP_ID   VARCHAR2(50)
);

COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_ESIGN_REQD IS 'Y/N - whether e-signature is required for this contract';
COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_ESIGN_STATUS IS 'PND=Pending, SNT=Sent, CMP=Completed, ERR=Error';
COMMENT ON COLUMN PS_ZZ_SCM_CNTRCT.ZZ_ESIGN_ENVLP_ID IS 'DocuSign envelope GUID';

-- Config entries for DocuSign
INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'ESIGN_ENABLED', 'N', 'Y/N - master switch for e-signature feature', DATE '2023-11-22', 'A', SYSTIMESTAMP, 'DBA_MBARTLETT');

INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'DOCUSIGN_ACCT_ID', '', 'DocuSign account ID (set per environment)', DATE '2023-11-22', 'A', SYSTIMESTAMP, 'DBA_MBARTLETT');

INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'DOCUSIGN_BASE_URL', 'https://demo.docusign.net/restapi', 'DocuSign API base URL (demo for non-PROD)', DATE '2023-11-22', 'A', SYSTIMESTAMP, 'DBA_MBARTLETT');

INSERT INTO PS_ZZ_SCM_CONFIG (SETID, ZZ_CONFIG_KEY, ZZ_CONFIG_VALUE, DESCR254, EFFDT, EFF_STATUS, LASTUPDDTTM, LASTUPDOPRID)
VALUES ('SHARE', 'DOCUSIGN_TMPL_ID', '', 'DocuSign template ID for contract documents', DATE '2023-11-22', 'A', SYSTIMESTAMP, 'DBA_MBARTLETT');

-- Note: The auth token is stored in IB node properties (DOCUSIGN_REST node)
-- NOT in PS_ZZ_SCM_CONFIG for security reasons

COMMIT;
