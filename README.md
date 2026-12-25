# Simple-Remote-SSH

원격 PC 에서 `점검연결.exe` 를 켜 둔 동안만 점검 PC 가 그 PC 에 SSH 로 들어가는 역방향 터널 도구. 창을 닫으면 바로 끊김.

- 원격 PC 가 점검 PC 로 접속을 거는 방식 - 원격 PC 에 방화벽 허용 · 설치 · 서비스 등록 불필요
- 원격 PC 는 점검 PC 에 못 들어옴 - 터널 한 자리 (`127.0.0.1:2201`) 만 열 수 있음 (`tests/deny.sh` 로 확인)
- Windows 10 / 11 전용. OpenSSH 는 Microsoft Win32-OpenSSH 휴대판 동봉 (`vendor/OpenSSH-Win64`)

```
원격 PC                                         점검 PC
점검연결.exe ── ssh 접속 (2222) ───────────────▶ 받기 sshd (점검받기.exe 트레이)
  └ 원격 sshd 127.0.0.1:2299 ◀── 터널 ── 127.0.0.1:2201 ◀── ssh -p 2201 원격계정@127.0.0.1
```

## 구성

| 파일 | 어디서 | 하는 일 |
|---|---|---|
| `dist\점검연결.exe` | 원격 PC | exe 하나 (OpenSSH · 키 내장). 켜면 터널 연결, 닫으면 끊김 |
| `dist\점검받기.exe` | 점검 PC | 트레이 아이콘. 받기 sshd (`0.0.0.0:2222`) 켜고 끄기 |
| `tools/r.sh` | 점검 PC | 원격 명령 · 파일 주고받기 도우미 (Git Bash) |

## 처음 준비 (점검 PC 에서 한 번)

필요: Windows 10 / 11, .NET SDK (빌드용, `dotnet` 명령), Git Bash (`r.sh` · 시험용)

1. 키 · 받기 설정 만들기
   ```
   powershell -ExecutionPolicy Bypass -File tools\make_keys.ps1
   ```
   - `keys\` (점검 PC 비밀키) · `stage\remote\` (원격 PC 용 키) · `host\` (받기 sshd 설정) 생성
   - 이미 있으면 그대로 유지. `-Force` = 키 새로 만들기 (이전 `점검연결.exe` 는 더 이상 연결 안 됨)
2. exe 만들기
   ```
   powershell -ExecutionPolicy Bypass -File build.ps1
   ```
   - **점검 PC 에서 빌드 필수** - 빌드한 PC 이름 · 계정이 `점검연결.exe` 의 기본 접속 주소 · 계정으로 들어감
   - 트레이 (`점검받기.exe`) 가 켜져 있으면 덮어쓰기 실패 - [끄고 종료] 뒤 빌드
3. `dist\점검받기.exe` 실행
   - **처음 한 번 Windows 방화벽 허용 창에서 허용 필수** - 안 하면 원격 PC 가 접속 못 함
   - exe 는 `dist\` 에 그대로 둠 - 저장소의 `host\` 를 찾아 씀

## 쓰기

### 1. 점검 PC - 받기 켜기

`점검받기.exe` 를 켜면 받기 시작. 트레이 아이콘:

| 아이콘 | 상태 (마우스 올림 · 더블클릭) |
|---|---|
| 컬러 | 켜짐, 원격 대기 / 원격 PC 연결됨 (2201) |
| 회색 | 꺼짐 |

- 우클릭 메뉴: [켜기 · 끄기] · [로그 폴더 열기] · [끄고 종료]
- 더블클릭은 상태만 보여 줌 - 끄기는 메뉴에서만 (점검 중 실수로 끊김 방지)

### 2. 원격 PC - 점검연결 켜기

1. `점검연결.exe` 를 원격 PC 에 복사 (설치 없음, 아무 폴더)
2. 실행 → 관리자 권한 창 (UAC) 에서 [예]
3. "연결됨 - 점검 가능" (초록) 확인. 점검이 끝나면 [연결 끊고 닫기]

- 접속 주소 기본값 = 점검 PC 이름:2222. 바꾸려면 주소 칸에 입력 → [적용] (`%LOCALAPPDATA%\RemoteCheck\설정.txt` 에 저장, 다음 실행에도 유지)
- 끊기면 5 초 뒤 자동 재시도

### 3. 점검 PC - 원격 PC 에 들어가기

원격 계정은 연결 때 `host\run\remote.txt` 에 기록됨 (`hello <원격계정> <원격PC이름>`).

```
# 직접
ssh -i keys/claude_key -o UserKnownHostsFile=keys/known_hosts -p 2201 <원격계정>@127.0.0.1 "hostname"

