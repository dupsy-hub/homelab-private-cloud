# homelab-private-cloud

A small private cloud on Proxmox, built with Terraform and Ansible, with single
sign-on.

There is no permanent server. GitHub Actions installs a real Proxmox on a
temporary machine, tests the project on it, and throws it away.

> Status: complete, [v1.0.0](CHANGELOG.md). In the test, Terraform creates the
> servers on Proxmox, Ansible sets them up and installs Authentik, and Grafana
> and Proxmox itself log in through Authentik.

## What it does

- Proxmox running inside a GitHub Actions job
- Servers created with Terraform, as LXC containers
- Servers set up with Ansible
- Authentik, the login system
- Grafana using the Authentik login
- Proxmox using the same login

## How the test works

```text
GitHub's temporary machine (Ubuntu)
 └─ Debian 13 VM, turned into Proxmox  start-proxmox.sh, install-proxmox.sh
     └─ private network 10.10.10.0/24  setup-network.sh
         ├─ identity  10.10.10.10      terraform/, prepare-servers.sh
         └─ apps      10.10.10.11      (LXC containers)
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

They are unprivileged LXC containers, not virtual machines. The first version
used virtual machines, but GitHub's machines differ: on about half of them a
virtual machine inside Proxmox, itself a virtual machine, ran Authentik too
slowly to start within 20 minutes. Containers share Proxmox's kernel, so they
add no layer and run at nearly full speed. Docker runs inside them with
Proxmox's `nesting` option. [`prepare-servers.sh`](scripts/prepare-servers.sh)
does the first-start work that cloud-init does for a virtual machine.

[Ansible](ansible/site.yml) then gives each one all updates and daily security
updates, SSH without passwords or root, a firewall, and Docker. Docker normally
opens its ports to everybody, past the firewall. Here the firewall checks those
too, and the test proves it. Ansible takes the list of servers from Terraform.

`identity` also gets [Authentik](ansible/roles/authentik), behind
[Caddy](ansible/roles/https) for HTTPS. The passwords and certificates are new
in every test ([`create-secrets.sh`](scripts/create-secrets.sh)) and never in
Git.
`apps` gets [Grafana](ansible/roles/grafana), which has no passwords of its own.
Everybody logs in through Authentik, and the role in Grafana comes from
Authentik: its administrators are Grafana admins, and the `demo` user is an
editor ([`grafana-blueprint.yaml.j2`](ansible/roles/authentik/templates/grafana-blueprint.yaml.j2)).

The test opens Grafana the way a browser does, is sent to Authentik, logs in,
and checks the role it gets back. It also checks that a wrong password is
refused, and that nothing is open without logging in.

Proxmox itself logs in through Authentik too, as a second login method next to
its own ([`setup-proxmox-login.sh`](scripts/setup-proxmox-login.sh)). Only
Authentik's group `proxmox-admins` may use it, and its members are Proxmox
administrators. The test logs in to Proxmox as `akadmin`, checks the rights it
gets, and checks that `demo` is turned away by Authentik.

Terraform has its own Proxmox login with limited rights, not root
([`create-token.sh`](scripts/create-token.sh)). Its state is thrown away with
the test machine. A permanent setup would need shared, locked state.

The machine needs hardware virtualization and about 16 GB of memory. GitHub's
free runners for public repositories have both.

## See it

Every full test takes pictures of the logins with a browser that has no
screen ([`take-screenshots.py`](scripts/take-screenshots.py)): Authentik's
login page, Grafana as `demo` and as `akadmin`, Proxmox refusing `demo`, and
Proxmox with its two containers as `akadmin`. They are kept with the run for
30 days, under "screenshots".

To click around yourself, start the e2e workflow by hand with "live" ticked.
After the test, the machine joins your [Tailscale](https://tailscale.com)
network and stays open for up to 90 minutes. The run's log says how to point
your browser at it ([`live-demo.sh`](scripts/live-demo.sh)). It needs two
repository secrets: `TS_AUTHKEY`, an ephemeral Tailscale auth key, and
`DEMO_PASSWORD`, 16 to 64 letters and digits, which becomes the password of
`akadmin` and `demo`.

## Known limits

- It is a test environment that lives for one run. Nothing is kept, so there
  are no backups, no monitoring of the servers and no shared Terraform state.
- One Proxmox node, so nothing is highly available.
- The certificates come from a private authority made for each run. A real
  setup would use a lasting authority or a public domain.
- The passwords are made for each run and never leave the test machine, except
  the one from `DEMO_PASSWORD` in a live look. A real setup would keep them in
  a vault.
- Docker runs inside LXC containers, which is fast but isolates less than
  virtual machines. Proxmox recommends virtual machines for Docker.

## Development

```bash
pip install -r requirements.txt
make init    # install the git hooks, needs Terraform
make check   # run the quick checks
```

The scripts are made for a temporary machine: do not run them on your own.

## Licence

[MIT](LICENSE)
