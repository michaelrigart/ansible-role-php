# Standard CI for the php role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the php role runs the standard CI and is ready to publish from a tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` starts the
container on the host; `cases.sh` holds today's 17 checks and runs inside it.

**Tech stack:** GitHub Actions, bash, Docker, ansible-core 2.21.7, ansible-lint 26.11.1.

**Spec:** [`2026-12-25-standard-ci-design.md`](https://github.com/michaelrigart/ansible-role-aliases/blob/main/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, step 5, signed in `609a894b6ab9e0be755699931f11b58093425dab`

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 5 runs on that pull request

## What is special here

- Today's `tests/run.sh` runs inside the container. It becomes `tests/cases.sh`, and a new `tests/run.sh`
  starts the container.
- This role has no `.ansible-lint` yet, and `meta/main.yml` already has `namespace: michaelrigart`.
- The tests need only ansible-core, so `tests/requirements.txt` does not get `ansible`.
- The old lint ran without a profile. The shared `.ansible-lint` requires `production`, which leaves out five
  default rules, so `tests/run.sh` also runs the old command
  ([decision 2](https://github.com/michaelrigart/ansible-role-aliases/blob/d231b8c5c2cf5eb5d8bee4ee9a81eef409972185/docs/superpowers/specs/2026-12-25-standard-ci-design.md#decisions-made-without-you)
  of the spec).
- `tests/vars/custom.yml` is already below `tests/`, so no YAML file moves.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh`, `.ansible-lint` and `tests/requirements.txt` equal those on
  `main` of aliases, byte for byte, mode included.
- Images `ubuntu:24.04` and `debian:13`.
- `tasks`, `handlers`, `templates`, `defaults` and `vars` do not change. If the role itself is at fault, it
  is parked for Michael with the cause.
- Nothing here pushes a tag.
- The role tests run on GitHub, on the pull request. Michael decided on 2026-12-25 that they are not needed
  on this machine as well.

## Review focus

1. A check that fails inside the container: `tests/run.sh` exits non-zero on the host (Task 1).
2. `tests/run.sh` without an image: a usage line and non-zero, no container (Task 1).
3. A deprecation warning, or a second broken playbook in `tests/`: `tests/lint.sh` fails here too (Task 2).
4. A copied file that differs from aliases: the comparison of git blob ids shows it (Task 2).
5. A finding of a rule that the profile leaves out: `tests/run.sh` fails before it starts a container (Task 4).

## Task 1: Start the tests from the host

**Depends on:** nothing

**Files:** rename `tests/run.sh` to `tests/cases.sh` with `git mv`; create `tests/run.sh`; modify `README.md`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when all 17 checks pass in a
fresh container of that image.

- [x] **Step 1:** Rename. In `cases.sh` only the comment at the top changes: `tests/run.sh` starts it, in a
  throwaway container.
- [x] **Step 2:** Write `tests/run.sh`: exactly one argument, or `usage: tests/run.sh <image>` on stderr and
  exit 1. Then `docker run --rm` named `ansible-role-php-<pid>`, the role mounted read-only at `/role`,
  running `/role/tests/cases.sh`.
- [x] **Step 3:** In check 3 of `cases.sh`, expect `memory_limit` `129M`: `run.sh ubuntu:24.04` exits
  non-zero with `FAILED: 3. the defaults: memory_limit is '128M', not '129M'`. Restore it. This ran here,
  before the decision above. Without an argument: the usage line, exit 1.
- [x] **Step 4:** The README's Testing section says that `tests/run.sh <image>` starts a container and
  applies the role in it, with both images as examples.
- [x] **Step 5:** Commit: `Start the role's tests from the host`

## Task 2: The shared files

**Depends on:** Task 1 (`ci.yml` calls `tests/run.sh <image>`)

**Files:** copy `.github/workflows/ci.yml`, `tests/lint.sh`, `.ansible-lint` and `tests/requirements.txt`

- [x] **Step 1:** Copy them from aliases. `git ls-files -s` prints the same mode
  and blob id for each as `git ls-tree` does there.
- [x] **Step 2:** `tests/lint.sh` with the pinned versions: exit 0 and `Profile 'production' was required, and
  it passed`.
- [x] **Step 3:** With a second playbook `tests/broken.yml` that has `host:` for `hosts:`: non-zero. Remove it.
  Then, with a stand-in `ansible-lint` first on the `PATH` that prints `[DEPRECATION WARNING]: x` and exits
  0: exit 1 and `FAILED: a deprecation warning`. The working tree is clean afterwards.
- [x] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 3: The Galaxy name

**Depends on:** nothing

**Files:** modify `README.md`

- [x] **Step 1:** The example playbook uses `michaelrigart.php`. `MichaelRigart.` appears nowhere in
  `README.md`, `meta` or `tests`.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `php`, namespace
  `michaelrigart`, no error.
- [x] **Step 3:** Commit: `Use the michaelrigart namespace in the README`

## Task 4: The lint rules outside the profile

**Depends on:** Tasks 1 and 2

**Files:** modify `tests/run.sh`, `README.md`

- [x] **Step 1:** In a scratch copy, a wrong option for a module in `tasks` passes `tests/lint.sh` and
  `tests/run.sh`, with a stand-in `docker` that only prints its arguments.
- [x] **Step 2:** Before `docker run`, `tests/run.sh` runs `ansible-lint --strict --offline --config-file
  /dev/null` with `ANSIBLE_DEPRECATION_WARNINGS=true`, for every image. Its output goes to the terminal and
  to a temporary log that is removed on exit. A match for the pattern of `tests/lint.sh` prints `FAILED: a
  deprecation warning` and exits 1.
- [x] **Step 3:** The wrong option now fails with `args[module]`, and `docker` is not called. A stand-in
  `ansible-lint` that prints a deprecation warning: exit 1. The clean tree: `docker` is called, exit 0. A
  `docker` that exits 7: exit 7.
- [x] **Step 4:** Commit: `Keep the lint rules that the shared profile leaves out`

## Task 5: On GitHub

**Depends on:** Tasks 1 to 4, the final review and Codex's approval

- [ ] **Step 1:** Compare the shared files with aliases again, right before the pre-merge review.
- [ ] **Step 2:** Push the branch and open the PR with the table below and a link to the spec. `lint`, both
  `role` jobs and `ci` are green, each `role` job ends with `All 17 checks passed on …`, and `publish` is
  skipped.
- [x] **Step 3:** The PR would wait until aliases `v1.0.0` is published and the shared files still match. Both
  held before it opened: the `publish` job of
  [the tag's run](https://github.com/michaelrigart/ansible-role-aliases/actions/runs/51708550640) is green,
  and the four files equal those on `main` of aliases. So it needs no hold.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint --strict --offline`, default rules | the same command in `tests/run.sh`, for both images; `tests/lint.sh` also requires profile `production` |
| No deprecation warning in either | the same, in both scripts |
| The 17 checks in `ubuntu:24.04` and `debian:13` | `tests/cases.sh`, the same checks, started by `tests/run.sh` |
| No deprecation warning while the role runs | the same, in `tests/cases.sh` |
| On pull requests and pushes to `main` | the same, and on version tags |
