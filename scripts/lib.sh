#!/usr/bin/env bash
set -euo pipefail

ts() { date '+%F %T'; }
log() { printf "[%s] %s\n" "$(ts)" "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

require_root() {
  [ "$(id -u)" -eq 0 ] || die "Run as root."
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing command: $1"
}

# Load config.env if present, else example
load_config() {
  local cfg="${1:-install/config.env}"
  if [ -f "$cfg" ]; then
    # shellcheck disable=SC1090
    source "$cfg"
  else
    die "Missing $cfg. Copy install/config.example.env to install/config.env and edit."
  fi
}