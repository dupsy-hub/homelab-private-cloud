# homelab-private-cloud

A small private cloud on Proxmox, built with Terraform and Ansible, with single
sign-on.

There is no permanent server. GitHub Actions installs a real Proxmox on a
temporary machine, tests the project on it, and throws it away.

> Status: in progress. Proxmox installs and runs virtual machines in the test.
> Terraform, Ansible and single sign-on come next.

## Roadmap

- [x] Proxmox running inside a GitHub Actions job
- [ ] Virtual machines created with Terraform
- [ ] Servers set up with Ansible
- [ ] Single sign-on with Authentik, used by Grafana
- [ ] Proxmox using the same login

## How the test works

```text
GitHub's temporary machine
 └─ Proxmox, in a virtual machine      start-proxmox.sh, install-proxmox.sh
     └─ private network 10.10.10.0/24  setup-network.sh
         └─ virtual machines           check-proxmox.sh
```

The test ([`e2e.yml`](.github/workflows/e2e.yml)) follows the official steps to
[install Proxmox on Debian](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie).
It then starts a Debian server inside Proxmox, logs in to it, and checks that
it reaches the internet. Everything that is downloaded as a file is checked
against a known checksum.

The machine needs hardware virtualization and about 16 GB of memory. GitHub's
free runners for public repositories have both.

## Development

```bash
make init    # install the git hooks, needs pre-commit
make check   # run the quick checks
```

The scripts are made for a temporary machine: do not run them on your own.

## Licence

[MIT](LICENSE)
