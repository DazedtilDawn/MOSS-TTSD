$ErrorActionPreference = 'Stop'

$script:RuntimeStatePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'state\runtime_preference.json'

function Initialize-RuntimeState {
  if (-not (Test-Path $script:RuntimeStatePath)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:RuntimeStatePath) | Out-Null
    '{"preferences":{}}' | Set-Content -Path $script:RuntimeStatePath -Encoding UTF8
  }
}

function Read-RuntimeState {
  Initialize-RuntimeState
  $state = @{ preferences = @{} }
  $raw = Get-Content -Path $script:RuntimeStatePath -Raw
  if ([string]::IsNullOrWhiteSpace($raw)) {
    return $state
  }
  $data = $raw | ConvertFrom-Json
  if ($null -eq $data) {
    return $state
  }
  if ($data.PSObject.Properties.Name -contains 'preferences' -and $null -ne $data.preferences) {
    foreach ($prop in $data.preferences.PSObject.Properties) {
      $value = $prop.Value
      $state.preferences[$prop.Name] = @{
        runtime = $value.runtime
        reason = $value.reason
        updated_at = $value.updated_at
      }
    }
  }
  return $state
}

function Write-RuntimeState {
  param([hashtable]$State)
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:RuntimeStatePath) | Out-Null
  $State | ConvertTo-Json -Depth 8 | Set-Content -Path $script:RuntimeStatePath -Encoding UTF8
}

function Get-RuntimePreference {
  param([Parameter(Mandatory=$true)][string]$ModelId)
  $state = Read-RuntimeState
  if ($state.preferences.ContainsKey($ModelId)) {
    return [pscustomobject]$state.preferences[$ModelId]
  }
  return $null
}

function Set-RuntimePreference {
  param(
    [Parameter(Mandatory=$true)][string]$ModelId,
    [Parameter(Mandatory=$true)][ValidateSet('native','wsl')][string]$Runtime,
    [string]$Reason = ''
  )
  $state = Read-RuntimeState
  $state.preferences[$ModelId] = @{
    runtime = $Runtime
    reason = $Reason
    updated_at = [DateTime]::UtcNow.ToString('o')
  }
  Write-RuntimeState -State $state
  return [pscustomobject]$state.preferences[$ModelId]
}

function Clear-StaleWslPreferenceOnNativeSuccess {
  param([Parameter(Mandatory=$true)][string]$ModelId)
  $state = Read-RuntimeState
  if ($state.preferences.ContainsKey($ModelId) -and $state.preferences[$ModelId].runtime -eq 'wsl') {
    $state.preferences.Remove($ModelId)
    Write-RuntimeState -State $state
    return $true
  }
  return $false
}
