# Civic Issue Platform — "Nagar Register"

A localized, AI-assisted civic complaint management system: citizens report
issues with GPS + a photo, the backend classifies and routes them (by ward
*and* by road authority), officers work them through a full lifecycle, and
admins get governance analytics on top.

```
civic-platform/
├── frontend/     ← React 19 + Vite citizen/admin/department app ("Nagar Register")
├── backend/      ← Node.js + Express API (PostgreSQL + PostGIS)
├── ml-service/   ← Python FastAPI classification/trust-scoring service
├── db/           ← Schema + migrations + migrate.sh (deterministic DB setup)
├── docker-compose.yml
└── MVP_SETUP.md  ← Deep-dive on the road-authority routing flow specifically
```

## What's implemented

- **Auth**: register/login with OTP verification, JWT, optional Google OAuth.
- **Complaint filing**: geolocation + photo, duplicate detection (ML +
  rule-based fallback), automatic category/priority/severity scoring.
- **Routing — two independent, complementary layers**:
  - *Ward routing* (PostGIS polygon containment) → department/officer email.
  - *Road-authority routing* (new): reverse-geocodes the road name, classifies
    it as **NHAI** (national highway) or **local/municipal**, looks up a
    configured contact, and emails that authority. See `MVP_SETUP.md` for the
    full design and the honesty guarantees (it never fabricates a government
    email — see "Assumptions" there).
- **Image verification pipeline**: Cloudinary upload → ML trust scoring →
  auto-approve / manual review queue / reject, independent of the plain
  complaint flow.
- **Full complaint lifecycle**: assign → accept → start work → inspection →
  resolve → citizen verification, with SLA deadlines, auto-escalation
  (BullMQ/Redis worker), and an append-only audit log.
- **Admin / department tooling**: complaint review and assignment, GIS map + heatmap,
  Civic Health Index, department efficiency, hotspots, global search, audit logs,
  and CSV export. Officer dashboard routes are not active in this version.
- **Frontend**: role-based routing for citizen/admin/department, Leaflet map,
  Recharts analytics, Socket.IO live updates, toast notifications. See
  `frontend/README.md` for the full feature list.

These are implemented code paths, not a claim that every integration is live in every deployment. Email, Google OAuth, Cloudinary, PostgreSQL/PostGIS, Redis, ward boundary data, and the optional trained ML checkpoint require valid local/deployment configuration. The current Docker profile intentionally uses the explicitly labelled demo image heuristic unless trained dependencies and weights are supplied.

## Quick start — Docker Compose (recommended)

```bash
cp .env.example .env
# Generate a secret with: openssl rand -hex 32
# Paste that value into JWT_SECRET in .env, then validate and start.
docker compose config -q
docker compose up --build -d
```

This builds and starts, in order: `postgres` → `migrate` (applies schema, all migrations, and idempotent default seeds) → `redis` / `ml-service` → `backend` / `sla-worker` → `frontend`.

- Frontend: http://localhost:5173
- Backend API: http://localhost:5000/api — health check at
  http://localhost:5000/health
- Swagger docs: http://localhost:5000/api-docs
- ML service: http://localhost:8000

Email defaults to `EMAIL_MODE=console` for a local demo; OTPs and notifications print in `docker compose logs -f backend` and are not delivered to an inbox. For real delivery, set `EMAIL_MODE=smtp` plus `EMAIL_USER`, `EMAIL_PASS`, and SMTP settings, or use the already-supported `brevo` / `resend` modes with their API credentials and verified sender. Configure Google OAuth credentials and the exact callback URL `http://localhost:5000/api/auth/google/callback` in the Google Cloud Console when testing locally. Set `NHAI_EMAIL` / `DEFAULT_MUNICIPAL_EMAIL` only when you have verified authority contacts.

**Re-running `docker compose up`** on an existing setup is safe — `migrate`
re-applies cleanly (every migration is idempotent) and the other services
just restart against the existing data.

## Quick start — running services manually (no Docker)

Useful for active development, or if Docker isn't available.

### 1. Database

```bash
createdb civic_platform
psql civic_platform -c "CREATE EXTENSION IF NOT EXISTS postgis;"
psql civic_platform -c "CREATE EXTENSION IF NOT EXISTS \"uuid-ossp\";"
psql civic_platform -c "CREATE EXTENSION IF NOT EXISTS pg_trgm;"

DATABASE_URL=postgresql://user:pass@localhost:5432/civic_platform bash db/migrate.sh
```

`db/migrate.sh` applies `schema.sql` then every `migration_*.sql` in order,
and is safe to re-run (it detects an already-applied base schema and skips
straight to the migrations).

### 2. Backend

From `backend/`, copy the root template with `cp ../.env.example .env`, then set `DATABASE_URL` for your local PostgreSQL instance, replace `JWT_SECRET` with a long random value, and keep `EMAIL_MODE=console` for local testing. Add Google OAuth, Cloudinary, Redis, and SMTP/Brevo/Resend variables only when those integrations are configured. Then run:

```bash
cd backend
npm ci
npm run db:migrate
npm run dev                # http://localhost:5000
```

### 3. ML service (needed for photo verification; text-only complaint submission has a separate backend path)

