param(
  [Parameter(Mandatory=$true)][string]$Jsonl,
  [string]$OutDir = "./outputs",
  [ValidateSet('auto','native','wsl')][string]$Runtime = 'auto',
  [int]$NativeStartupGraceSeconds = 12,
  [string]$ModelId = 'OpenMOSS-Team/MOSS-TTSD-v1.0'
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'moss_ttsd_runtime_state.ps1')

$repo = Split-Path -Parent $PSScriptRoot
$windowsRepo = [System.IO.Path]::GetFullPath($repo)
$wslRepo = '/home/apkos/ai/MOSS-TTSD'
$wslModel = '/home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_TTSD_v1_0_clean'
$wslCodec = '/home/apkos/ai/MOSS-TTSD/wsl_models_safe/MOSS_Audio_Tokenizer_clean'
$nativeWrapper = Join-Path $PSScriptRoot 'moss_ttsd_generate.ps1'

function Resolve-FullPath {
  param([Parameter(Mandatory=$true)][string]$PathLike)
  if ([System.IO.Path]::IsPathRooted($PathLike)) {
    return [System.IO.Path]::GetFullPath($PathLike)
  }
  return [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $PathLike))
}

function Convert-WindowsPathToWsl {
  param([Parameter(Mandatory=$true)][string]$WindowsPath)
  $full = [System.IO.Path]::GetFullPath($WindowsPath)
  if ($full -notmatch '^(?<drive>[A-Za-z]):\\(?<rest>.*)$') {
    throw "Cannot convert Windows path to WSL path: $WindowsPath"
  }
  $drive = $matches['drive'].ToLowerInvariant()
  $rest = $matches['rest'] -replace '\\','/'
  if ([string]::IsNullOrEmpty($rest)) {
    return "/mnt/$drive"
  }
  return "/mnt/$drive/$rest"
}

function ConvertTo-BashLiteral {
  param([Parameter(Mandatory=$true)][string]$Value)
  $safe = $Value.Replace("'", "'\''")
  return "'" + $safe + "'"
}

function Invoke-WslGeneration {
  param(
    [Parameter(Mandatory=$true)][string]$ResolvedJsonl,
    [Parameter(Mandatory=$true)][string]$ResolvedOutDir
  )

  $jsonlWsl = Convert-WindowsPathToWsl -WindowsPath $ResolvedJsonl
  $outWsl = Convert-WindowsPathToWsl -WindowsPath $ResolvedOutDir
  $normalizedWsl = "$outWsl/.wsl_input.normalized.jsonl"

  $wslRepoArg = ConvertTo-BashLiteral -Value $wslRepo
  $wslModelArg = ConvertTo-BashLiteral -Value $wslModel
  $wslCodecArg = ConvertTo-BashLiteral -Value $wslCodec
  $jsonlArg = ConvertTo-BashLiteral -Value $jsonlWsl
  $outArg = ConvertTo-BashLiteral -Value $outWsl
  $normalizedArg = ConvertTo-BashLiteral -Value $normalizedWsl

  $cmd = @"
set -euo pipefail
source $wslRepoArg/.venv/bin/activate
cd $wslRepoArg
python - $jsonlArg $normalizedArg <<'PY'
from pathlib import Path
import json
import re
import sys

src = Path(sys.argv[1])
dst = Path(sys.argv[2])

_win_drive = re.compile(r'^([A-Za-z]):[\\/](.*)$')

def normalize_string(value: str) -> str:
    match = _win_drive.match(value)
    if not match:
        return value
    drive = match.group(1).lower()
    rest = match.group(2).replace(chr(92), '/')
    return f'/mnt/{drive}/{rest}' if rest else f'/mnt/{drive}'

def normalize(value):
    if isinstance(value, str):
        return normalize_string(value)
    if isinstance(value, list):
        return [normalize(item) for item in value]
    if isinstance(value, dict):
        return {key: normalize(item) for key, item in value.items()}
    return value

dst.parent.mkdir(parents=True, exist_ok=True)
record_count = 0
with src.open('r', encoding='utf-8') as fin, dst.open('w', encoding='utf-8') as fout:
    for line_number, line in enumerate(fin, start=1):
        stripped = line.strip()
        if not stripped:
            continue
        try:
            payload = json.loads(stripped)
        except json.JSONDecodeError as exc:
            raise SystemExit(f'jsonl normalization failed at line {line_number}: {exc}')
        fout.write(json.dumps(normalize(payload), ensure_ascii=False) + '\n')
        record_count += 1
if record_count < 1:
    raise SystemExit(f'jsonl normalization failed: no records in {src}')
print(f'jsonl_normalized records={record_count} dst={dst}')
PY
python inference.py \
  --model_path $wslModelArg \
  --codec_model_path $wslCodecArg \
  --input_jsonl $normalizedArg \
  --save_dir $outArg \
  --mode voice_clone_and_continuation \
  --batch_size 1 \
  --text_normalize \
  --sample_rate_normalize
python - $outArg <<'PY'
from pathlib import Path
import sys
out = Path(sys.argv[1])
wav_files = sorted(out.glob('*.wav'))
if not wav_files:
    raise SystemExit('healthcheck failed: no wav files found in ' + str(out))
bad = [str(p) for p in wav_files if p.stat().st_size <= 0]
if bad:
    raise SystemExit('healthcheck failed: empty wav files: ' + ', '.join(bad))
output_jsonl = out / 'output.jsonl'
if not output_jsonl.exists():
    raise SystemExit('healthcheck failed: output.jsonl missing at ' + str(output_jsonl))
if output_jsonl.stat().st_size <= 0:
    raise SystemExit('healthcheck failed: output.jsonl is empty at ' + str(output_jsonl))
normalized_jsonl = out / '.wsl_input.normalized.jsonl'
if not normalized_jsonl.exists() or normalized_jsonl.stat().st_size <= 0:
    raise SystemExit('healthcheck failed: normalized JSONL missing or empty at ' + str(normalized_jsonl))
total = sum(p.stat().st_size for p in wav_files)
print(f'healthcheck=ok wav_count={len(wav_files)} wav_bytes={total} output_jsonl_bytes={output_jsonl.stat().st_size} normalized_jsonl_bytes={normalized_jsonl.stat().st_size}')
PY
"@

  $cmd = $cmd -replace "`r`n", "`n"

  # MOSS-TTSD loads a large model into the single local GPU. Running two WSL
  # generations concurrently can exhaust RTX 5090 VRAM and make the desktop
  # unresponsive. Serialize WSL GPU inference across wrapper processes.
  $mutexName = 'Global\MOSS_TTSD_GPU_INFERENCE_LOCK'
  $mutex = [System.Threading.Mutex]::new($false, $mutexName)
  $acquired = $false
  try {
    Write-Output "gpu_lock=waiting name=$mutexName"
    $acquired = $mutex.WaitOne()
    Write-Output "gpu_lock=acquired name=$mutexName"
    & wsl.exe bash -lc $cmd
    return $LASTEXITCODE
  } finally {
    if ($acquired) {
      $mutex.ReleaseMutex()
      Write-Output "gpu_lock=released name=$mutexName"
    }
    $mutex.Dispose()
  }
}

