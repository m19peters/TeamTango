#!/usr/bin/env bash
set -euo pipefail

[ ! -d '/agent/repos/TeamTango' ] || cd '/agent/repos/TeamTango' || exit $?

npm ci
