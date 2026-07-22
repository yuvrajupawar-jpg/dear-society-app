#!/bin/sh
# Container startup: apply schema, seed once (idempotent), then run the API.
set -e

echo "==> Applying database schema (prisma db push)..."
npx prisma db push --accept-data-loss

echo "==> Seeding initial data (idempotent)..."
npx prisma db seed || echo "==> Seed step skipped or already applied (non-fatal)."

echo "==> Starting Dear Society API..."
node dist/main.js
