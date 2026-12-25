#!/bin/bash
# 이 PC 루프백으로 원격 묶음 시험 (Git Bash). host/start.ps1 · stop.ps1 · dist/remote 를 씀. 실행: bash tests/e2e.sh
R="$(cd "$(dirname "$0")/.." && pwd)"; O="$R/vendor/OpenSSH-Win64"
T="$(cygpath -u "$TEMP")/점검 도구 시험"; ST="$(cygpath -u "$TEMP")/RemoteCheck/status.txt"
fail=0; ok() { echo "PASS $1"; }; bad() { echo "FAIL $1"; fail=1; }
# 실제 원격 PC 가 붙어 있으면 시험 금지 - 시험이 이 PC 받기 (2222) 를 껐다 켜고 2201 을 써서 실제 점검 세션을 끊음 (2026-11-24 사고)
if [ "$(powershell -c "@(Get-NetTCPConnection -LocalPort 2222 -State Established -EA 0 | ? { \$_.RemoteAddress -notmatch '^127' }).Count" </dev/null | tr -d '\r')" != "0" ]; then
  echo "FAIL 원격 PC 가 연결 중 - 점검연결 창을 닫은 뒤 시험"; exit 2; fi
kill_tool() { powershell -c "Get-Process 점검연결 -ErrorAction SilentlyContinue | Stop-Process -Force"; sleep 1; }
left() { powershell -c "(Get-CimInstance Win32_Process | ? { \$_.Name -match '^(sshd|sshd-session|ssh)\.exe$' -and \$_.ExecutablePath -like '*RemoteCheck\bin*' }).Count"; }
me() { timeout 15 "$O/ssh.exe" -i "$R/keys/claude_key" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
       -o UserKnownHostsFile="$(cygpath -m "$R/keys/known_hosts")" -p 2201 "$USERNAME@127.0.0.1" "$@"; }
wait_status() { for i in $(seq 1 ${2:-15}); do grep -q "$1" "$ST" 2>/dev/null && return 0; sleep 1; done; return 1; }
start_tool() { rm -f "$ST"; (cd "$T" && ./점검연결.exe &); }

# exe 하나 (관리자 권한 없는 시험판 bin/test - UAC 를 누를 사람이 없음). 설정 = %LOCALAPPDATA%/RemoteCheck/설정.txt - 끝나면 되돌림
H="$(cygpath -u "$LOCALAPPDATA")/RemoteCheck"; mkdir -p "$H"; [ -f "$H/설정.txt" ] && cp "$H/설정.txt" "$H/설정.txt.e2e-bak"
trap '[ -f "$H/설정.txt.e2e-bak" ] && mv -f "$H/설정.txt.e2e-bak" "$H/설정.txt" || rm -f "$H/설정.txt"' EXIT
kill_tool; rm -rf "$T"; mkdir -p "$T"; cp "$R/bin/test/RemoteCheck.exe" "$T/점검연결.exe"; printf 'address=127.0.0.1:2222\r\n' > "$H/설정.txt"
powershell -ExecutionPolicy Bypass -File "$R/host/start.ps1" >/dev/null

# 1 한글 · 빈칸 경로 + 넓은 키 권한 → 연결 · 명령 · 파일 받기
start_tool
if wait_status "연결됨"; then ok "connect (korean path, wide key acl)"; else bad "connect: $(cat "$ST")"; fi
[ "$(me "echo hi" | tr -d '\r')" = "hi" ] && ok "command via tunnel" || bad "command via tunnel"
# 검은 창 (사용자 2026-11-24): 명령 중 cmd · 콘솔 창이 화면에 안 떠야 함
WL="$TEMP/rc_windows.log"; rm -f "$WL"
powershell -c "\$e=(Get-Date).AddSeconds(5); while((Get-Date) -lt \$e){ Get-Process WindowsTerminal,OpenConsole,conhost,cmd,powershell -EA 0 | ? { \$_.MainWindowHandle -ne 0 -and \$_.MainWindowTitle -match 'cmd[.]exe|powershell|^ping' } | % { \$_.MainWindowTitle }; Start-Sleep -Milliseconds 100 }" > "$WL" 2>&1 < /dev/null &
sleep 0.5; me "ping -n 3 127.0.0.1 >nul" >/dev/null; wait
[ ! -s "$WL" ] && ok "no console window during command" || bad "console windows: $(sort -u "$WL" | head -3)"
echo probe > "$TEMP/rc_probe.txt"
timeout 15 "$O/scp.exe" -i "$R/keys/claude_key" -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile="$(cygpath -m "$R/keys/known_hosts")" \
  -P 2201 "$(cygpath -m "$TEMP/rc_probe.txt")" "$USERNAME@127.0.0.1:$(cygpath -m "$TEMP")/rc_probe_copy.txt" && \
  [ -f "$TEMP/rc_probe_copy.txt" ] && ok "scp" || bad "scp"

# 2 작업 관리자 식 강제 종료 → 자식 없음 · 2201 닫힘
kill_tool; sleep 2
[ "$(left | tr -d '\r')" = "0" ] && ok "kill leaves no ssh/sshd" || bad "kill leaves $(left) processes"
me "echo x" >/dev/null 2>&1 && bad "2201 still open after kill" || ok "2201 closed after kill"

# 3 이 PC 받기가 꺼져 있음 → 다시 시도, 켜면 연결됨 (풀어 둔 키 권한을 넓혀 둠 - 다시 켤 때 고쳐야 함)
MSYS_NO_PATHCONV=1 icacls "$(cygpath -w "$H/bin/tun_key")" /grant "Everyone:R" >/dev/null
powershell -ExecutionPolicy Bypass -File "$R/host/stop.ps1" >/dev/null
start_tool
wait_status "다시 시도" && ok "retry while host down" || bad "retry: $(cat "$ST")"
powershell -ExecutionPolicy Bypass -File "$R/host/start.ps1" >/dev/null
wait_status "연결됨" 20 && ok "reconnect after host up" || bad "reconnect: $(cat "$ST")"
kill_tool

# 4 2299 사용 중 → 시작 못 함
powershell -c "\$l=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,2299); \$l.Start(); Start-Sleep 12; \$l.Stop()" &
sleep 5; start_tool
wait_status "사용 중" && ok "port 2299 busy message" || bad "busy: $(cat "$ST")"
kill_tool; wait
[ "$(left | tr -d '\r')" = "0" ] && ok "nothing left at end" || bad "left $(left)"
exit $fail
