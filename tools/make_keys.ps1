# 키 한 번 만들기 + 이 PC sshd 설정 + 원격 묶음 키 (stage\remote). 이미 있으면 그대로 (-Force = 새로)
param([switch]$Force)
$ErrorActionPreference = "Stop"
$R = Split-Path -Parent $PSScriptRoot
$O = "$R\vendor\OpenSSH-Win64"
$K = "$R\keys"; $H = "$R\host"; $S = "$R\stage\remote"
New-Item -ItemType Directory -Force $K, $H, "$H\run", $S | Out-Null

function New-Key([string]$f) {
    if ((Test-Path $f) -and -not $Force) { return }
    Remove-Item -Force -ErrorAction SilentlyContinue $f, "$f.pub"
    & "$O\ssh-keygen.exe" -q -t ed25519 -N '""' -C (Split-Path -Leaf $f) -f $f   # '""' = 빈 암호 (PS 5.1 은 빈 인자를 버림)
    if ($LASTEXITCODE) { throw "ssh-keygen 실패: $f" }
}
function Pub([string]$f) { ((Get-Content "$f.pub" -Raw).Trim() -split ' ')[0..1] -join ' ' }
function Write-Ascii([string]$f, [string]$t) { [IO.File]::WriteAllText($f, $t + "`n", (New-Object Text.UTF8Encoding $false)) }

New-Key "$K\claude_key"          # Claude → 원격 sshd (이 PC 밖으로 안 나감)
New-Key "$H\host_key"            # 이 PC sshd 신분
New-Key "$S\tun_key"             # 원격 → 이 PC 터널 (터널 2201 만)
New-Key "$S\remote_host_key"     # 원격 sshd 신분 (고정 - Claude 가 확인)

$hw = $H -replace '\\', '/'
$rec = "powershell -NoProfile -ExecutionPolicy Bypass -File $hw/record.ps1 $hw/run/remote.txt"
Write-Ascii "$H\authorized_keys" ("restrict,port-forwarding,permitlisten=""127.0.0.1:2201"",command=""$rec"" " + (Pub "$S\tun_key"))
Write-Ascii "$H\sshd_config" @"
Port 2222
ListenAddress 0.0.0.0
HostKey $hw/host_key
AuthorizedKeysFile $hw/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
StrictModes no
AllowTcpForwarding remote
GatewayPorts no
PidFile $hw/run/sshd.pid
"@
Write-Ascii "$S\authorized_keys" (Pub "$K\claude_key")
Write-Ascii "$S\known_hosts" ("* " + (Pub "$H\host_key"))                 # 이 PC 주소가 바뀌어도 키로 확인
Write-Ascii "$K\known_hosts" ("[127.0.0.1]:2201 " + (Pub "$S\remote_host_key"))
Write-Host "keys ok: $K, $H, $S"
