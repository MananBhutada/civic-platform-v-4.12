-- ============================================================
-- Seed: road authorities (for pothole routing)
-- ------------------------------------------------------------
-- roadAuthorityService.js resolves every pothole complaint's road to
-- an authority_type ('NHAI' for national highways, 'LOCAL_MUNICIPAL'
-- for everything else), then looks up a contact here. Without a row,
-- it silently falls back to the NHAI_EMAIL / DEFAULT_MUNICIPAL_EMAIL
-- env vars and a generic name ("Local Municipal Authority") — this
-- file gives the municipal fallback an actual name: NMC.
--
-- Run once:  psql civic_platform -f db/seed_road_authorities.sql
-- Contact addresses are intentionally NULL until an operator supplies verified official addresses.
-- Safe to re-run — ON CONFLICT skips rows that already exist.
-- ============================================================

INSERT INTO road_authorities (authority_type, authority_name, email, city)
SELECT v.authority_type, v.authority_name, v.email, v.city
FROM (VALUES
  ('LOCAL_MUNICIPAL', 'NMC', NULL::VARCHAR(150), NULL::VARCHAR(100)),
  ('NHAI', 'National Highways Authority of India', NULL::VARCHAR(150), NULL::VARCHAR(100))
) AS v(authority_type, authority_name, email, city)
WHERE NOT EXISTS (
  SELECT 1
    FROM road_authorities existing
   WHERE existing.authority_type = v.authority_type
     AND existing.city IS NOT DISTINCT FROM v.city
);
