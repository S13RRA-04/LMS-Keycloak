# CETU production Keycloak runtime

This directory contains the production Keycloak runtime handoff for
`keycloak.cetu.online`.

Keycloak state is stored in Aiven PostgreSQL. The local `.env` file contains the
runtime secrets for the Keycloak container and is intentionally ignored.

## Current database

- Aiven project: `project-953d`
- Aiven service: `pg-f0f0d7e`
- Database: `keycloak`
- Runtime user: `keycloak_app`
- Public hostname: `https://keycloak.cetu.online`

The `cetu` realm has been exported from the temporary local Keycloak instance
and imported into this PostgreSQL-backed Keycloak database.

## Run on the production host

Install Docker Engine and Docker Compose on the production host, then copy this
directory's non-secret files plus a host-local `.env`.

Start Keycloak:

```powershell
docker compose up -d
```

Check readiness from the host:

```powershell
Invoke-WebRequest "http://127.0.0.1:9000/health/ready" -UseBasicParsing
Invoke-RestMethod "http://127.0.0.1:8080/realms/cetu/.well-known/openid-configuration"
```

The compose stack also runs a `cloudflared` sidecar for the existing
`cetu-keycloak-prod` tunnel. Copy the tunnel credential JSON into
`cloudflared/edf5ed37-2981-40a3-bf23-b64f198cd76c.json` on the production host
before starting the stack.

After the remote cloudflared connector is healthy, verify:

```powershell
Invoke-RestMethod "https://keycloak.cetu.online/realms/cetu/.well-known/openid-configuration"
Invoke-RestMethod "https://keycloak.cetu.online/realms/cetu/protocol/openid-connect/certs"
```

## Passwordless emailed code lifetime

The `cetu` realm should allow enough time for learners to receive and enter
emailed login/action codes. Keycloak stores these as realm token/login
lifespans. The production baseline is:

- `accessCodeLifespanUserAction`: 900 seconds
- `actionTokenGeneratedByUserLifespan`: 900 seconds
- `actionTokenGeneratedByAdminLifespan`: 43200 seconds
- `accessCodeLifespanLogin`: 1800 seconds

Apply or re-apply the baseline from this directory with a host-local admin env
file:

```powershell
.\scripts\set-login-code-lifespans.ps1 -EnvFile .env.bootstrap-admin
```

## Admin access

The local `.env.bootstrap-admin` file contains the temporary bootstrap admin
credential created in the PostgreSQL-backed Keycloak database. Rotate or remove
that account after production admin access is confirmed.

## Production cautions

- Do not run this on Docker Desktop or a developer workstation for production.
- Upgrade the Aiven PostgreSQL service from the free single-node plan before
  production cutover.
- Restrict Aiven IP filters to the production Keycloak host where possible.
- Keep Cloudflare pointing at the production host, not at `127.0.0.1` on this
  workstation.
