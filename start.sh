#!/usr/bin/env bash
# One-step start for STARS on Mac or Linux.
#
# Run it from this folder:   bash start.sh
#
# The first time it: makes .env, starts Oracle in Docker, waits until Oracle is ready,
# installs the packages, builds the database, and opens the app.
# After that it only starts Oracle and the app. Your data stays.
set -e
cd "$(dirname "$0")"

say() { printf "\n\033[1;32m==> %s\033[0m\n" "$1"; }
stop() { printf "\n\033[1;31mStopped: %s\033[0m\n" "$1"; exit 1; }

# 1. Check the tools.
command -v docker >/dev/null || stop "Docker is not installed. Install Docker Desktop, open it, then run this again."
command -v node >/dev/null || stop "Node.js is not installed. Install the LTS version from https://nodejs.org, then run this again."
docker info >/dev/null 2>&1 || stop "Docker is not running. Open Docker Desktop, wait until it says running, then run this again."

# 2. Settings file. The example passwords are fine on your own laptop.
if [ ! -f .env ]; then
  say "Making your settings file (.env)"
  cp .env.example .env
fi
PORT=$(grep -E '^PORT=' .env | cut -d= -f2 | tr -d '[:space:]')
PORT=${PORT:-3001}

# 3. Start Oracle and wait until it is healthy.
say "Starting Oracle in Docker (the first time downloads about 10 GB, please wait)"
docker compose up -d
printf "Waiting for Oracle to be ready"
until [ "$(docker inspect -f '{{.State.Health.Status}}' stars-oracle 2>/dev/null)" = "healthy" ]; do
  printf "."
  sleep 10
done
echo " ready."

# 4. Packages.
if [ ! -d node_modules ]; then
  say "Installing the app's packages"
  npm install
fi

# 5. Build the database, only the first time.
if [ ! -f .stars-db-ready ]; then
  say "Building the STARS database (first time only)"
  npm run setup-db
  touch .stars-db-ready
fi

# 6. Open the browser a few seconds after the app starts, then run the app.
say "Starting STARS at http://localhost:$PORT  (press Ctrl+C to stop)"
( sleep 4
  if command -v open >/dev/null; then open "http://localhost:$PORT"
  elif command -v xdg-open >/dev/null; then xdg-open "http://localhost:$PORT" >/dev/null 2>&1
  fi ) &
npm start
