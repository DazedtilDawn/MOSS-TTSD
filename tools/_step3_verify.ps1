. "C:\Users\apkos\ai\MOSS-TTSD\tools\moss_ttsd_runtime_state.ps1"
Set-RuntimePreference -ModelId "OpenMOSS-Team/MOSS-TTSD-v1.0" -Runtime "wsl" -Reason "wsl_green_transformers_5_0_plus_chat_template" | Out-Null
Set-Location "C:\Users\apkos\ai\MOSS-TTSD"
Remove-Item -Recurse -Force ".\outputs\auto_wsl" -ErrorAction SilentlyContinue
powershell -ExecutionPolicy Bypass -File ".\tools\moss_ttsd_generate_auto.ps1" -Jsonl ".\examples\examples.jsonl" -OutDir ".\outputs\auto_wsl" -Runtime auto
