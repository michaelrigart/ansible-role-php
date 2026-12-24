#!/usr/bin/env bash
# Applies the role for real. Run it only in a throwaway container, from the repository root:
#   docker run --rm -v "$PWD:/role:ro" ubuntu:24.04 bash /role/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck source=/dev/null
. /etc/os-release
case "$VERSION_CODENAME" in
  noble) version=8.3 ;;
  trixie) version=8.4 ;;
  *) echo "No expected PHP version for $VERSION_CODENAME" >&2; exit 1 ;;
esac

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq python3 python3-venv >/dev/null
python3 -m venv /opt/ansible
/opt/ansible/bin/pip install -q "$(grep '^ansible-core==' tests/requirements.txt)"

log=$(mktemp)
conf=/etc/php/$version

fail() { cat "$log"; echo "FAILED: $current: $*" >&2; exit 1; }

check() { current=$1; echo "=== $current"; }

play() {
  local status=0
  /opt/ansible/bin/ansible-playbook -i tests/inventory -c local \
    -e ansible_python_interpreter=/usr/bin/python3 "$@" tests/test.yml >"$log" 2>&1 || status=$?
  if grep -q 'DEPRECATION WARNING' "$log"; then fail 'Ansible printed a deprecation warning'; fi
  return "$status"
}

applies() { play "$@" || fail 'the role did not apply'; }

unchanged() { applies "$@"; grep -Eq 'changed=0 ' "$log" || fail 'the run changed something'; }

refuses() {
  local name=$1; shift
  if play "$@"; then fail 'the role applied'; fi
  grep -Eq "\"msg\": .*$name" "$log" || fail "the message does not name $name"
}

cli() { php -r "echo $1;"; }

page() { cli "file_get_contents('http://localhost/probe.php?show=$1')"; }

expect() {
  local what=$1 want=$2 got=$3
  [ "$got" = "$want" ] || fail "$what is '$got', not '$want'"
}

quiet_start() { expect 'the error output of php -v' '' "$(php -v 2>&1 >/dev/null)"; }

mkdir -p /var/www/html
cat > /var/www/html/probe.php <<'PHP'
<?php
$show = $_GET['show'];
echo match ($show) {
    'version' => PHP_MAJOR_VERSION . '.' . PHP_MINOR_VERSION,
    'files' => php_ini_scanned_files(),
    'exif', 'ftp' => var_export(extension_loaded($show), true),
    default => ini_get($show),
};
PHP

check '1. a set php_ppa_repo stops the role'
refuses php_apt_repository -e php_ppa_repo=ppa:ondrej/php
if command -v php; then fail 'PHP was installed'; fi

check '2. an unknown release stops the role'
refuses php_version -e '{"php_distribution_versions": {}}'
if command -v php; then fail 'PHP was installed'; fi

check '3. the defaults'
applies
expect 'the version' "$version" "$(cli "PHP_MAJOR_VERSION . '.' . PHP_MINOR_VERSION")"
expect 'the version in Apache' "$version" "$(page version)"
quiet_start
expect 'memory_limit' 128M "$(cli "ini_get('memory_limit')")"
[[ "$(page files)" == *"$conf/apache2/conf.d/01-custom.ini"* ]] || fail 'Apache does not load 01-custom.ini'

check '4. the defaults again'
unchanged

check '5. repository variables set to null'
unchanged -e '{"php_ppa_repo": null, "php_apt_repository": null}'

check '6. more packages, by tag'
applies --tags package -e "{\"php_packages\": [\"php$version\", \"php$version-curl\"]}"
expect 'curl' true "$(cli "var_export(extension_loaded('curl'), true)")"

check '7. other settings'
applies -e @tests/vars/custom.yml -e '{"php_disable_mods": [], "php_enable_mods": []}'
expect 'memory_limit' 200M "$(cli "ini_get('memory_limit')")"
expect 'memory_limit in Apache' 200M "$(page memory_limit)"
expect 'expose_php' '' "$(cli "ini_get('expose_php')")"
expect 'expose_php in Apache' '' "$(page expose_php)"

check '8. disabled modules'
applies -e @tests/vars/custom.yml -e '{"php_enable_mods": []}'
for module in exif ftp; do
  expect "$module" false "$(cli "var_export(extension_loaded('$module'), true)")"
  expect "$module in Apache" false "$(page "$module")"
done

check '9. an enabled module'
applies -e @tests/vars/custom.yml
expect 'ftp' true "$(cli "var_export(extension_loaded('ftp'), true)")"
expect 'ftp in Apache' true "$(page ftp)"
expect 'exif' false "$(cli "var_export(extension_loaded('exif'), true)")"
expect 'exif in Apache' false "$(page exif)"
for sapi in cli apache2; do
  expect "the $sapi link" "$conf/mods-available/ftp.ini" "$(readlink "$conf/$sapi/conf.d/30-ftp.ini")"
done
quiet_start

check '10. the custom variables again'
unchanged -e @tests/vars/custom.yml

check '11. the package tag leaves the configuration alone'
unchanged --tags package

check '12. the configuration tag, without facts, packages or a service'
applies --tags configuration -e "{\"php_packages\": [\"no-such-package\"], \"php_service\": null,
  \"test_gather_facts\": false, \"php_version\": \"$version\"}"
expect 'memory_limit' 128M "$(cli "ini_get('memory_limit')")"
expect 'memory_limit in Apache' 200M "$(page memory_limit)"

check '13. a set php_ppa_repo stops the configuration tag'
refuses php_apt_repository --tags configuration -e php_ppa_repo=ppa:ondrej/php

check '14. an unknown release stops the configuration tag'
refuses php_version --tags configuration -e '{"php_distribution_versions": {}}'

echo "All 14 checks passed on $PRETTY_NAME"
