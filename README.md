# rhel-autoiso

Generate auto-installable ISOs for RHEL family distributions (AlmaLinux, Rocky, RHEL, CentOS Stream) from an official ISO.

## Overview

- **Unattended installation**: Kickstart (Anaconda)
- **Post-install customization**: cloud-init (NoCloud) embedded in the ISO
- **Rigid base**: `ks/ks.cfg` stable kickstart file
- **Variables**: `profiles/<name>/user-data` and `profiles/<name>/meta-data`

## Structure

```
rhel-autoiso/
├── ks/
│   └── ks.cfg                      # Base Kickstart (LVM + separate partitions)
├── profiles/
│   ├── default/                    # Minimal base installation
│   ├── webserver/                  # Nginx + PHP-FPM
│   ├── database/                   # PostgreSQL
│   ├── kubernetes-node/            # containerd + kubelet (ready for kubeadm join)
│   └── hardened/                   # CIS Benchmark hardening
├── scripts/
│   ├── build_iso.sh                # Build ISO (requires mkksiso)
│   ├── build_iso_wrapper.sh        # Cross-platform wrapper (Docker/Podman)
│   └── validate.sh                 # Validate configurations before build
├── Dockerfile                      # Fedora image for building on Debian/others
└── README.md
```

## Requirements

### Option 1: Fedora/RHEL/Alma/Rocky (native)

```bash
dnf install lorax pykickstart python3-pyyaml
```

### Option 2: Debian/Ubuntu/Others (via Docker or Podman)

The project includes a wrapper that automatically detects the environment and uses a container if needed.

```bash
# Install Docker or Podman
apt install docker.io   # Debian/Ubuntu
# or
apt install podman      # Daemonless alternative

# Use the wrapper (automatic detection)
scripts/build_iso_wrapper.sh --base ... --out ... --ks ... --profile ...
```

The wrapper will:
1. Check if `mkksiso` is available natively
2. If not, build a Docker/Podman image based on Fedora
3. Execute the build inside the container

### Dependencies summary

| Dependency | Usage | Installation |
|------------|-------|--------------|
| `mkksiso` | Build ISO | `lorax` (Fedora/RHEL) or container |
| `ksvalidator` | Kickstart validation | `pykickstart` (optional) |
| `python3` + PyYAML | YAML validation | `python3-pyyaml` (optional) |

## Quick Start

### 1. Validate configurations

```bash
# Validate kickstart and profile
scripts/validate.sh --ks ks/ks.cfg --profile profiles/default

# Validate only the kickstart
scripts/validate.sh --ks ks/ks.cfg

# Strict mode (fail on warnings)
scripts/validate.sh --ks ks/ks.cfg --profile profiles/webserver --strict
```

### 2. Build the ISO

```bash
# With a local ISO
scripts/build_iso.sh \
  --base iso/AlmaLinux-10.1-x86_64-boot.iso \
  --out /path/rhel-auto.iso \
  --ks ks/ks.cfg \
  --profile profiles/default

# With automatic download
ISO_URL=https://repo.almalinux.org/almalinux/10/isos/x86_64/AlmaLinux-10.1-x86_64-boot.iso \
ISO_SHA256=68a9e14fa252c817d11a3c80306e5a21b2db37c21173fd3f52a9eb6ced25a4a0 \
scripts/build_iso.sh \
  --base iso/AlmaLinux-10.1-x86_64-boot.iso \
  --out /path/webserver.iso \
  --ks ks/ks.cfg \
  --profile profiles/webserver

# Cross-platform (Debian/Ubuntu/etc.)
scripts/build_iso_wrapper.sh \
  --base iso/AlmaLinux-10.1-x86_64-boot.iso \
  --out /path/rhel-auto.iso \
  --ks ks/ks.cfg \
  --profile profiles/default
```

## Available Profiles

| Profile | Description | Key packages |
|---------|-------------|--------------|
| `default` | Minimal installation | cloud-init, openssh-server |
| `webserver` | Web server | nginx, php-fpm, php-mysqlnd |
| `database` | Database server | postgresql-server, postgresql-contrib |
| `kubernetes-node` | K8s node | containerd, kubelet, kubeadm, kubectl |
| `hardened` | Hardened server | aide, audit, chrony |

### Profile: default

Minimal installation with cloud-init. Good starting point for customizations.

### Profile: webserver

- Nginx configured with PHP-FPM
- Test page at `/var/www/html/index.php`
- Health check endpoint `/health.php`
- Firewall configured (HTTP/HTTPS)

