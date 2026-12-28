#!/usr/bin/env bash
# Informational only. Availability is not a reservation or trademark clearance.
set -euo pipefail
for name in app_network appnetwork app_network_core app_network_dio app_network_flutter; do
  if code=$(curl --connect-timeout 10 --max-time 20 -sL -o /dev/null -w '%{http_code}' "https://pub.dev/api/packages/$name"); then
    case "$code" in
      200) result='registered' ;;
      404) result='unregistered at this moment' ;;
      *) result='not verified' ;;
    esac
  else
    code='network-error'
    result='not verified'
  fi
  printf '%-24s %-14s %s\n' "$name" "$code" "$result"
done
