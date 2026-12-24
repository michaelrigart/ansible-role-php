#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

log=$(mktemp "${TMPDIR:-/tmp}/php-role-lint.XXXXXX")
trap 'rm -f "$log"' EXIT

ansible-playbook -i tests/inventory --syntax-check tests/test.yml 2>&1 | tee "$log"
ansible-lint --strict --offline 2>&1 | tee -a "$log"

if grep -q 'DEPRECATION WARNING' "$log"; then
  echo 'FAILED: Ansible printed a deprecation warning' >&2
  exit 1
fi
