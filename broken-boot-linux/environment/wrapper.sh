#!/bin/bash
set -a
source /app/.env
set +a

exec python3 /app/processor.py