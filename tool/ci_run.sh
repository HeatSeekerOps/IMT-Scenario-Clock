#!/usr/bin/env bash
# Runs a command; on failure, publishes the tail of its output as a GitHub
# Actions error annotation so it is readable from the run summary and the API.
# Usage: tool/ci_run.sh "Title" command args...
set -uo pipefail
title="$1"; shift
log="$(mktemp)"
"$@" 2>&1 | tee "$log"
code=${PIPESTATUS[0]}
if [ "$code" -ne 0 ]; then
  msg="$(tail -n 120 "$log" | tail -c 30000)"
  msg="${msg//'%'/'%25'}"; msg="${msg//$'\r'/}"; msg="${msg//$'\n'/'%0A'}"
  echo "::error title=${title} failed::${msg}"
fi
exit "$code"