### Profile: database

- PostgreSQL initialized and configured
- Listening on all interfaces (private networks)
- User `appuser` and database `appdb` created
- **Important**: Change the default password!

### Profile: kubernetes-node

- containerd as runtime
- kubelet, kubeadm, kubectl installed
- Kernel modules and sysctl configured
- Swap disabled
- **After install**: Run `kubeadm join` to join the cluster

### Profile: hardened

Hardening based on CIS Benchmark RHEL 9:
- Dangerous kernel modules disabled
- Secure sysctl (source routing, redirects, etc.)
- Hardened SSH (strong ciphers, root login disabled)
- Auditd with CIS rules
- AIDE initialized (file integrity)
- Warning banner

## Creating a Custom Profile

```bash
# Copy an existing profile
cp -r profiles/default profiles/my-profile

# Edit user-data
vim profiles/my-profile/user-data

# Update instance-id in meta-data
vim profiles/my-profile/meta-data

# Validate
scripts/validate.sh --profile profiles/my-profile

# Build
scripts/build_iso.sh --base ... --profile profiles/my-profile ...
```

### user-data structure

```yaml
#cloud-config
hostname: my-server
fqdn: my-server.local

users:
  - name: admin
    groups: [wheel]
    sudo: ["ALL=(ALL) NOPASSWD:ALL"]
    shell: /bin/bash
    ssh_authorized_keys:
      - "ssh-ed25519 AAAA..."

packages:
  - vim
  - htop

write_files:
  - path: /etc/my-file.conf
    content: |
      config=value
    owner: root:root
    permissions: '0644'

runcmd:
  - systemctl enable --now my-service
```

### meta-data structure

```yaml
instance-id: iid-unique01
local-hostname: my-server
```

## Common cloud-init directives

| Directive | Usage |
|-----------|-------|
| `hostname` | Hostname |
| `users` | User creation |
| `ssh_authorized_keys` | SSH keys |
| `packages` | Packages to install |
| `write_files` | Files to create |
| `runcmd` | Commands to execute (first boot) |
| `bootcmd` | Commands to execute (every boot) |

## Important Notes

### Installation vs Post-install

- **Kickstart**: Partitioning, base packages, initial network configuration
- **cloud-init**: Users, service configuration, customization (first boot)

### Security

- Root is locked in the Kickstart by default
- Create accounts via cloud-init with SSH keys
- For passwords, use `mkpasswd --method=sha-512`

### Network

The Kickstart configures DHCP by default. For static IP, modify `ks/ks.cfg`:

```
network --bootproto=static --ip=192.168.1.100 --netmask=255.255.255.0 --gateway=192.168.1.1 --nameserver=8.8.8.8 --device=link --activate
```

Or configure via cloud-init in `user-data`:

```yaml
network:
  version: 2
  ethernets:
    eth0:
      addresses:
        - 192.168.1.100/24
      gateway4: 192.168.1.1
      nameservers:
        addresses: [8.8.8.8, 8.8.4.4]
```

### Multi-distro Support

The kickstart and profiles are designed for the RHEL family (Alma, Rocky, RHEL, CentOS Stream). Package names may vary depending on the version.

| Distro | Tested version | Notes |
|--------|----------------|-------|
| AlmaLinux | 9, 10 | OK |
| Rocky Linux | 9 | OK |
| RHEL | 9 | OK |
| CentOS Stream | 9 | OK |

## Troubleshooting

### Installation fails at partitioning

Check that the target disk is large enough (minimum ~25 GB recommended).

### cloud-init doesn't execute

1. Check that cloud-init is in `%packages` in the kickstart
2. Check the `%post` section that copies the NoCloud seed
3. Logs: `/var/log/cloud-init.log` and `/var/log/cloud-init-output.log`

### Validation fails

```bash
# See detailed errors
scripts/validate.sh --ks ks/ks.cfg --profile profiles/default 2>&1

# Check YAML syntax
python3 -c "import yaml; yaml.safe_load(open('profiles/default/user-data'))"
```

### ISO doesn't boot

1. Verify the source ISO with `sha256sum`
2. Check that `mkksiso` ran without errors
3. Test with both BIOS and UEFI

## Contributing

1. Create a branch for your feature/fix
2. Validate configurations: `scripts/validate.sh --strict ...`
3. Test the ISO build
4. Submit a PR

## License

MIT
