# 이 PC 에서 터널 받기 (0.0.0.0:2222). 이미 떠 있으면 그대로. 처음 한 번 Windows 방화벽 허용 필요
$ErrorActionPreference = "Stop"
$R = Split-Path -Parent $PSScriptRoot
$pidf = "$PSScriptRoot\run\sshd.pid"
if ((Test-Path $pidf) -and (Get-Process -Id ([int](Get-Content $pidf)) -ErrorAction SilentlyContinue)) { Write-Host "already running"; exit 0 }
New-Item -ItemType Directory -Force "$PSScriptRoot\run" | Out-Null
$env:SSH_TEST_ENVIRONMENT = "1"   # 터널 이름 기록 명령 (cmd · powershell) 을 창 없이 - src/RemoteCheck/Program.cs Launch 참고
$p = Start-Process -FilePath "$R\vendor\OpenSSH-Win64\sshd.exe" -ArgumentList @("-D", "-f", "`"$PSScriptRoot\sshd_config`"", "-E", "`"$PSScriptRoot\run\sshd.log`"") `
    -WindowStyle Hidden -PassThru
Start-Sleep -Milliseconds 800
if ($p.HasExited) { Get-Content "$PSScriptRoot\run\sshd.log" -Tail 5; throw "sshd 시작 실패" }
Set-Content $pidf $p.Id
Write-Host "sshd 2222 pid $($p.Id)"
