#!/usr/bin/env bash
set -euo pipefail

[ ! -d '/agent/repos/TeamTango' ] || cd '/agent/repos/TeamTango' || exit $?

exec npm run dev -- --host 0.0.0.0 --port 5173
