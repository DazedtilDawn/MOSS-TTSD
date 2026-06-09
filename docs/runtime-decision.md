# MOSS-TTSD runtime decision

Status: WSL is the preferred generation runtime on this host.

Last verified: 2026-04-23T20:54:29Z

## Decision

Use the WSL runtime for OpenMOSS-Team/MOSS-TTSD-v1.0 generation on this Blackwell/Windows host. The Windows auto wrapper remains the operator entrypoint, but learned auto routing should select WSL once state/runtime_preference.json records the WSL preference.

## Verified evidence

- WSL smoke path is green after restoring the missing chat_template.jinja sidecar into the safe WSL model directory.
- Real WSL inference.py JSONL pipeline is green with non-empty WAV output and non-empty output.jsonl.
- Windows operator wrapper selects runtime=wsl-learned.
- The WSL wrapper leg invokes inference.py directly, not python -m moss_ttsd.generate.
- Windows-authored JSONL payload paths are normalized to WSL /mnt/<drive>/... paths before generation.

## Latest Step 3 output contract

- Output directory: C:\Users\apkos\ai\MOSS-TTSD\outputs\auto_wsl
- WAV count: 1
- WAV total bytes: 3884
- output.jsonl bytes: 580
- normalized JSONL bytes: 445

## Guardrails

Do not patch remote model code after the green WSL path is established. Do not churn venv pins, Hugging Face cache, or model files unless a new failure proves those layers are implicated. The durable fix belongs at the operator-wrapper boundary: learned routing plus WSL-safe JSONL normalization.
