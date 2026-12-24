# Modernize the PHP role for current Ansible, Ubuntu 24.04 and Debian 13

**Status:** Implemented (`michaelrigart/ansible-role-php#1`)
**Sign-off:** Michael Rigart, 2026-12-24: "I follow your recommendations"
**Size:** about 260 lines of non-test code (added plus deleted), from the files it touches:
`tasks/` (~105), `defaults/main.yml` (~60), `meta/main.yml` (~35), the new workflow (~40),
`handlers/main.yml` and the new `vars/main.yml` (~20). README and `tests/` are not counted.

## Summary

- **Goal.** The role installs and configures PHP on Ubuntu 24.04 and Debian 13 with ansible 14.2 /
  ansible-core 2.21. Today it does not parse there, and its defaults are for PHP 5.
- **Done when,** in short: a real run on both systems works without warnings and changes nothing the
  second time, syntax check and `ansible-lint` pass, and CI runs all of it on every PR.
- **Your choices (2026-12-24):** PHP from the distribution by default, with an optional extra
  repository; a playbook that still sets `php_ppa_repo` stops with a clear message; CI also runs the
  role for real. New since then: CI needs three dependencies instead of the four you agreed to.

## Mandate

- **Goal.** Bring the role up to date with ansible 14.2 / ansible-core 2.21, correct on Ubuntu 24.04
  and Debian 13, keeping its public variables and behaviour except where section "What changes for a
  playbook" names a change.
