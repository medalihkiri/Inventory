# 📦 Inventroy — Offline-First Inventory Management System

> Multi-tenant, production-grade inventory system for Tunisian merchants.
> Works fully offline. Syncs safely. Deployable on Render.

---

## 🏗️ Architecture

```
INVENTROY/
├── backend/      Node.js + Fastify API (REST + WebSocket)
├── desktop/      Flutter Windows App (offline-first POS)
├── scanner/      Mobile PWA (barcode camera scanning)
└── docs/         Schema, sync protocol, API docs
```

---

## 🚀 Quick Start — Local Development

### Prerequisites
- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Node.js ≥ 20](https://nodejs.org/)
- [Flutter 3.41+](https://flutter.dev/)

### 1. Start PostgreSQL + Backend

```bash
# Clone & enter project
cd INVENTROY

# Copy environment file
cp backend/.env.example backend/.env

# Edit backend/.env — set a strong JWT_SECRET at minimum
# JWT_SECRET must be 32+ characters

# Start database + backend
docker compose up -d

# Verify backend is running
curl http://localhost:3000/health
```

### 2. Start Flutter Desktop App

```bash
cd desktop

# Install dependencies
flutter pub get

# Run code generation (Drift + Riverpod)
flutter pub run build_runner build --delete-conflicting-outputs

# Launch on Windows
flutter run -d windows
```

### 3. Serve Scanner PWA

```bash
# In a new terminal — serve scanner over HTTPS (required for camera)
# Option A: Use npx serve with HTTPS (quick)
cd scanner
npx serve . -l 5000

# Option B: Deploy to Netlify drag-and-drop for real HTTPS
# Just drag the scanner/ folder to netlify.com/drop
```

---

## ☁️ Deploy to Render (Backend)

1. Push this repo to GitHub
2. Go to [render.com](https://render.com/) → New → Blueprint
3. Connect your repo — Render auto-reads `backend/render.yaml`
4. It will create:
   - `inventroy-backend` (Node.js web service)
   - `inventroy-db` (Managed PostgreSQL)
5. After deploy, update your Flutter app's API URL in **Settings → Server URL**

---

## 🔐 First-Time Setup

After backend is running, register your first merchant:

```bash
curl -X POST http://localhost:3000/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{
    "merchantName": "My Shop",
    "email": "admin@myshop.com",
    "password": "SecurePass123",
    "fullName": "Store Manager"
  }'
```

Then login via the Flutter desktop app.

---

## 💱 Currency

All prices are in **TND (Tunisian Dinar)** with **3 decimal places** (milliemes).
- `12.500 DT` = 12 dinars, 500 milliemes

---

## 📱 Barcode Formats Supported

| Format    | Common Use            |
|-----------|-----------------------|
| EAN-13    | Most retail products  |
| EAN-8     | Small packages        |
| Code128   | Warehouse/logistics   |
| QR Code   | Modern products       |
| UPC-A     | Imported goods        |
| UPC-E     | Small packages (US)   |
| ITF       | Some industries       |

---

## 🔄 Sync Protocol

| Step  | Description |
|-------|-------------|
| PUSH  | Client sends dirty local records → server resolves conflicts |
| PULL  | Server returns delta since last checkpoint |
| ACK   | Client confirms applied → server updates checkpoint |

**Conflict resolution**: Last Write Wins (LWW) by `updated_at` with 5-minute clock drift tolerance.

---

## 📂 Key Files

| File | Purpose |
|------|---------|
| `backend/src/db/migrations/001_initial.sql` | Full PostgreSQL schema |
| `backend/src/modules/sync/sync.service.js` | Bidirectional sync engine |
| `backend/src/modules/sync/conflict-resolver.js` | LWW conflict resolution |
| `desktop/lib/core/sync/sync_engine.dart` | Flutter sync cycle |
| `desktop/lib/core/database/app_database.dart` | Drift local SQLite schema |
| `scanner/app.js` | PWA scanner logic |

---

## 🧪 Run Tests

```bash
cd backend

# Install deps (first time)
npm install

# Run unit tests (conflict resolver, auth)
npm test

# With coverage
npm run test:coverage
```

---

## 🛠️ Troubleshooting

| Issue | Fix |
|-------|-----|
| `DATABASE_URL` error on startup | Make sure docker-compose is running or set correct URL in `.env` |
| Flutter build fails | Run `flutter pub run build_runner build --delete-conflicting-outputs` |
| Camera not working in PWA | PWA requires HTTPS — use a proper HTTPS server or ngrok |
| Sync not working | Check API URL in desktop Settings page, ensure backend is reachable |

---

## 📋 Environment Variables

See [`backend/.env.example`](backend/.env.example) for full documentation.

**Required in production:**
- `DATABASE_URL` — PostgreSQL connection string
- `JWT_SECRET` — Random 64+ char hex string

---

*Built with ❤️ for Tunisian merchants.*
