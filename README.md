# rhel-autoiso

Projet pour generer des ISO auto-installables (famille RHEL : Alma, Rocky, RHEL, CentOS Stream) a partir d'un ISO officiel.

## Principe
- Installation non interactive : Kickstart (Anaconda).
- Personnalisation post-install : cloud-init (NoCloud) integre dans l'ISO.
- Base rigide : `ks/ks.cfg` stable.
- Variables : `profiles/<nom>/user-data` et `profiles/<nom>/meta-data`.

## Structure
- `ks/ks.cfg` : base Kickstart (LVM + /home /opt /var /var/log /tmp).
- `profiles/default/` : exemple de variables cloud-init.
- `scripts/build_iso.sh` : construit l'ISO en injectant KS + seed.

## Pre-requis
- `mkksiso` (paquet lorax sur RHEL/Alma/Rocky).

## Usage rapide
1) Placer l'ISO officiel dans `iso/` ou fournir `ISO_URL` / `--iso-url`.
2) Modifier `profiles/default/user-data` selon vos besoins.
3) Lancer le build:

```bash
ISO_URL=https://repo.almalinux.org/almalinux/10/isos/x86_64/AlmaLinux-10.1-x86_64-boot.iso ISO_SHA256=68a9e14fa252c817d11a3c80306e5a21b2db37c21173fd3f52a9eb6ced25a4a0 scripts/build_iso.sh \
  --base iso/AlmaLinux-10.1-x86_64-boot.iso \
  --out /path/rhel-auto.iso \
  --ks ks/ks.cfg \
  --profile profiles/default
```

## Notes importantes
- cloud-init s'applique apres l'installation (premier boot). Pour les choix d'installation (partitionnement, packages, etc.), tout passe par Kickstart.
- Pour bare metal et VM, NoCloud fonctionne si le seed est accessible localement (ici integre dans l'ISO et copie lors du %post).
- Le root est verrouille dans le Kickstart. Creer les comptes via cloud-init.

## Variables cloud-init courantes
- `users` (utilisateurs, clefs SSH)
- `ssh_authorized_keys`
- `packages`
- `runcmd` / `bootcmd`

## Support multi-distros
Le kickstart et le build sont concus pour la famille RHEL. Adapter les packages/chemins si besoin selon la version.
