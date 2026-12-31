# MultiSpace creator email authentication

This service sends a six-digit one-time code to the creator email configured on the server. Keep the email address, SMTP password, database URL and signing secret in the hosting dashboard only; never put them in the Android APK or Git repository.

## Endpoints

- GET /health — service health.
- POST /auth/request-code with JSON {"email":"creator@example.com"} — sends a code only to the configured owner address.
- POST /auth/verify-code with JSON {"email":"creator@example.com","code":"123456"} — returns a signed creator token.
- POST /auth/check with Authorization: Bearer TOKEN — validates the creator token.

Codes expire after 10 minutes, are stored as HMAC hashes in PostgreSQL, and allow at most five guesses. Tokens expire after 30 days. Per-IP request throttles are in-memory and reset on restart.

## Deploy

Deploy this folder as a Node 20+ web service and attach PostgreSQL. Run server/schema.sql once. Set these environment variables in the hosting dashboard: DATABASE_URL, OWNER_EMAIL, SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS, SMTP_FROM and TOKEN_SECRET (at least 32 characters). Optional PGSSL=disable is for a trusted local database only.

Start command: npm start (working directory: server).

## Status

The API source is ready but is not deployed. It cannot send email until hosting, PostgreSQL and SMTP credentials are configured. The Godot client must call these HTTPS endpoints and validate/store the returned token before enabling the rainbow creator tag. A local creator_verified boolean is not a security check.

## Render Blueprint

A Render Blueprint is included at the repository root (`render.yaml`). Open the repository in Render Blueprint deployment and create the service/database. Render will generate TOKEN_SECRET and ask you to enter OWNER_EMAIL plus the SMTP settings as secret environment values. Do not paste SMTP passwords into GitHub files or chat.

The included free database is suitable only for a temporary test; free database availability and expiry are controlled by Render. For long-term creator access, choose a persistent database plan or a managed PostgreSQL provider and keep backups.

After deployment, copy the public HTTPS service URL and replace AUTH_BASE_URL in `scripts/creator_auth.gd` with that URL. Commit the change and wait for the Android APK workflow. The in-game **Вход создателя** button (or `/creator_login` in chat) then requests and verifies the email code.

SMTP credentials are not supplied by this repository. If using Gmail SMTP, create and use an app password through the account's security settings; never use the normal account password.