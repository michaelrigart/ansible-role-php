# Modernize the PHP role: implementation plan

**Status:** Implemented (`michaelrigart/ansible-role-php#1`). Do not run it again. Reviews added three
checks to `tests/run.sh` after this plan (15 to 17, the extra repository) and replaced `expose_php` by
`auto_globals_jit`; the spec's "Decisions made without you" says why.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development
> (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use
> checkbox (`- [ ]`) syntax for tracking.

**Goal:** the PHP role runs correctly on Ubuntu 24.04 and Debian 13 with ansible-core 2.21, and CI
proves it on every pull request.

**Architecture:** the role keeps its shape (defaults, two task files, one handler, one template) and
gains `vars/main.yml` with the PHP version per release. `tests/run.sh` applies the role for real
inside a throwaway container; `tests/lint.sh` holds the static checks. The workflow only calls them.

**Tech stack:** Ansible (`ansible.builtin` only), Bash, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global constraints

- Targets: Ubuntu 24.04 (`noble`, PHP `8.3`) and Debian 13 (`trixie`, PHP `8.4`); other releases need
  `php_version`.
- Pins: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `actions/checkout` at
  `3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1). No other dependency.
- Every public variable, the tags `package` and `configuration` and the handler name
  `php_restart_service` keep working, except as the spec's table says.
- No Ansible `[DEPRECATION WARNING]` in any output.
- Commits: imperative mood, one per task, no attribution lines.
- A check counts only after it has been seen failing without the change it guards.

## Review focus

Each line is covered by a check in task 1.

1. A play without facts (`gather_facts: false`) that sets `php_version`: the role works.
2. `php_apt_repository` set to null, the way the old variable was switched off: distribution
   packages, no error.
3. `--tags configuration` alone: the variable checks still run, and no package task does.
4. `php_service` set to null: the configuration changes, nothing restarts, nothing fails.
5. A YAML boolean as an ini value (`expose_php: false`): PHP reads it as off.

## Files

| File | Holds |
|---|---|
| `defaults/main.yml` | public variables, derived from `php_version` |
| `vars/main.yml` (new) | `php_distribution_versions`: release name to PHP version |
| `tasks/main.yml` | the two variable checks, then the imports |
| `tasks/package.yml` | extra repository and packages |
| `tasks/configuration.yml` | ini files and module links |
| `handlers/main.yml` | the restart |
| `meta/main.yml` | Galaxy metadata |
| `tests/test.yml`, `tests/vars/custom.yml` (new) | the play, and the custom variables |
| `tests/run.sh`, `tests/lint.sh`, `tests/requirements.txt` (new) | real run, static checks, pins |
| `.github/workflows/ci.yml` (new) | calls both scripts |

`templates/config.ini.j2` and `tests/inventory` do not change.

---

### Task 1: The role, driven by a real run

**Depends on:** nothing

**Produces:** `tests/run.sh`, run as
`docker run --rm -v "$PWD:/role:ro" <image> bash /role/tests/run.sh`; `tests/requirements.txt`;
`tests/test.yml`; the role's variables as the spec's table names them.

- [ ] **Step 1: Write the play and its data.** `tests/test.yml` is one play on `all` with the role
  given as `"{{ playbook_dir | dirname }}"` and `become: true`; `gather_facts` comes from
  `test_gather_facts | default(true)`. `tests/vars/custom.yml` sets, for both the `cli` and the
  `apache2` directory of `/etc/php/{{ php_version }}`:
  - `php_config_files`: `01-custom.ini` with `memory_limit: 200M` and `expose_php: false`;
  - `php_disable_mods`: `20-exif.ini` and `20-ftp.ini`;
  - `php_enable_mods`: `ftp.ini` at priority `'30'`.

- [ ] **Step 2: Write `tests/run.sh`** (`set -euo pipefail`). It installs `python3` and
  `python3-venv`, puts the `ansible-core` line of `tests/requirements.txt` in a virtual environment,
  and takes the expected version from the container: `noble` 8.3, `trixie` 8.4. A helper `play` runs
  `ansible-playbook -i tests/inventory -c local -e ansible_python_interpreter=/usr/bin/python3` on
  `tests/test.yml`, prints and keeps the output, and fails the script when the output contains
  `DEPRECATION WARNING`. Then, in this order, each a named check that stops the script. "Both" means
  on the command line and on a page served by Apache. Runs 7 to 9 each change one kind of thing, so
  the page shows whether that task alone restarts Apache.

  | # | Run | Must hold |
  |---|---|---|
  | 1 | `-e php_ppa_repo=ppa:ondrej/php` | fails, names `php_apt_repository`; `php` is not installed |
  | 2 | `-e '{"php_distribution_versions": {}}'` | fails, names `php_version`; `php` is not installed |
  | 3 | no variables | both report the expected `PHP_MAJOR_VERSION.PHP_MINOR_VERSION`; `php -v` prints nothing on stderr; `memory_limit` is `128M` on the command line; the page lists `/etc/php/<version>/apache2/conf.d/01-custom.ini` in `php_ini_scanned_files()` |
  | 4 | no variables again | `changed=0` |
  | 5 | `-e '{"php_ppa_repo": null, "php_apt_repository": null}'` | `changed=0` |
  | 6 | `--tags package` with `php_packages` as `php<version>` and `php<version>-curl` | the command line loads `curl` |
  | 7 | `custom.yml`, both module lists overridden to `[]` | both report `memory_limit` `200M` and an empty `expose_php` |
  | 8 | `custom.yml`, `php_enable_mods` overridden to `[]` | neither `exif` nor `ftp` is loaded in both |
  | 9 | `custom.yml` | `ftp` is loaded in both, from the link `30-ftp.ini`; `exif` is not; `php -v` prints nothing on stderr |
  | 10 | `custom.yml` again | `changed=0` |
  | 11 | `--tags package`, no other variables | `changed=0`, although the default settings differ from the present ones |
  | 12 | `--tags configuration` with `php_packages: [no-such-package]`, `php_service: null`, `test_gather_facts: false` and `php_version: "<version>"` | succeeds; `memory_limit` is `128M` on the command line and still `200M` on the page |
  | 13 | `--tags configuration -e php_ppa_repo=ppa:ondrej/php` | fails, names `php_apt_repository` |
  | 14 | `--tags configuration -e '{"php_distribution_versions": {}}'` | fails, names `php_version` |

  The page is a file the script writes to `/var/www/html`; PHP itself fetches it from `localhost`, so
  no extra tool is installed. The images never start a service at package installation, so Apache
  answering in run 3 proves the handler ran.

- [ ] **Step 3: See it fail on the old role.** Run the `docker run` line on `ubuntu:24.04`.
  Expected: check 1 fails, because Ansible refuses `include` and never names `php_apt_repository`.

- [ ] **Step 4: Write the role.**
  - `defaults/main.yml`: the spec's table. `php_version` is
    `php_distribution_versions[ansible_facts['distribution_release']] | default('')`;
    `php_apt_repository` is `{}`; both module lists are `[]`.
  - `tasks/main.yml`: two `assert` tasks tagged `always`, each with its own `fail_msg` naming the
    variable to set, then `import_tasks` for the two files with their tags. The first uses
    `php_ppa_repo | default('') is falsy`, the second that `php_version` is not empty.
  - `tasks/package.yml`: when `php_apt_repository is truthy`, install `ca-certificates` and
    `python3-debian`, then `deb822_repository` named `php` with the four keys. After that one `apt`
    task, `Install packages`, with the whole list; its `cache_valid_time` is `0` with an extra
    repository and `3600` without.
  - `tasks/configuration.yml`: the three present tasks with `loop`, `subelements('mods')` for the
    module lists and mode `'0644'`, all notifying `php_restart_service`.
  - `handlers/main.yml`: `Restart the PHP service`, `listen: php_restart_service`, when `php_service
    is truthy`.
  - `meta/main.yml`: `namespace: michaelrigart`, `role_name: php`, `min_ansible_version: '2.21'`,
    platforms Ubuntu `noble` and Debian `trixie`, `galaxy_tags` instead of `categories`.

- [ ] **Step 5: See it pass.** Run the `docker run` line on `ubuntu:24.04` and on `debian:13`, at the
  same time. Expected: all 14 checks pass on both.

- [ ] **Step 6: Revert checks.** In a scratch copy, one at a time, see the check in brackets fail:
  the old default module links with the new paths (3); no `notify` on the ini task (3), on the disable
  task (8), on the enable task (9); the `package` tag removed from the
  package import (6) and the `configuration` tag added to it (12); the `package` tag added to the
  configuration import (11); `always`
  removed from the first assertion (13) and from the second (14); `apt_repository` in place of
  `deb822_repository`, with an extra repository set (the deprecation check).

- [ ] **Step 7: Commit:** `Run on Ubuntu 24.04 and Debian 13 with current Ansible`

### Task 2: Static checks and CI

**Depends on:** Task 1 (`tests/run.sh`, `tests/requirements.txt`, `tests/test.yml`)

- [ ] **Step 1: Write `tests/lint.sh`** (`set -euo pipefail`): run `ansible-playbook -i
  tests/inventory --syntax-check tests/test.yml` and `ansible-lint --strict --offline` from the
  repository root, print the output, exit non-zero when either fails or when the output contains
  `DEPRECATION WARNING`.
- [ ] **Step 2: See it fail and pass.** In a scratch copy, `include:` in `tasks/main.yml` fails the
  syntax check, a short module name fails lint, and a stand-in `ansible-playbook` on the `PATH` that
  prints `[DEPRECATION WARNING]: x` and exits 0 fails the script. On the branch it passes. A finding
  in the role is fixed there; a rule that wants a public variable renamed is skipped on that line.
- [ ] **Step 3: Write `.github/workflows/ci.yml`:** on `pull_request` and on `push` to `master`,
  `permissions: contents: read`, checkout with `persist-credentials: false`, all jobs on
  `ubuntu-24.04`. Job `lint` installs `tests/requirements.txt` in a virtual environment and runs
  `tests/lint.sh`. Job `run` has a matrix of `ubuntu:24.04` and `debian:13` with `fail-fast: false`
  and runs the `docker run` line.
- [ ] **Step 4:** `shellcheck tests/*.sh` prints nothing, and `tests/lint.sh` passes with the workflow
  in place, because ansible-lint also checks workflow files.
- [ ] **Step 5: Commit:** `Check the role on every pull request`

### Task 3: README

**Depends on:** Task 1 (variable names and behaviour)

- [ ] **Step 1: Rewrite `README.md`:** what the role does and on which systems; every variable with
  its default; the packages.sury.org example from the spec; "Changes from earlier versions" with every
  row of the spec's table and the dropped platforms and Ansible versions; that a disabled module comes
  back after a package upgrade until the next run; that the role needs facts unless `php_version` is
  set; how to run both test scripts. License and author sections stay.
- [ ] **Step 2: Check it against the code:** each variable in `defaults/main.yml` appears in the
  README and the other way round, apart from the removed `php_ppa_repo`.
- [ ] **Step 3: Commit:** `Describe the current variables and what changed`

### Task 4: The extra repository, by hand

**Depends on:** Task 1

- [ ] **Step 1:** In a fresh container of each system, remove `ca-certificates` after the virtual
  environment exists, so the role has to install it, and run `tests/test.yml` with the README's
  packages.sury.org example. Expected: `php -v` says 8.5, `apt-cache policy php8.5` names
  packages.sury.org, no deprecation warning, and a second run reports `changed=0`.
- [ ] **Step 2:** Keep the output for the pull request. Nothing to commit unless it finds a defect,
  which then goes into the role with a check in `tests/run.sh` if one is possible without the third
  party.

### Task 5: Finish

**Depends on:** Tasks 1 to 4

- [ ] Run `tests/lint.sh` and both `docker run` lines on the final commit.
- [ ] Final branch review, then Codex's pre-merge review against `origin/master`.
- [ ] Push `feat/modernize`, open the pull request against `master`, wait for CI and fix what it
  finds. The last commit sets the spec's status to `Implemented` with the pull request's reference.
