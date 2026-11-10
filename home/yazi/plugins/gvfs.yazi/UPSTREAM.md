# Upstream provenance

- Repository: https://github.com/boydaihungst/gvfs.yazi
- Commit: `c92953ca74fc8b67830548e3a91d9fda3dc57433`
- Upstream `main.lua` SHA-256: `6f625601daf068b8a2a23376b455258fa26e1bfbf4f1bb431ac81b9692ad1a8d`
- License: MIT; original copyright retained in `LICENSE`.
- Upstream compatibility: Yazi 26.5.6–26.9.1; local deployment targets 26.9.1.

`main.lua` and `assets/automount.sh` are maintained locally. Home Manager deploys
this directory directly; do not install another `gvfs` copy with `ya pkg`.
Upstream's keyring service unit is intentionally not imported: NixOS already
manages GNOME Keyring. See `README.md` for local behavior and configuration.