- **Done when.**
  1. With default variables, on a fresh `ubuntu:24.04` and a fresh `debian:13` container: the role
     succeeds and installs PHP 8.3 and 8.4 respectively; `php -v` prints nothing on stderr;
     `memory_limit` on the command line is `128M` (the package's own value is `-1`); a page served
     by Apache lists the role's `01-custom.ini` among its loaded files; a second run reports
     `changed=0`.
  2. With custom variables on both systems: a module in `php_disable_mods` is no longer loaded, a
     module in `php_enable_mods` is linked at its own priority, a changed parameter reaches both the
     command line and Apache, so the service was restarted.
  3. A set `php_ppa_repo` stops the role before it changes anything, with a message that names
     `php_apt_repository`; an empty one does not. A release the role does not know stops it with a
     message that names `php_version`, unless `php_version` is set.
  4. `ansible-playbook --syntax-check` and `ansible-lint --strict` pass. Neither their output nor
     that of any run in 1 and 2 contains Ansible's `[DEPRECATION WARNING]`; one fails the check,
     also when the command itself exits 0.
  5. A workflow runs 1 to 4 on every pull request and is green on this one.
  6. With `php_apt_repository` set to packages.sury.org and `php_version: '8.5'`, both systems get
     PHP 8.5 from it and a second run reports `changed=0`. Run by hand, not in CI; the PR gives the
     result.
  7. The README describes every variable and every change for a playbook.
- **May touch.** This repository only: `defaults/`, `handlers/`, `meta/`, `tasks/`, `templates/`,
  `tests/`, `vars/`, `.github/workflows/`, `README.md`, `.gitignore`, `docs/superpowers/`. Not
  `LICENSE`, the other roles or `master`. Throwaway containers on this machine may contact the
  package mirrors, PyPI and packages.sury.org.
- **Increments.** One.
- **Dependencies.** For CI and tests only; each was looked up at its registry on 2026-12-24, is the
  intended package and is older than seven days. The role itself needs only `ansible.builtin`.
  - `ansible-core` 2.21.7 (https://pypi.org/project/ansible-core/, 2026-11-30), the newest release
    of the line that ansible 14.2 installs; smaller than the `ansible` package.
  - `ansible-lint` 26.11.1 (https://pypi.org/project/ansible-lint/, 2026-11-25).
  - `actions/checkout` v7.0.1 (https://github.com/actions/checkout, 2026-07-20), pinned to commit
    `3d3c42e5aac5ba805825da76410c181273ba90b1`.
- **Pre-authorised actions.** none.
- **Decisions I expect to make without you.**
  1. A default differs between the two systems in a way recon missed: I fix the default and name it
     in the README.
  2. A lint rule asks to rename a public variable: I keep the name and skip the rule on that line.
  3. A package mirror fails in CI: I rerun the job; I add no retries to the workflow.
  4. packages.sury.org is unreachable or broken during the run: the code ships, and the PR lists
     that path as not tested under "Check by hand".

## What is there today

Checked on 2026-12-24 in containers of both systems.

- `include:` no longer exists, so nothing parses. `state: installed` is invalid. `apt_repository` is
  deprecated and leaves ansible-core in 2.25; `deb822_repository` replaces it.
- `ppa:ondrej/php`, the default source, "is frozen and no longer receives updates"
  (https://launchpad.net/~ondrej/+archive/ubuntu/php). Its maintainer now publishes for Ubuntu and
  Debian at https://packages.sury.org/php/, where the unversioned `php` package is 8.6 today.
- Ubuntu 24.04 ships PHP 8.3 and Debian 13 ships 8.4 (security support until the end of 2027 and
  2028). All paths carry the version: `/etc/php/<version>/…`.
- The packages enable their own modules, at `10-opcache.ini` and so on. The role's default links
  break that: a second `05-opcache.ini` makes every PHP start print "Cannot load Zend OPcache - it
  was already loaded", and `json.ini` no longer exists, so its task fails.
- `tests/test.yml` names the role as `../../ansible-role-php`. In a checkout with another folder
  name, such as this one, it silently tests a different copy.

## What changes for a playbook

| Variable | Was | Becomes | Why |
|---|---|---|---|
| `php_version` | – | new; `8.3` on Ubuntu 24.04, `8.4` on Debian 13 | paths and package names carry the version |
| `php_ppa_repo` | `ppa:ondrej/php` | removed; a non-empty value stops the role | the PPA is frozen, PPAs do not exist on Debian |
| `php_apt_repository` | – | new; empty, so the distribution's packages | replaces `php_ppa_repo` |
| `php_packages` | `php5` | `php<php_version>` | `php5` does not exist |
| `php_mods_path`, `php_config_files` | `/etc/php5/…` | `/etc/php/<php_version>/…` | the packages' paths |
| `php_enable_mods` | opcache, pdo, json, readline | empty | the packages enable their own modules |

Unchanged: `php_service` (`apache2`), `php_disable_mods` (empty), the shape of every list, the
`128M` limit in the two `01-custom.ini` files, the tags `package` and `configuration`, and the
handler name `php_restart_service`, which a playbook may notify. Supported platforms become Ubuntu
noble and Debian trixie; xenial and trusty go. The minimum Ansible version becomes 2.21, the only
one tested.

## Design

- **Version.** `vars/main.yml` maps the release name to its PHP version (`noble: '8.3'`, `trixie:
  '8.4'`). The default of `php_version` looks the release up there and is empty for an unknown one.
  With `php_version` set, the role needs no facts.
- **Checks first.** `tasks/main.yml` starts with an assertion tagged `always`: `php_ppa_repo` is
  unset or empty, and `php_version` is not empty. Then it imports `package.yml` and
  `configuration.yml` with their present tags.
- **Extra repository.** `php_apt_repository` is a dictionary with `uris`, `suites`, `components` and
  `signed_by`, passed as they are to `deb822_repository` under the fixed name `php`. When it is set,
  the role first installs `ca-certificates` and `python3-debian`, which the download of the key and
  the module need and a minimal system lacks, and refreshes the package index on every run, so a
  repository added a moment ago is always seen. Without it the index is refreshed at most hourly, as
  today. The README example:

  ```yaml
  php_version: '8.5'
  php_apt_repository:
    uris: https://packages.sury.org/php/
    suites: "{{ ansible_facts['distribution_release'] }}"
    components: main
    signed_by: https://packages.sury.org/php/apt.gpg
  ```

- **Syntax.** Full module names, `loop` with `subelements`, `true`/`false`, quoted modes, and one
  `apt` call with the whole package list.
- **Handler.** It gets a readable name and listens to `php_restart_service`.
- **Tests.** `tests/test.yml` finds the role from its own folder, so it always tests the checkout it
  is in. One script, `tests/run.sh`, runs inside a fresh container, installs the pinned
  `ansible-core` and checks "Done when" 1 to 3, and the warnings of those runs. CI and a developer
  start it with the same `docker run` line.
- **Workflow.** `.github/workflows/ci.yml` runs on pull requests and on pushes to `master`, with
  read-only permissions: one job for syntax check and lint, which also fails on a warning, and one
  job per system for `tests/run.sh`. The pinned versions of both Python packages live in
  `tests/requirements.txt`.

## Rejected

- **packages.sury.org by default:** newer PHP, but every server then depends on a third party, and a
  user reported on 2026-10-26 that its Apache library clashes with Ubuntu 24.04's
  (https://codeberg.org/oerdnj/deb.sury.org/issues/73).
- **Translating `ppa:` strings to the new module:** it needs a Launchpad lookup for the key, works
  on Ubuntu only and serves a frozen archive.
- **The unversioned `php` package as default:** with an extra repository it moves to the next PHP
  release by itself, while the configured paths stay behind.
- **Keeping the default module links with corrected names:** they would repeat what the packages do
  and break again at the next change of a priority.

## Risks

- **No systemd in the containers.** The restart runs through Apache's init script there, so the
  systemd path of the `service` module is not covered. It is Ansible's own code, not this role's.
- **Library warning.** ansible-core 2.21 prints a `CryptographyDeprecationWarning` with the newest
  `cryptography` package. It comes from Ansible itself; the check in "Done when" 4 looks for
  Ansible's own marker, which is what a role can cause.
- **Disabled modules can come back.** The role removes a module's link, as it always did; an upgrade
  of the PHP packages puts it back until the next run of the role. Doing it the packages' own way
  (`phpdismod`) would change the shape of `php_disable_mods`, so the README names the limit instead.
- **Not included.** The role does not migrate a PHP 5 server, does not remove an extra repository
  once `php_apt_repository` is emptied, and does not set up PHP-FPM beyond what the variables allow.

## Decisions made without you

1. **A new extra repository that does not work is removed again; an existing entry is never
   removed** (2026-12-24, after reviews of the first version).
   - **What came up.** The design says how a repository is added, not what happens when it fails. A
     broken entry makes every later `apt update` on the server fail. The old module took the
     repository out again when the package index could not be read; the new one leaves it there.
     Also, the role refreshes the index before it writes the repository, so an entry that has
     stopped working would keep the role from correcting it.
   - **Options.** Leave a failed entry, remove it, restore the previous entry and key, or remove it
     only when it is new.
   - **Taken.** The role looks whether `/etc/apt/sources.list.d/php.sources` exists before it
     starts. When adding the repository or reading the index fails, it deletes that file only if it
     did not exist, and stops with the error. An existing entry stays as the run wrote it, because
     the failure may be an outage. The role installs `ca-certificates` and `python3-debian` before
     it writes the repository, as designed, from the index the server has when that cannot be
     refreshed. No failure there stops the role by itself, because the broken entry may be the
     cause. So a run with a corrected variable or a renewed key gets to write it. Only a missing
     `python3-debian` that cannot be installed prevents that; the module then stops the role and
     names it.
   - **Why.** It keeps the old behaviour for a mistyped new repository, and an outage never deletes
     an existing entry. The cost: a mistyped change to a working entry replaces it, so that source
     is gone and `apt update` fails until a corrected run. The role stops with the error, so this is
     visible at once. The old module put the earlier entry back; doing that here would mean keeping
     copies of the entry and its key.
   - **To reverse.** Delete the `rescue` part of the repository block in `tasks/package.yml` and
     check 15 in `tests/run.sh`. A failed new entry then stays until a later run corrects it or
     someone deletes the file.
