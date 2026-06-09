# WSL bring-up runbook for MOSS-TTSD

This runbook captures the known-good path for bringing up MOSS-TTSD on a Windows + WSL host where native Windows generation is brittle.

## 1. Use the WSL repo as the generation backend

Expected WSL repo:

```bash
/home/apkos/ai/MOSS-TTSD
```

Expected Windows operator repo:

```powershell
C:\Users\apkos\ai\MOSS-TTSD
```

## 2. Keep safe WSL model directories

Expected safe model paths:

```bash
/home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_TTSD_v1_0_clean
/home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_Audio_Tokenizer_clean
```

The MOSS TTSD safe model directory must include chat_template.jinja.

## 3. Verify the direct WSL pipeline before touching wrappers

Run inference.py directly from WSL with:

```bash
source /home/apkos/ai/MOSS-TTSD/.venv/bin/activate
cd /home/apkos/ai/MOSS-TTSD
python inference.py \
  --model_path /home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_TTSD_v1_0_clean \
  --codec_model_path /home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_Audio_Tokenizer_clean \
  --input_jsonl examples/examples.jsonl \
  --save_dir outputs/pipeline_check \
  --mode voice_clone_and_continuation \
  --batch_size 1 \
  --text_normalize \
  --sample_rate_normalize
```

Green means at least one non-empty .wav and a non-empty output.jsonl.

## 4. Then verify the Windows operator surface

From Windows PowerShell, learned auto routing should select WSL:

```powershell
. C:\Users\apkos\ai\MOSS-TTSD\tools\moss_ttsd_runtime_state.ps1
Set-RuntimePreference -ModelId 'OpenMOSS-Team/MOSS-TTSD-v1.0' -Runtime 'wsl' -Reason 'wsl_green_transformers_5_0_plus_chat_template'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\apkos\ai\MOSS-TTSD\tools\moss_ttsd_generate_auto.ps1 -Jsonl C:\Users\apkos\ai\MOSS-TTSD\examples\examples.jsonl -OutDir C:\Users\apkos\ai\MOSS-TTSD\outputs\auto_wsl -Runtime auto
```

Expected stdout includes runtime=wsl-learned, followed by a successful healthcheck.

## 5. Important failure classifier

If direct WSL inference.py is green but the Windows auto wrapper produces no WAVs, treat it as an operator-wrapper or path-shape bug first. Do not touch model files, venv pins, Hugging Face cache, or native runtime until wrapper path fidelity is ruled out.
