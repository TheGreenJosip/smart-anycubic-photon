#!/usr/bin/env bash
set -euo pipefail

STAGING="${STAGING_DIR:-/srv/anycubic_upload}"

inotifywait -m -e close_write -e moved_to --format '%f' "$STAGING" | while read -r f; do
  [ -n "$f" ] || continue

  case "$f" in
    *.pwmx|*.PWMX|*.pmwx|*.PMWX)
      sleep 1
      sudo /usr/local/sbin/anycubic-sync.sh
      ;;
  esac
done