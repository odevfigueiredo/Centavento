-- Retry times are not entitlement dates. A paused payment never grants Plus.
ALTER TABLE receipts ADD COLUMN retry_at INTEGER NOT NULL DEFAULT 0;
CREATE INDEX receipt_due ON receipts(max(until,retry_at)) WHERE kind='centavento.plus';
