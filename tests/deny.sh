#!/bin/bash
# 원격 PC 가 가진 것 (터널 키 · 원격 sshd 키) 으로 이 PC 받기 (2222) 에 들어와 할 수 있는 일이 터널 (2201) 뿐인지 시험 (Git Bash).
# 이 PC LAN 주소로 접속 = 원격 PC 와 같은 길. 실행: bash tests/deny.sh  (받기가 켜져 있어야 함, host/run/remote.txt 는 되돌림)
R="$(cd "$(dirname "$0")/.." && pwd)"; O="$R/vendor/OpenSSH-Win64"; S="$R/stage/remote"
fail=0; ok() { echo "PASS $1"; }; bad() { echo "FAIL $1"; fail=1; }
if [ "$(powershell -c "@(Get-NetTCPConnection -LocalPort 2222 -State Established -EA 0 | ? { \$_.RemoteAddress -notmatch '^127' }).Count" </dev/null | tr -d '\r')" != "0" ]; then
  echo "FAIL 원격 PC 가 연결 중 - 점검연결 창을 닫은 뒤 시험 (2201 시험이 실제 터널과 겹침)"; exit 2; fi
[ "$(powershell -c "@(Get-NetTCPConnection -LocalPort 2222 -State Listen -EA 0).Count" </dev/null | tr -d '\r')" != "0" ] || { echo "FAIL 받기 (2222) 꺼짐 - 트레이에서 켜기"; exit 2; }
IP="$(powershell -c "(Get-NetIPAddress -AddressFamily IPv4 | ? { \$_.IPAddress -notmatch '^(127|169\.254)\.' -and \$_.PrefixOrigin -ne 'WellKnown' } | select -First 1).IPAddress" </dev/null | tr -d '\r')"
RT="$R/host/run/remote.txt"; [ -f "$RT" ] && cp "$RT" "$RT.deny-bak"
trap '[ -f "$RT.deny-bak" ] && mv -f "$RT.deny-bak" "$RT"' EXIT
K="$(cygpath -m "$S/tun_key")"; KH="$(cygpath -m "$S/known_hosts")"
o() { echo -i "$K" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 -o UserKnownHostsFile="$KH" -o StrictHostKeyChecking=yes; }
s() { timeout 15 "$O/ssh.exe" $(o) -p 2222 "$USERNAME@$IP" "$@" </dev/null 2>&1; }
echo "이 PC $IP:2222 로 접속 (계정 $USERNAME)"

# 0 기준: 터널 키 자체는 받아들여짐 (아래 거부가 '키가 틀려서' 가 아님을 보임)
out="$(s hello deny-test 2>&1)"; grep -q "hello deny-test" "$RT" 2>/dev/null && ok "baseline: tunnel key accepted (forced command ran)" || bad "baseline: $out"

# 1 명령 실행 - 강제 명령 (record.ps1) 만 돌고 보낸 명령은 글자로만 기록
out="$(s whoami)"; echo "$out" | grep -qi "$USERNAME" && bad "command ran: $out" || ok "command not executed (whoami)"
P="$(cygpath -m "$TEMP")/deny_pwned.txt"; rm -f "$P"
s "\$(New-Item '$P'); cmd /c echo x > \"$P\"; & { New-Item '$P' }" >/dev/null
[ -f "$P" ] && bad "injection via command text created $P" || ok "no injection via command text"

# 2 셸 · 터미널
out="$(timeout 15 "$O/ssh.exe" $(o) -tt -p 2222 "$USERNAME@$IP" </dev/null 2>&1)"
echo "$out" | grep -qiE "Microsoft Windows|PS C:\\\\|C:\\\\Users" && bad "shell opened: $out" || ok "no interactive shell"

# 3 이 PC 의 다른 포트로 나가기 (-L / -W / -D = direct-tcpip)
out="$(timeout 15 "$O/ssh.exe" $(o) -W 127.0.0.1:2222 -p 2222 "$USERNAME@$IP" </dev/null 2>&1)"
echo "$out" | grep -q "SSH-2.0" && bad "-W reached 127.0.0.1:2222" || ok "-W / -L local forward refused ($(echo "$out" | tail -1 | tr -d '\r'))"
out="$(timeout 15 "$O/ssh.exe" $(o) -W 127.0.0.1:445 -p 2222 "$USERNAME@$IP" </dev/null 2>&1 | head -c 200)"
echo "$out" | grep -qi "prohibited\|open failed\|refused\|disabled" && ok "-W to 445 (file sharing) refused" || bad "-W 445: $out"

# 4 다른 포트 열기 (-R) - 2201 만, 0.0.0.0 안 됨
for spec in 127.0.0.1:2203:127.0.0.1:2299 0.0.0.0:2201:127.0.0.1:2299; do
  timeout 10 "$O/ssh.exe" $(o) -N -o ExitOnForwardFailure=yes -R "$spec" -p 2222 "$USERNAME@$IP" </dev/null >/dev/null 2>&1
  [ $? -eq 124 ] && bad "-R $spec allowed" || ok "-R $spec refused"
done
[ "$(powershell -c "@(Get-NetTCPConnection -LocalPort 2201,2203 -State Listen -EA 0 | ? { \$_.LocalAddress -ne '127.0.0.1' -or \$_.LocalPort -eq 2203 }).Count" </dev/null | tr -d '\r')" = "0" ] && ok "nothing listening on 0.0.0.0:2201 or 2203" || bad "stray listener"

# 5 파일 보내기 · 받기 (scp · sftp)
echo deny > "$TEMP/deny_up.txt"; U="$(cygpath -m "$TEMP")/deny_up_copy.txt"; rm -f "$U"
timeout 15 "$O/scp.exe" -q $(o) -P 2222 "$(cygpath -m "$TEMP/deny_up.txt")" "$USERNAME@$IP:$U" </dev/null >/dev/null 2>&1
[ -f "$U" ] && bad "scp upload wrote $U" || ok "scp upload refused"
D="$TEMP/deny_down.txt"; rm -f "$D"
timeout 15 "$O/scp.exe" -q $(o) -P 2222 "$USERNAME@$IP:$(cygpath -m "$R/host/sshd_config")" "$(cygpath -m "$D")" </dev/null >/dev/null 2>&1
[ -s "$D" ] && bad "scp download read sshd_config" || ok "scp download refused"
out="$(echo "ls" | timeout 15 "$O/sftp.exe" $(o) -P 2222 "$USERNAME@$IP" 2>&1)"
echo "$out" | grep -q "sftp>" && echo "$out" | grep -qv "Connection closed" && bad "sftp opened" || ok "sftp refused"

# 6 다른 인증 - 비밀번호 · 원격 sshd 키
out="$(timeout 15 "$O/ssh.exe" -o PubkeyAuthentication=no -o BatchMode=yes -o UserKnownHostsFile="$KH" -p 2222 "$USERNAME@$IP" exit </dev/null 2>&1)"
echo "$out" | grep -q "Permission denied (publickey)" && ok "password login not offered" || bad "password: $out"
out="$(timeout 15 "$O/ssh.exe" -i "$(cygpath -m "$S/remote_host_key")" -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile="$KH" -p 2222 "$USERNAME@$IP" exit </dev/null 2>&1)"
echo "$out" | grep -q "Permission denied" && ok "remote host key cannot log in" || bad "remote_host_key: $out"

rm -f "$TEMP/deny_up.txt" "$D" "$P"
[ $fail = 0 ] && echo "ALL PASS" || echo "SOME FAIL"; exit $fail
