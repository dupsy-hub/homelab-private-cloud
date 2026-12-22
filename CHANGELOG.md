# Changelog

All notable changes to this project are recorded here. Versions follow
[semantic versioning](https://semver.org).

## [1.0.0] - 2026-12-22

First stable release.

### Platform

- Proxmox VE installed on Debian 13 inside a GitHub Actions job, with a
  private network for its servers.
- Terraform creates two unprivileged LXC containers, `identity` and `apps`,
  with its own Proxmox login that has limited rights.
- Ansible sets them up: all updates and daily security updates, SSH with keys
  only and no root, a firewall that also covers Docker's ports, and Docker.

### Single sign-on

- Authentik behind HTTPS, set up from blueprints kept in Git.
- Grafana has no passwords of its own. It logs in through Authentik, and its
  roles come from Authentik.
- Proxmox logs in through Authentik too. Only one Authentik group may use it,
  and its members are Proxmox administrators. Proxmox's own login stays, so an
  Authentik failure cannot lock anybody out.

### Tests

- CI on every pull request: Terraform, Ansible, shell and workflow checks,
  Terraform tests, and secret scanning.
- Pull requests that change the platform build all of it from nothing, in
  about 10 minutes: servers, setup, HTTPS, a closed firewall, logins to
  Grafana and Proxmox for an admin and a normal user, a wrong password, and a
  second Terraform and Ansible run that must change nothing.

### See it

- Every full test takes pictures of the logins with a headless browser, and
  keeps them with the run for 30 days.
- Started by hand with "live", the test machine joins a Tailscale network after
  the test and stays open for up to 90 minutes, so a browser can use the cloud.

### Known limits

- One node, and nothing is kept after a test run: no backups, no monitoring
  of the servers, no shared Terraform state.
- Certificates and passwords are made for each run.
- Docker runs inside LXC containers, which isolates less than virtual
  machines.

[1.0.0]: https://github.com/dupsy-hub/homelab-private-cloud/releases/tag/v1.0.0