```bash
cd ml-service
python -m venv venv && source venv/bin/activate
pip install -r requirements.txt
# Optional real inference only: install requirements-trained.txt and provide a fine-tuned checkpoint.
uvicorn app.main:app --reload --port 8000
```

### 4. Frontend

```bash
cd frontend
# Optional .env: VITE_API_URL=http://localhost:5000/api
npm ci
npm run dev                 # http://localhost:3000
```

## Running tests

```bash
cd backend
npm test
```

Run the repository's current Jest suites with `npm test` from `backend/`. The backend lockfile audit is enforced in CI with `npm audit --audit-level=low`. The ML service has its own pytest suite: `cd ml-service && pip install -r requirements.txt pytest && pytest -q`. GitHub Actions also builds all Docker images, starts the Compose stack, checks backend/ML/frontend health, verifies PostGIS, and runs `scripts/ci-mvp-smoke.sh` against the live stack. That smoke script creates a disposable test citizen and complaint, exercises register OTP → login OTP → text-only complaint → admin dashboard/status update → citizen readback → logout. It writes test records to the database, so run it only against a disposable/test database. Google OAuth and photo upload still require real provider credentials and are not covered by the local smoke script.

## Demonstrating the road-authority routing flow

See `MVP_SETUP.md` for the full walkthrough, including the exact request/
response shape and how to seed a demo NHAI mapping. Short version:

1. Register/log in as a citizen.
2. `POST /api/complaints` with a real `latitude`/`longitude` (or use the
   "File a complaint" form in the frontend, which captures GPS automatically).
3. The response includes a `routing` block: road name, `authority_type`
   (`NHAI` / `LOCAL_MUNICIPAL`), resolved contact email, and a `status`
   (`ROUTED` / `AUTHORITY_EMAIL_NOT_CONFIGURED` / `AUTHORITY_NOT_RESOLVED`).
4. With `EMAIL_MODE=console`, watch the backend logs — the full authority
   email (subject, recipient, body) prints there.

## Verification status and known limitations

- `ML_MODE=demo` uses deterministic image colour/texture heuristics. It is not a trained classifier and must not be described as trained ML.
- Real EfficientNet inference requires `pip install -r requirements-trained.txt` in a manual environment, or `INSTALL_TRAINED_ML=true` for the Compose build. Also set `ML_MODE=trained`, set a truthful `MODEL_VERSION`, and place a compatible fine-tuned checkpoint at `ml-service/models/efficientnet_b0.pth`. No checkpoint is committed in this repository.
- When image-analysis is unavailable, the updated image submission path saves the uploaded image and queues it for manual review without inventing a classification or trust score. This still depends on Cloudinary and the database being available.
- Perceptual hashes are now persisted by the backend only after a complaint or review-queue record exists; review approval links the hash to the resulting complaint, and review rejection removes the queued hash.
- The migration runner now applies idempotent department and road-authority seed scripts. Seeded contact emails are intentionally blank until verified addresses are supplied; migration 011 clears previously seeded placeholder addresses. Ward polygon geometries are not bundled and must be loaded separately for exact ward-level routing.
- Docker Compose uses local-development defaults. Change the JWT secret before running, and supply real provider credentials for email, OAuth, and image storage.
- The current frontend route set has citizen and admin/department dashboards; the officer dashboard routes are not registered in this version. Do not treat officer UI workflows as verified.

## Notes on what's been verified

Prior repository notes record that the road-authority routing code (`backend/src/services/roadAuthorityService.js`,
`geocodingService.js`, `emailService.js`, and the `complaintsController.js`
integration) was run — not just unit-tested — against a real
PostgreSQL + PostGIS instance: migrations applied cleanly, a real citizen
registered and filed a real complaint through a real running server, and
all classification paths (explicit NHAI mapping, municipal fallback, the
"don't guess NHAI from road type alone" rule, no-config handling) were
exercised directly against that database. `db/migrate.sh` was also
confirmed to be safely re-runnable, which an earlier version was not.

The current code-level audit did not run the full stack in a live environment. What has not been re-verified for this stabilization branch: a real Nominatim reverse-
geocode call (network-restricted in the environment this was verified in)
and real SMTP delivery. Both paths fail gracefully by design — reverse-geocode
failure just means `road_name` comes back `null` and routing falls through to
`AUTHORITY_NOT_RESOLVED` rather than crashing complaint creation — but you
should expect to see that specific fallback the first time you try it live,
rather than an NHAI/municipal classification, until Nominatim is reachable
from wherever you deploy this.

## Local run commands

```bash
# Inspect startup and service health
docker compose ps
docker compose logs -f backend ml-service
curl http://localhost:5000/health
curl http://localhost:8000/health

# Stop containers while keeping the PostgreSQL volume
docker compose down

# WARNING: this also deletes the persisted local database volume
docker compose down -v
```

## Deployment (student-project stack)

- **Frontend**: Vercel / Netlify (or the included `frontend/Dockerfile` + any
  static host / nginx).
- **Backend**: Render / Railway (set `DATABASE_URL` + the env vars in
  the root `.env.example` as a starting point).
- **ML service**: Render (separate service), or omit — the core flow
  degrades gracefully without it.
- **Database**: Supabase or Render PostgreSQL (PostGIS enabled).
- **Images**: Cloudinary (free tier) — optional, only needed for photo uploads.
