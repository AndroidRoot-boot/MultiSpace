# MultiSpace creator email authentication

This service sends a six-digit one-time code to the creator email configured on the server. Email delivery uses the Resend HTTPS API. Keep the Resend API key, database URL and signing secret in the hosting dashboard only; never put them in the Android APK or Git repository.

## Endpoints

- GET /health — service health.
- POST /auth/request-code with JSON {"email":"creator@example.com"} — sends a code only to the configured owner address.
- POST /auth/verify-code with JSON {"email":"creator@example.com","code":"123456"} — returns a signed creator token.
- POST /auth/check with Authorization: Bearer TOKEN — validates the creator token.

Codes expire after 10 minutes, are stored as HMAC hashes in PostgreSQL, and allow at most five guesses. Tokens expire after 30 days. Per-IP request throttles are in-memory and reset on restart.

## Resend setup

1. Create a Resend account and verify the account email.
2. Create an API key in the Resend dashboard.
3. For initial testing, set RESEND_FROM to MultiSpace <onboarding@resend.dev>. Resend's test sender can only deliver to the email address associated with the Resend account.
4. To send to other addresses or use a branded sender, add and verify a domain in Resend, then set RESEND_FROM to an address at that verified domain.

Do not paste the API key into GitHub, the APK, or chat. Add it only as a secret environment variable in Render.

## Render environment variables

Required: DATABASE_URL, OWNER_EMAIL, RESEND_API_KEY and TOKEN_SECRET (at least 32 characters).
Optional: RESEND_FROM (defaults to MultiSpace <onboarding@resend.dev>) and PGSSL=disable for a trusted local database only.

Start command: npm start (working directory: server).

The Render Blueprint is at the repository root. After updating it, sync the Blueprint or add RESEND_API_KEY manually in the service Environment settings. Remove the old SMTP_* variables after the new version is live.

The free database is suitable only for temporary testing; free database availability and expiry are controlled by Render. Keep backups for long-term use.

The Godot client calls the same HTTPS endpoints, so no client change is required for the email provider switch.
