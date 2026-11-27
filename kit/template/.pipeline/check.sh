#!/usr/bin/env bash
# The project's headless checks. Exit 0 means green: CI applies `ci-green` on that alone, and the
# development agent may not push for review until it passes. Replace the body with your build,
# lint and tests. Write any logs worth keeping to "$LOG_DIR" (CI uploads it on failure).
set -euo pipefail
LOG_DIR="${LOG_DIR:-./logs}"
mkdir -p "$LOG_DIR"

echo "No project checks defined yet; edit .pipeline/check.sh." | tee "$LOG_DIR/check.log"
