# Osana hairstyle asset

This folder contains the model and texture used by the optional Shiho hairstyle replacement.

## Assets

- `OsanaHairNewNP.fbx.gz` — the original FBX model, stored as a gzip-compressed binary so it can be downloaded directly from GitHub.
- `OsanaHairNew_NP.webp` — the actual texture image.
- `payload/*.b64` — the chunked FBX source retained as a fallback for older checkouts.
- `ATTRIBUTION.txt` — source and creator credits; keep this file when redistributing the asset.

## Godot setup

Open the project in Godot 4.8. The enabled editor plugin restores
`OsanaHairNewNP.fbx` from the compressed archive on first open and asks Godot
to scan/import it. Let the FBX import finish before running the match. The
texture is already present as a normal WebP file.

The scene adds `OsanaHairStyle` under `Formation/Boxer`. Its script looks for
the `Rigify` skeleton and a compatible head bone, then attaches the imported
hair. The original `Hair` node is hidden only after the replacement model and
texture have loaded successfully.

## Rollback

To disable the replacement without deleting the source files, open
`Match.tscn` and remove the `OsanaHairStyle` child from `Formation/Boxer`.
The original hair node remains in the scene. The model archive and texture can
also be kept in the repository as a reversible backup.
