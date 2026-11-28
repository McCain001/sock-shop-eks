# Load-balanced web servers on AWS (Terraform + Ansible)

Project from the Tech Sphere Academy cloud track. The goal: a web tier that keeps serving traffic when a server dies or gets busy, with the whole setup automated so a new server is configured exactly like the others.

- **Terraform** builds the VPC, EC2 instances across 2 availability zones, an Application Load Balancer with health checks, an ACM certificate and a Route 53 record.
- **Ansible** configures every Ubuntu server the same way: patches, SSH hardening, firewall, fail2ban, Nginx with TLS.
- **Bash** scripts glue it together and test it: deploy, load test, availability check, failover test.

## Architecture

```
                     https://web.example.com
                               |
                         Route 53 (alias)
                               |
                 Application Load Balancer  (ACM cert, HTTP -> HTTPS redirect)
                 health check: GET /health every 10s
                      /                      \
          +-------- AZ a ---------+   +-------- AZ b ---------+
          |  web-1   web-3  web-5 |   |  web-2   web-4        |
          |  Ubuntu 24.04, Nginx  |   |  Ubuntu 24.04, Nginx  |
          |  :443 self-signed TLS |   |  :443 self-signed TLS |
          +-----------------------+   +-----------------------+
```

Traffic is encrypted end to end: the ALB terminates the public certificate from ACM, then talks HTTPS to Nginx on each instance using a self-signed cert that Ansible generates.

Security groups:
- ALB: 80/443 from anywhere, can only talk to the web SG on 443
- Web: 443 only from the ALB SG, 22 only from my IP (`admin_cidr`)

## What Ansible does

| role | |
|---|---|
| `common` | apt update/upgrade, base packages, timezone, hostname, unattended security upgrades, chrony, a `sysinfo` helper script |
| `hardening` | SSH: no root login, no passwords, key auth only, `AllowUsers`, short login grace time. UFW default deny with only 22 (rate limited) and 443 open. fail2ban jail for sshd. sysctl network hardening |
| `nginx` | Nginx install, self-signed ECDSA cert, TLS 1.2/1.3 only with modern ciphers, HSTS and security headers, `/health` endpoint, page that shows which server answered |

`site.yml` runs on half the fleet at a time (`serial: 50%`) so the load balancer always has healthy targets while config changes roll out.

`patch.yml` does rolling OS updates one server at a time: upgrade, reboot only if `/var/run/reboot-required` exists, wait for `/health` to come back, then move to the next server.

## Usage

Requirements: terraform, ansible, aws cli, jq, nc, an SSH key, and a domain with a Route 53 hosted zone.

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# set hosted_zone, domain_name, admin_cidr (curl ifconfig.me)

./scripts/deploy.sh
```

`deploy.sh` runs terraform, waits for SSH on every instance, runs the playbook, then checks the site through the load balancer. Terraform writes `ansible/inventory/hosts.ini` itself, so there's no copying IPs around.

Patch everything later:

```bash
cd ansible && ansible-playbook patch.yml
```

Tear down:

```bash
./scripts/destroy.sh
```

## Testing it

**Load spike.** `load_test.sh` steps through 10 → 50 → 100 → 200 → 100 → 10 concurrent workers (60s each) with [hey](https://github.com/rakyll/hey), while `availability_check.sh` makes a normal request every 0.5s and records how many succeed.

```bash
./scripts/load_test.sh https://web.example.com
```

**Server failure.** Stop one instance and watch the ALB pull it out of rotation:

```bash
./scripts/availability_check.sh https://web.example.com 300   # terminal 1
./scripts/failover_test.sh ha-web-web-1                       # terminal 2
```

**Load balancing.** Refresh the page a few times, the "Served by" line changes. `availability_check.sh` also prints how many responses each backend served.

### Results

| test | requests | failed | availability |
|---|---|---|---|
| load spike (6 min, up to 200 workers) | | | |
| one instance stopped | | | |

<!-- fill in from the availability_check output -->

## Gotchas

- **cloud-init holding the apt lock.** On fresh instances the first apt task fails because cloud-init is still running its own updates. `site.yml` waits on `cloud-init status --wait` first.
- **Ubuntu 24.04 calls the SSH service `ssh`**, not `sshd`. The handler uses the right name.
- **Locking yourself out with UFW.** The SSH allow rule has to come before `ufw enable`. The hardening role adds the rules first and enables last.
- **UFW `limit` vs Ansible.** `limit` blocks an IP after 6 connections in 30s. SSH ControlPersist in `ansible.cfg` reuses one connection per host so Ansible doesn't trip it.
- **Nginx 1.24 on Ubuntu 24.04** doesn't support the newer `http2 on;` directive, so the config uses `listen 443 ssl http2`.
- **Keepalive timeout.** Nginx keepalive (65s) is set above the ALB idle timeout (60s). If it's lower, Nginx can close a connection the ALB is about to reuse, which shows up as random 502s under load.

## Cost

5x t3.micro + ALB + Route 53 zone is roughly $1.50/day in us-east-1 (some of it covered by free tier). Destroy it when you're done.

## Ideas for later

- Move instances to private subnets behind a NAT and use SSM Session Manager instead of SSH
- Auto Scaling Group with a launch template + Ansible pull, instead of a fixed count
- CloudWatch alarms on `UnHealthyHostCount` and 5xx
- WAF in front of the ALB
