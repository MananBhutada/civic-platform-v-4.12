-- ============================================================
-- Migration 011 — Clear unverified seed contact addresses
-- ------------------------------------------------------------
-- Earlier demo seed data contained placeholder/unverified email
-- addresses. Clear only those exact seeded values; preserve any
-- contacts an operator has manually configured.
-- ============================================================
UPDATE road_authorities
   SET email = NULL
 WHERE email IN (
   'civicissuereportingplatform@gmail.com',
   'aashikohad05@gmail.com'
 );

UPDATE departments
   SET contact_email = NULL
 WHERE contact_email IN (
   'nmc@civic.gov.in',
   'sanitation@civic.gov.in',
   'electrical@civic.gov.in',
   'water@civic.gov.in',
   'drainage@civic.gov.in',
   'grievance@civic.gov.in'
 );
