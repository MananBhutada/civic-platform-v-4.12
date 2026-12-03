-- ============================================================
-- Migration 009 — Persist ML inference mode and model version
-- ------------------------------------------------------------
-- Additive metadata columns. Existing ML audit rows remain valid.
-- ============================================================
ALTER TABLE ml_image_analysis
  ADD COLUMN IF NOT EXISTS inference_mode VARCHAR(30);

ALTER TABLE ml_image_analysis
  ADD COLUMN IF NOT EXISTS model_version VARCHAR(50);
