const express = require("express");
const crypto = require("node:crypto");
const { Pool } = require("pg");

const app = express();
app.disable("x-powered-by");
app.use(express.json({ limit: "8kb" }));

const required = ["DATABASE_URL", "OWNER_EMAIL", "RESEND_API_KEY", "TOKEN_SECRET"];
for (const name of required) {
  if (!process.env[name]) {
    console.error("Missing required environment variable:", name);
    process.exit(1);
  }
}
if (process.env.TOKEN_SECRET.length < 32) {
  console.error("TOKEN_SECRET must contain at least 32 characters.");
  process.exit(1);
}

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.PGSSL === "disable" ? false : { rejectUnauthorized: false }
});
const ownerEmail = process.env.OWNER_EMAIL.trim().toLowerCase();
const pepper = process.env.TOKEN_SECRET;
const resendFrom = process.env.RESEND_FROM || "MultiSpace <onboarding@resend.dev>";
const attempts = new Map();

function hashCode(code) {
  return crypto.createHmac("sha256", pepper).update(code).digest("hex");
}
function safeEqualHex(a, b) {
  const aa = Buffer.from(a, "hex"), bb = Buffer.from(b, "hex");
  return aa.length === bb.length && crypto.timingSafeEqual(aa, bb);
}
function signToken(payload) {
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.createHmac("sha256", pepper).update(body).digest("base64url");
  return body + "." + sig;
}
function verifyToken(token) {
  if (typeof token !== "string" || token.length > 2048) return null;
  const [body, signature] = token.split(".");
  if (!body || !signature) return null;
  const expected = crypto.createHmac("sha256", pepper).update(body).digest("base64url");
  const a = Buffer.from(signature), b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
  try {
    const data = JSON.parse(Buffer.from(body, "base64url").toString("utf8"));
    return data.exp > Date.now() ? data : null;
  } catch { return null; }
}
function rateAllowed(key, limit, windowMs) {
  const now = Date.now();
  const recent = (attempts.get(key) || []).filter(t => now - t < windowMs);
  if (recent.length >= limit) return false;
  recent.push(now);
  attempts.set(key, recent);
  return true;
}

async function sendOwnerCode(code) {
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      "Authorization": "Bearer " + process.env.RESEND_API_KEY,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      from: resendFrom,
      to: [ownerEmail],
      subject: "Код подтверждения MultiSpace",
      text: "Код подтверждения MultiSpace: " + code + "\n\nКод действует 10 минут. Никому его не сообщайте."
    })
  });
  const result = await response.json().catch(() => ({}));
  if (!response.ok) {
    const message = result.message || result.error || ("HTTP " + response.status);
    throw new Error(String(message).slice(0, 300));
  }
  console.log("Resend accepted owner verification email:", result.id || "accepted");
}

app.get("/health", (_req, res) => res.json({ ok: true, service: "multispace-owner-auth" }));

app.post("/auth/request-code", async (req, res) => {
  const email = String(req.body?.email || "").trim().toLowerCase();
  const ip = req.ip || "unknown";
  if (!email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
    return res.status(400).json({ ok: false, error: "Введите корректную почту." });
  if (!rateAllowed("request:" + ip, 5, 15 * 60 * 1000))
    return res.status(429).json({ ok: false, error: "Слишком много запросов. Попробуйте позже." });
  if (email !== ownerEmail)
    return res.json({ ok: true, message: "Если адрес разрешён, код будет отправлен." });

  const code = String(crypto.randomInt(0, 1000000)).padStart(6, "0");
  const expiresAt = new Date(Date.now() + 10 * 60 * 1000);
  await pool.query(
    "INSERT INTO owner_email_codes (email, code_hash, expires_at, attempts) VALUES ($1,$2,$3,0) ON CONFLICT (email) DO UPDATE SET code_hash=EXCLUDED.code_hash, expires_at=EXCLUDED.expires_at, attempts=0",
    [ownerEmail, hashCode(code), expiresAt]
  );
  try {
    await sendOwnerCode(code);
    return res.json({ ok: true, message: "Если адрес разрешён, код будет отправлен." });
  } catch (error) {
    console.error("Resend delivery failed:", error.message);
    await pool.query("DELETE FROM owner_email_codes WHERE email=$1", [ownerEmail]);
    return res.status(503).json({ ok: false, error: "Resend не смог отправить письмо. Проверьте настройки отправителя." });
  }
});

app.post("/auth/verify-code", async (req, res) => {
  const email = String(req.body?.email || "").trim().toLowerCase();
  const code = String(req.body?.code || "").trim();
  const ip = req.ip || "unknown";
  if (!rateAllowed("verify:" + ip, 10, 15 * 60 * 1000))
    return res.status(429).json({ ok: false, error: "Слишком много попыток. Попробуйте позже." });
  if (email !== ownerEmail || !/^\d{6}$/.test(code))
    return res.status(401).json({ ok: false, error: "Неверный или просроченный код." });

  const result = await pool.query(
    "SELECT code_hash, expires_at, attempts FROM owner_email_codes WHERE email=$1", [ownerEmail]
  );
  const row = result.rows[0];
  if (!row || new Date(row.expires_at).getTime() <= Date.now() || row.attempts >= 5)
    return res.status(401).json({ ok: false, error: "Неверный или просроченный код." });
  await pool.query("UPDATE owner_email_codes SET attempts=attempts+1 WHERE email=$1", [ownerEmail]);
  if (!safeEqualHex(hashCode(code), row.code_hash))
    return res.status(401).json({ ok: false, error: "Неверный или просроченный код." });

  await pool.query("DELETE FROM owner_email_codes WHERE email=$1", [ownerEmail]);
  const token = signToken({ role: "creator", sub: "multispace_creator", exp: Date.now() + 30 * 24 * 60 * 60 * 1000 });
  return res.json({ ok: true, role: "creator", token, expires_in: 30 * 24 * 60 * 60 });
});

app.post("/auth/check", (req, res) => {
  const header = String(req.headers.authorization || "");
  const payload = verifyToken(header.startsWith("Bearer ") ? header.slice(7) : "");
  if (!payload || payload.role !== "creator" || payload.sub !== "multispace_creator")
    return res.status(401).json({ ok: false, creator: false });
  return res.json({ ok: true, creator: true, role: "creator" });
});

const port = Number(process.env.PORT || 3000);
pool.query("CREATE TABLE IF NOT EXISTS owner_email_codes (email TEXT PRIMARY KEY, code_hash TEXT NOT NULL, expires_at TIMESTAMPTZ NOT NULL, attempts INTEGER NOT NULL DEFAULT 0)").then(() => {
  app.listen(port, "0.0.0.0", () => console.log("MultiSpace auth listening on", port));
}).catch(error => {
  console.error("Database connection failed:", error.message);
  process.exit(1);
});