function Invoke-NativeGeneration {
  param(
    [Parameter(Mandatory=$true)][string]$ResolvedJsonl,
    [Parameter(Mandatory=$true)][string]$ResolvedOutDir
  )
  if (-not (Test-Path $nativeWrapper)) {
    throw "Native wrapper not found: $nativeWrapper"
  }
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $nativeWrapper -Jsonl $ResolvedJsonl -OutDir $ResolvedOutDir
  return $LASTEXITCODE
}

$resolvedJsonl = Resolve-FullPath -PathLike $Jsonl
if (-not (Test-Path $resolvedJsonl)) {
  throw "JSONL not found: $resolvedJsonl"
}
$resolvedOutDir = Resolve-FullPath -PathLike $OutDir
New-Item -ItemType Directory -Force -Path $resolvedOutDir | Out-Null

$selectedRuntime = $Runtime
$label = $Runtime
if ($Runtime -eq 'auto') {
  $pref = Get-RuntimePreference -ModelId $ModelId
  if ($null -ne $pref -and $pref.runtime -eq 'wsl') {
    $selectedRuntime = 'wsl'
    $label = 'wsl-learned'
  } elseif ($null -ne $pref -and $pref.runtime -eq 'native') {
    $selectedRuntime = 'native'
    $label = 'native-learned'
  } else {
    $selectedRuntime = 'native'
    $label = 'native-auto'
  }
}

Write-Output "runtime=$label"

if ($selectedRuntime -eq 'wsl') {
  $code = Invoke-WslGeneration -ResolvedJsonl $resolvedJsonl -ResolvedOutDir $resolvedOutDir
  if ($code -ne 0) { exit $code }
  Write-Output $resolvedOutDir
  exit 0
}

$nativeCode = Invoke-NativeGeneration -ResolvedJsonl $resolvedJsonl -ResolvedOutDir $resolvedOutDir
if ($nativeCode -eq 0) {
  Clear-StaleWslPreferenceOnNativeSuccess -ModelId $ModelId | Out-Null
  Write-Output $resolvedOutDir
  exit 0
}

if ($Runtime -eq 'native') {
  exit $nativeCode
}

Start-Sleep -Seconds $NativeStartupGraceSeconds
Write-Output 'runtime=wsl-fallback'
$wslCode = Invoke-WslGeneration -ResolvedJsonl $resolvedJsonl -ResolvedOutDir $resolvedOutDir
if ($wslCode -ne 0) { exit $wslCode }
Write-Output $resolvedOutDir
exit 0
