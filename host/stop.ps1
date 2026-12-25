# 이 PC 받기 끝 - 이 폴더 설정으로 뜬 sshd 와 그 세션만
$cfg = "$PSScriptRoot\sshd_config"
Get-CimInstance Win32_Process -Filter "Name like 'sshd%'" | Where-Object { $_.CommandLine -like "*$cfg*" -or $_.ExecutablePath -like "*Simple-Remote-SSH*" } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop } catch {} }
Remove-Item -ErrorAction SilentlyContinue "$PSScriptRoot\run\sshd.pid"
Write-Host "stopped"
