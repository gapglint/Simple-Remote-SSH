# Claude 쪽 도우미: source 해서 씀. R0 <명령> = 원격 실행, PUT <로컬> <원격경로> = 파일 보내기, GET <원격> <로컬>
# 원격 PC 계정 RU = local.env (커밋 안 함, README 참고)
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$S/local.env" ] && . "$S/local.env"
_o() { echo -i "$S/keys/claude_key" -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile="$(cygpath -m "$S/keys/known_hosts")"; }
R0() { timeout ${T:-90} "$S/vendor/OpenSSH-Win64/ssh.exe" $(_o) -p 2201 ${RU:?local.env 에 RU=원격계정 필요}@127.0.0.1 "$@" </dev/null 2>&1; }
PUT() { "$S/vendor/OpenSSH-Win64/scp.exe" -q $(_o) -P 2201 "$(cygpath -m "$1")" "${RU:?local.env 에 RU=원격계정 필요}@127.0.0.1:$2"; }
GET() { "$S/vendor/OpenSSH-Win64/scp.exe" -q $(_o) -P 2201 "${RU:?local.env 에 RU=원격계정 필요}@127.0.0.1:$1" "$(cygpath -m "$2")"; }
