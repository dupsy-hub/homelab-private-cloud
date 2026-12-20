# homelab-private-cloud

A small private cloud on Proxmox, built with Terraform and Ansible, with single
sign-on.

There is no permanent server. GitHub Actions installs a real Proxmox on a
temporary machine, tests the project on it, and throws it away.

> Status: in progress. Terraform creates the servers on Proxmox in the test.
> Ansible and single sign-on come next.

## Roadmap

- [x] Proxmox running inside a GitHub Actions job
- [x] Virtual machines created with Terraform
- [ ] Servers set up with Ansible
- [ ] Single sign-on with Authentik, used by Grafana
- [ ] Proxmox using the same login

## How the test works

```text
GitHub's temporary machine
 └─ Proxmox, in a virtual machine      start-proxmox.sh, install-proxmox.sh
     └─ private network 10.10.10.0/24  setup-network.sh
         ├─ identity  10.10.10.10      terraform/
         └─ apps      10.10.10.11
```

The test ([`e2e.yml`](.github/workflows/e2e.yml)) follows the official steps to
[install Proxmox on Debian](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie).
Terraform then creates the two servers. The test logs in to each one, checks
its name and internet, and checks that running Terraform again changes nothing.
Files that are downloaded are checked against a known checksum.

## Servers

They are listed in [`terraform/variables.tf`](terraform/variables.tf). To add
one, add a line there. They run Debian 13, accept only SSH keys, and can only be
reached through Proxmox.

Terraform has its own Proxmox login with limited rights, not root
([`create-token.sh`](scripts/create-token.sh)). Its state is thrown away with
the test machine. A permanent setup would need shared, locked state.

The machine needs hardware virtualization and about 16 GB of memory. GitHub's
free runners for public repositories have both.

## Development

```bash
make init    # install the git hooks, needs pre-commit and Terraform
make check   # run the quick checks
```

The scripts are made for a temporary machine: do not run them on your own.

## Licence

[MIT](LICENSE)
