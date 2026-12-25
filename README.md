Ansible PHP Role
=================

An ansible role for installing and configuring PHP on Ubuntu 24.04 and Debian 13. It needs
ansible-core 2.21 or newer and no extra collections.

PHP comes from the distribution's own packages. You can add another package repository if you need a
different PHP version.

For more information on PHP, [visit the PHP website](https://www.php.net)

Role Variables
--------------

| Variable | Default | Meaning |
|---|---|---|
| `php_version` | `8.3` on Ubuntu 24.04, `8.4` on Debian 13 | PHP version, used in the package name and paths below. Set it yourself on any other release, or when the play does not gather facts |
| `php_apt_repository` | `{}` | extra package repository, see below |
| `php_packages` | `php<version>` | list of PHP packages to install |
| `php_service` | `apache2` | service to restart after a change; empty for none |
| `php_mods_path` | `/etc/php/<version>/mods-available` | path to the PHP module files |
| `php_config_files` | `01-custom.ini` for the command line and Apache, with `memory_limit: 128M` | list of ini files, each with a `location`, a `filename` and its `parameters` |
| `php_disable_mods` | `[]` | list of dicts, each with a `location` and the `mods` (link names) to remove there |
| `php_enable_mods` | `[]` | list of dicts, each with a `location` and the `mods` to link there, each with a `name` and a `priority` |

The packages enable their own modules, so `php_enable_mods` is only needed for something else, such as
another load order:

```yaml
php_disable_mods:
  - location: /etc/php/8.3/apache2/conf.d
    mods:
      - 20-exif.ini
      - 20-ftp.ini
php_enable_mods:
  - location: /etc/php/8.3/apache2/conf.d
    mods:
      - name: ftp.ini
        priority: '30'
```

An upgrade of the PHP packages puts a disabled module back. It is removed again the next time the role
runs.

### Another package repository

`php_apt_repository` takes the `uris`, `suites`, `components` and `signed_by` of the
[deb822_repository](https://docs.ansible.com/ansible/latest/collections/ansible/builtin/deb822_repository_module.html)
module. For example, PHP 8.5 from [packages.sury.org](https://packages.sury.org/php/):

```yaml
php_version: '8.5'
php_apt_repository:
  uris: https://packages.sury.org/php/
  suites: "{{ ansible_facts['distribution_release'] }}"
  components: main
  signed_by: https://packages.sury.org/php/apt.gpg
```

If a new repository does not work, the role removes it again and stops. If you change one that is already
on the server and the change does not work, the role stops and leaves the changed entry, and `apt update`
fails until you correct the variable and run the role again. The entry is
`/etc/apt/sources.list.d/php.sources`; delete it yourself to stop using the repository, because emptying
the variable does not remove it.

Example Playbook
-------------------------

```yaml
- hosts: servers
  roles:
     - { role: michaelrigart.php, become: true }
```

Changes from earlier versions
-----------------------------

Earlier versions were written for PHP 5 on Ubuntu 14.04 and 16.04, which are no longer supported.

- `php_ppa_repo` is gone, and the role stops when it is still set. Its default, `ppa:ondrej/php`, no
  longer receives updates. The default is now the distribution's PHP; use `php_apt_repository` for
  another source.
- `php_version` is new, because package names and paths now contain the version. The role stops when it
  has no version: on a release it does not know, or without facts, set the variable.
- A change to an existing extra repository that does not work is no longer undone, see above.
- `php_packages` defaults to `php<version>` instead of `php5`.
- `php_mods_path` and `php_config_files` point to `/etc/php/<version>` instead of `/etc/php5`.
- `php_enable_mods` is empty by default. The packages enable their own modules, and the old links would
  load OPcache twice.
- The minimum Ansible version is 2.21.

Testing
-------

Both scripts need the versions in `tests/requirements.txt`. `tests/lint.sh` runs the syntax check and
ansible-lint. `tests/run.sh` runs ansible-lint once more with its default rules, then applies the role in a
throwaway Docker container of the image you name, and checks the result:

```sh
tests/run.sh ubuntu:24.04
tests/run.sh debian:13
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
