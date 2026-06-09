param(
  [Parameter(Mandatory=$true)][string]$Jsonl,
  [string]$OutDir = "./outputs"
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$condaBat = Join-Path $env:USERPROFILE 'miniconda3\condabin\conda.bat'
if (-not (Test-Path $condaBat)) {
  throw "conda.bat not found at $condaBat"
}

$resolvedJsonl = (Resolve-Path $Jsonl).Path
if (-not (Test-Path $resolvedJsonl)) {
  throw "JSONL not found: $Jsonl"
}

if ([System.IO.Path]::IsPathRooted($OutDir)) {
  $resolvedOutDir = [System.IO.Path]::GetFullPath($OutDir)
} else {
  $resolvedOutDir = [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $OutDir))
}
New-Item -ItemType Directory -Force -Path $resolvedOutDir | Out-Null

$cmd = @(
  'call', ('"' + $condaBat + '"'), 'activate', 'moss_ttsd', '&&',
  'cd', '/d', ('"' + $repo + '"'), '&&',
  'python', '-m', 'moss_ttsd.generate', '--jsonl', ('"' + $resolvedJsonl + '"'), '--outdir', ('"' + $resolvedOutDir + '"')
)

cmd.exe /c ($cmd -join ' ')
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

Write-Output $resolvedOutDir
