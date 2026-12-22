#!/usr/bin/env bash
# Candidate Filter Agent - start on macOS / Linux
set -e
cd "$(dirname "$0")"
[ -d .venv ] || python3 -m venv .venv
source .venv/bin/activate
python -m pip install -q --disable-pip-version-check -r requirements.txt
if [ ! -f .env ]; then
  cp .env.example .env
  echo "A .env file was created. Fill in your Azure OpenAI details, then run ./run.sh again."
  exit 0
fi
echo "Starting at http://localhost:8000  (Ctrl+C to stop)"
python -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
