#!/usr/bin/env bash
# Compatibility entry point for the original environment helper.
set -euo pipefail
if [[ $# != 2 ]]; then
  echo "Usage: bash terraform/env.sh NAME <plan|apply|output|destroy>" >&2
  exit 2
fi
case $2 in
  apply) action=create ;;
  plan|output|destroy) action=$2 ;;
  *) echo "Unknown Terraform action: $2" >&2; exit 2 ;;
esac
exec bash "$(dirname "${BASH_SOURCE[0]}")/../devbox" "$action" "$1"
