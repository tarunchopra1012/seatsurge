#!/usr/bin/env bash
#
# One-command setup for a fresh clone.
# Checks the things that fail confusingly if they're wrong, then brings
# dependencies and local infrastructure up.

set -euo pipefail

cd "$(dirname "$0")/.."

red() { printf '\033[31m%s\033[0m\n' "$1"; }
green() { printf '\033[32m%s\033[0m\n' "$1"; }
info() { printf '\033[2m%s\033[0m\n' "$1"; }

# ── Node ────────────────────────────────────────────────────────────
# The lockfile is tied to the npm major that ships with this Node version.
# A mismatch produces an "npm ci can only install when package.json and
# package-lock.json are in sync" error that looks like a dependency problem
# but isn't — so check it here rather than let it surface later.
want="$(tr -d '[:space:]' < .nvmrc)"
have="$(node -v 2>/dev/null | sed 's/^v//')" || {
  red "Node is not installed. This project needs Node ${want}."
  exit 1
}

if [ "$have" != "$want" ]; then
  red "Node version mismatch: found ${have}, expected ${want} (.nvmrc)"
  info "  nvm install ${want} && nvm use"
  info "  Continuing anyway is usually fine on the same major version,"
  info "  but a different major will break 'npm ci'."
  [ "${have%%.*}" = "${want%%.*}" ] || exit 1
fi
green "✓ Node ${have}  (npm $(npm -v))"

# ── Docker ──────────────────────────────────────────────────────────
if ! docker info >/dev/null 2>&1; then
  red "Docker is not running. Start Docker Desktop and re-run."
  exit 1
fi
green "✓ Docker is running"

# ── Environment ─────────────────────────────────────────────────────
if [ ! -f .env ]; then
  cp .env.example .env
  green "✓ Created .env from .env.example"
else
  green "✓ .env already exists"
fi

# ── Dependencies ────────────────────────────────────────────────────
info "Installing dependencies…"
npm ci
green "✓ Dependencies installed"

# ── Infrastructure ──────────────────────────────────────────────────
# --wait blocks until every service reports healthy, so a green run here
# means Mongo's replica set is initiated and Redpanda is accepting clients.
info "Starting MongoDB, Redis and Redpanda…"
docker compose up -d --wait
green "✓ Infrastructure healthy"

cat <<'EOF'

Ready. Next:

  npm run dev           # api + web + worker together
  npm run dev:api       # http://localhost:3000/api
  npm run dev:web       # http://localhost:4200
  npm run dev:worker    # no HTTP; logs and stays alive

  npm run verify        # lint + test + build, the way CI does
  npm run graph         # project dependency graph

EOF
