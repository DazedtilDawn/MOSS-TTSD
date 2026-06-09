param(
  [string]$Repo = 'C:\Users\apkos\ai\MOSS-TTSD',
  [string]$ModelId = 'OpenMOSS-Team/MOSS-TTSD-v1.0'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$stateScript = Join-Path $Repo 'tools\moss_ttsd_runtime_state.ps1'
$wrapper = Join-Path $Repo 'tools\moss_ttsd_generate_auto.ps1'
$jsonl = Join-Path $Repo 'examples\examples.jsonl'
$out = Join-Path $Repo 'outputs\auto_wsl_selftest'
$normalized = Join-Path $out '.wsl_input.normalized.jsonl'
$outputJsonl = Join-Path $out 'output.jsonl'
$runtimeDoc = Join-Path $Repo 'docs\runtime-decision.md'
$patchesDoc = Join-Path $Repo 'wsl_models_safe\PATCHES.md'
$runbookDoc = Join-Path $Repo 'docs\runbooks\wsl_bringup.md'

foreach ($path in @($stateScript, $wrapper, $jsonl, $runtimeDoc, $patchesDoc, $runbookDoc)) {
  if (-not (Test-Path $path)) {
    throw "Required artifact missing: $path"
  }
}

. $stateScript
Set-RuntimePreference -ModelId $ModelId -Runtime 'wsl' -Reason 'operator_selftest_regression' | Out-Null

Set-Location $Repo
Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue

$wrapperCmd = '-NoProfile -ExecutionPolicy Bypass -File ' + ('"' + $wrapper + '"') + ' -Jsonl ' + ('"' + $jsonl + '"') + ' -OutDir ' + ('"' + $out + '"') + ' -Runtime auto'
$stdoutPath = Join-Path $out 'selftest_wrapper.stdout.log'
$stderrPath = Join-Path $out 'selftest_wrapper.stderr.log'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $wrapperCmd -NoNewWindow -Wait -PassThru -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
$code = $proc.ExitCode
$stdoutText = if (Test-Path $stdoutPath) { Get-Content -Path $stdoutPath -Raw } else { '' }
$stderrText = if (Test-Path $stderrPath) { Get-Content -Path $stderrPath -Raw } else { '' }
$wrapperText = ($stdoutText + [Environment]::NewLine + $stderrText).Trim()
Write-Output $wrapperText
if ($code -ne 0) {
  throw "Selftest failed: auto wrapper exited with code $code"
}
if ($wrapperText -notmatch 'runtime=wsl-learned') {
  throw 'Selftest failed: wrapper did not report runtime=wsl-learned'
}

$wavFiles = @(Get-ChildItem -Path $out -Filter '*.wav' -File -ErrorAction SilentlyContinue)
if ($wavFiles.Count -lt 1) {
  throw "Selftest failed: no WAV files found in $out"
}
$emptyWavs = @($wavFiles | Where-Object { $_.Length -le 0 })
if ($emptyWavs.Count -gt 0) {
  throw "Selftest failed: empty WAV files found: $($emptyWavs.Name -join ', ')"
}
if (-not (Test-Path $outputJsonl)) {
  throw "Selftest failed: output.jsonl missing at $outputJsonl"
}
$outputJsonlBytes = (Get-Item $outputJsonl).Length
if ($outputJsonlBytes -le 0) {
  throw "Selftest failed: output.jsonl is empty at $outputJsonl"
}
if (-not (Test-Path $normalized)) {
  throw "Selftest failed: normalized JSONL missing at $normalized"
}
$normalizedBytes = (Get-Item $normalized).Length
if ($normalizedBytes -le 0) {
  throw "Selftest failed: normalized JSONL is empty at $normalized"
}
$normalizedRaw = Get-Content -Path $normalized -Raw
if ($normalizedRaw -match '[A-Za-z]:[\\/]') {
  throw 'Selftest failed: normalized JSONL still contains a Windows drive path'
}
if ($normalizedRaw -notmatch '/mnt/[a-z]/') {
  throw 'Selftest failed: normalized JSONL does not contain any /mnt/<drive>/ path'
}

$runtimeText = Get-Content -Path $runtimeDoc -Raw
if ($runtimeText -notmatch 'WSL is the preferred generation runtime') {
  throw 'Selftest failed: runtime-decision.md missing runtime invariant'
}
if ($runtimeText -notmatch 'runtime=wsl-learned') {
  throw 'Selftest failed: runtime-decision.md missing wrapper invariant'
}
$patchesText = Get-Content -Path $patchesDoc -Raw
if ($patchesText -notmatch 'chat_template.jinja') {
  throw 'Selftest failed: PATCHES.md missing chat_template.jinja invariant'
}
if ($patchesText -notmatch '/mnt/<drive>/') {
  throw 'Selftest failed: PATCHES.md missing JSONL normalization invariant'
}
$runbookText = Get-Content -Path $runbookDoc -Raw
if ($runbookText -notmatch 'runtime=wsl-learned') {
  throw 'Selftest failed: wsl_bringup.md missing learned-runtime invariant'
}
if ($runbookText -notmatch 'inference.py') {
  throw 'Selftest failed: wsl_bringup.md missing inference.py invariant'
}

$wavBytes = ($wavFiles | Measure-Object -Property Length -Sum).Sum
Write-Host "REGRESSION_OK runtime=wsl-learned wav_count=$($wavFiles.Count) wav_bytes=$wavBytes output_jsonl_bytes=$outputJsonlBytes normalized_jsonl_bytes=$normalizedBytes outdir=$out"
