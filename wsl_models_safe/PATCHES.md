# WSL model-safe patches

Last updated: 2026-04-23T20:54:29Z

## Applied model-side repair

Copied the missing chat template sidecar into the safe WSL model directory:

- Source: /mnt/c/Users/apkos/ai/MOSS-TTSD/models/MOSS-TTSD-v1.0/chat_template.jinja
- Target: /home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_TTSD_v1_0_clean/chat_template.jinja

Rationale: the source model directory had chat_template.jinja, while tokenizer_config.json did not embed the chat template. The Transformers 5.0 WSL runtime needed the sidecar in the safe model directory.

## Non-changes

- No remote-code patching after the green path.
- No venv or package-pin churn after the green path.
- No Hugging Face cache churn after the green path except the targeted stale module-cache clear used during smoke recovery.
- No native Windows runtime dependency changes.

## Operator-wrapper repair

The Windows auto wrapper routes learned WSL runs to the proven WSL inference.py surface and normalizes Windows-authored JSONL payload strings such as C:/... or C:\... into /mnt/<drive>/... before generation.