# 도우미 (Git Bash) - local.env 에 RU=<원격계정> 한 줄 먼저
. tools/r.sh
R0 'hostname'                       # 원격 명령
PUT 보낼파일.txt C:/Temp/받을이름.txt   # 이 PC → 원격
GET C:/Temp/로그.txt 받은로그.txt      # 원격 → 이 PC
```

## 문제 해결

| 증상 | 원인 · 조치 |
|---|---|
| 원격 창이 "다시 시도 중" - `Could not resolve hostname` | 점검 PC 이름을 못 찾음. 같은 망 (서브넷) 인지 확인, 아니면 주소 칸에 점검 PC IP 입력 |
| "다시 시도 중" - `Connection timed out` · `Timeout, server not responding` | 네트워크 끊김 · 방화벽. 점검 PC 방화벽 허용 확인, 원격 PC 에서 `Test-NetConnection <점검PC> -Port 2222` |
| "다시 시도 중" - `Connection refused` | 점검 PC 받기가 꺼짐 - 트레이에서 켜기 |
| 연결됐다 끊겼다 반복 | 점검 PC 가 Wi-Fi 면 절전 · AP 전환으로 30 초 넘게 응답 없을 때 끊김. 유선 · DHCP 예약 (IP 고정) 후 IP 로 접속 |
| 트레이 [켜기] 실패 알림 | [로그 폴더 열기] → `sshd.log` 마지막 줄 확인 |

## 시험

```
bash tests/e2e.sh    # 이 PC 루프백으로 연결 · 명령 · scp · 강제 종료 · 재연결 10 건
bash tests/deny.sh   # 원격 PC 키로 점검 PC 에 명령 · 셸 · 다른 포트 · 파일 접근이 막히는지 14 건
```

- 둘 다 원격 PC 가 실제로 연결 중이면 시험 안 함 (시험이 받기를 껐다 켜서 실제 점검이 끊김)
- `e2e.sh` 는 `build.ps1 -NoElevate` (관리자 권한 없는 시험판 `bin\test\`) 먼저

## 개인정보 - 저장소에 안 넣음

| 값 | 어디에 | 비고 |
|---|---|---|
| 점검 PC 이름 · 계정 | 빌드 때 `$env:COMPUTERNAME` · `$env:USERNAME` → exe 안 | 파일로 안 남음 |
| 키 · 받기 설정 (`keys\` · `stage\` · `host\host_key` · `host\sshd_config` · `host\authorized_keys`) | `tools\make_keys.ps1` 이 만듦 | 저장소 경로 포함 |
| 원격 PC 계정 | `local.env` (직접 만듦, `RU=<원격계정>`) | `tools/r.sh` 가 읽음 |
| 로그 · 접속 기록 | `host\run\` | |

위 파일은 모두 `.gitignore` 에 있음 - **커밋 금지**. 특히 `keys\` · `stage\` 의 비밀키가 나가면 남이 터널 자리를 쓰거나 원격 PC 에 들어갈 수 있음 → `make_keys.ps1 -Force` 로 새로 만들고 exe 다시 배포.

## 참고

- 설계 = `docs/2026-11-24-design.md`
- OpenSSH 라이선스 = `vendor/OpenSSH-Win64/LICENSE.txt`
