-- ============================================================
-- Migration: IMFSD-4380 - Notification Performance
-- Date: 2024-01-08
-- Author: J.Chen
-- Description: Performance improvements to the notification queue.
--              Adds process instance tracking and retry count column.
--              New index for the most common batch query pattern.
-- 
-- Context: The ZZ_SCM_NOTIF batch was taking ~12 minutes because
-- of the SELECT FOR UPDATE locking pattern. With high concurrency 
-- (two schedulers running simultaneously on different servers),
-- we were getting ORA-00060 deadlocks weekly.
-- 
-- Solution: Stamp rows with the process instance instead of 
-- using SELECT FOR UPDATE. This eliminates lock contention.
-- ============================================================

-- Add columns for new batch pattern
ALTER TABLE PS_ZZ_SCM_NOTFQ ADD (
    ZZ_PROC_INSTANCE NUMBER(10),
    ZZ_RETRY_CNT     NUMBER(2) DEFAULT 0
);

-- The main performance index - this is what the batch SELECT uses
CREATE INDEX PS_ZZ_SCM_NOTFQ01 ON PS_ZZ_SCM_NOTFQ 
    (ZZ_NOTIF_STATUS, DTTM_CREATED)
    TABLESPACE PSINDEX;

-- This comment is for the DBA who will inevitably ask why this index exists:
-- Without it, the batch job does a full table scan every 15 minutes.
-- The table grows ~500 rows/day and archival is not implemented (IMFSD-3401).
-- With the index, the batch pulls only NEW/ERR rows in <1 second.

-- Initialize retry count for existing rows
UPDATE PS_ZZ_SCM_NOTFQ SET ZZ_RETRY_CNT = 0 WHERE ZZ_RETRY_CNT IS NULL;

-- Clear any stuck PRC rows from the old locking approach
UPDATE PS_ZZ_SCM_NOTFQ SET ZZ_NOTIF_STATUS = 'NEW', ZZ_PROC_INSTANCE = NULL
WHERE ZZ_NOTIF_STATUS = 'PRC';

COMMIT;
