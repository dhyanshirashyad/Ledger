# Ledger local-development backup

This archive preserves the development and planning branches at their exact original commit IDs alongside the published iPhone build on main. The original Iron upstream remains under the GPLv3 license.

- Development tip: d6a09b5ccfbaff585a1580de2032fa747608cd57
- Planning tip: 0c86994fdefa237390b9ac3bbb8cf9860cd3546f
- Required upstream base: de02504fca4b0721b26e315f3755fc4878d397ae
- Bundle SHA-256: 584d6631cd3263a5bbb4e2d522e3ddb505dbbeb55f8e7723368e4c9d02881fa
- iPhone ZIP SHA-256: d8682f13266f1c4f6c34ee4912cf91e0e53b4bea064b278481757257563e8475

## Restore exact source and commit history

Download Ledger-development.bundle from this backup branch. Then run:

```sh
git clone https://github.com/karimknaebel/Iron.git Ledger-development
cd Ledger-development
git bundle verify ../Ledger-development.bundle
git fetch ../Ledger-development.bundle development/ledger:development/ledger planning/phase-0:planning/phase-0
git switch development/ledger
```

If the required upstream base is not available locally, fetch it from the original Iron repository before verifying the bundle. The bundle contains the original development and planning commits, not a rewritten snapshot. The separately preserved iPhone ZIP is the local standalone build package; use the current main branch for the latest published build.
