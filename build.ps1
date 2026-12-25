# 원격 PC 에 줄 exe 하나 = dist\점검연결.exe (OpenSSH · 키 · 아이콘 포함, 실행하면 관리자 권한).
# -NoElevate = 관리자 권한 없는 판 (bin\test\RemoteCheck.exe - 이 PC e2e 용, UAC 창을 누를 사람이 없음). 키 = tools\make_keys.ps1 먼저
param([switch]$NoElevate)
$ErrorActionPreference = "Stop"
$R = $PSScriptRoot
if (-not (Test-Path "$R\stage\remote\tun_key")) { throw "키 없음 - tools\make_keys.ps1 먼저" }
$out = if ($NoElevate) { "$R\bin\test" } else { "$R\bin\out" }
dotnet build "$R\src\RemoteCheck\RemoteCheck.csproj" -c Release -nologo -v q -o $out -p:Elevate=$(-not $NoElevate) -p:DefaultHost=$env:COMPUTERNAME -p:HostUser=$env:USERNAME --no-incremental
if ($LASTEXITCODE) { throw "빌드 실패" }
if ($NoElevate) { Write-Host "built $out\RemoteCheck.exe"; exit 0 }
New-Item -ItemType Directory -Force "$R\dist" | Out-Null
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "$R\dist\remote", "$R\dist\점검연결.zip"
Copy-Item "$out\RemoteCheck.exe" "$R\dist\점검연결.exe" -Force
Write-Host "built $R\dist\점검연결.exe ($([math]::Round((Get-Item "$R\dist\점검연결.exe").Length / 1MB, 1)) MB)"
# 이 PC 트레이 (받기 sshd 켜고 끄기) = dist\점검받기.exe - 저장소 안에서 실행 (host\ 를 찾음)
dotnet build "$R\src\HostTray\HostTray.csproj" -c Release -nologo -v q -o "$R\bin\host" --no-incremental
if ($LASTEXITCODE) { throw "트레이 빌드 실패" }
Copy-Item "$R\bin\host\HostTray.exe" "$R\dist\점검받기.exe" -Force
Write-Host "built $R\dist\점검받기.exe"
