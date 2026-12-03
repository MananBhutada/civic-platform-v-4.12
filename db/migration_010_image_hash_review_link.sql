-- ============================================================
-- Migration 010 — Link image hashes to pending review records
-- ------------------------------------------------------------
-- Previously the ML service stored accepted hashes with NULL complaint
-- IDs before the backend created the complaint/review row. This additive
-- column lets the backend persist hashes only after durable ownership
-- exists, then attach the hash to a complaint when a review is approved.
-- ============================================================
ALTER TABLE image_hashes
  ADD COLUMN IF NOT EXISTS review_queue_id INT
  REFERENCES review_queue(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_image_hashes_review_queue
  ON image_hashes(review_queue_id);
