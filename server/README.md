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
