# Simple-Remote-SSH Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (사용자: 직접 실행). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 원격 PC 에서 `점검연결.exe` 를 켜는 동안만 이 PC 의 Claude 가 역방향 SSH 터널로 그 PC 에 명령 · 파일 접근.

**Architecture:** 원격 PC = 관리자 아닌 sshd (127.0.0.1:2299) + `ssh.exe -N -R 127.0.0.1:2201:127.0.0.1:2299` 를 WinForms 창이 Job 객체 안에서 띄움. 이 PC = sshd 0.0.0.0:2222 (터널 키는 강제 명령 + permitlisten 2201 만). 키는 `tools/make_keys.ps1` 이 한 번 만들고 묶음을 채움.

**Tech Stack:** Win32-OpenSSH 10.4.0.0p1 (`vendor/OpenSSH-Win64`), C# 7.3 · .NET Framework 4.8 WinForms (dotnet SDK 빌드), PowerShell 5.1.

**Spec:** `docs/2026-11-24-design.md`

## Global Constraints
- 원격 PC 에서 관리자 권한 · 서비스 등록 · 방화벽 창 없음 (원격 sshd 는 127.0.0.1 만)
- 이 PC 주소 기본 `<이 PC IP>:2222`, 원격 sshd `127.0.0.1:2299`, 터널 자리 이 PC `127.0.0.1:2201`
- 터널 키 = `restrict,port-forwarding,permitlisten="127.0.0.1:2201",command="..."` (명령 · 다른 포트 불가)
- Claude 비밀키 (`keys/claude_key`) 는 이 PC 밖으로 안 나감 - `dist/remote` 에 비밀키는 `tun_key` · `remote_host_key` 만
- 화면 글 한국어, 창 닫기 = 연결 끊김 (자식 프로세스 모두 꺼짐)
- 커밋은 로컬만

## Review Focus
- 이 PC sshd 가 꺼져 있거나 닿지 않음 → 창이 멈추지 않고 '다시 시도 중 (이유)' 로 5 s 마다 재시도 (Task 3 e2e: host 끈 채 시작 → 켠 뒤 연결됨)
- 작업 관리자로 창 프로세스를 죽임 → sshd · ssh 가 남지 않음 (Task 3 e2e: Stop-Process 뒤 2201 닫힘 · 프로세스 0)
- USB 로 복사해 키 파일 권한이 넓음 → 시작 때 icacls 로 고쳐 ssh 가 거부 안 함 (Task 2: 권한 넓힌 사본으로 e2e)
- 원격 PC 2299 가 이미 쓰임 → '127.0.0.1:2299 사용 중' 글로 멈춤 (Task 3 e2e: 포트 점유 후 시작)
- 묶음 경로에 한글 · 빈칸 (`D:\LSM\점검 도구\`) → 설정 · 인자 따옴표 (Task 3 e2e 를 한글 · 빈칸 경로에서)

---

### Task 1: 키 · 이 PC sshd

**Files:**
- Create: `tools/make_keys.ps1`, `host/start.ps1`, `host/stop.ps1`, `host/record.ps1`

**Interfaces:**
- Produces: `keys/claude_key` (+.pub), `keys/known_hosts` (원격 sshd 신분, `[127.0.0.1]:2201`), `host/host_key`, `host/authorized_keys`, `host/sshd_config`, `stage/remote/{tun_key, remote_host_key, authorized_keys, known_hosts}` (known_hosts = 이 PC 신분 `*` 패턴 - 주소가 바뀌어도 키로 확인)
- `host/record.ps1`: `$env:SSH_ORIGINAL_COMMAND` (예 `hello <계정> <PC이름>`) 를 `host/run/remote.txt` 에 시각과 함께 쓰고 끝없이 대기
- `make_keys.ps1` 는 이미 있으면 덮어쓰지 않음 (`-Force` 때만)

- [ ] Step 1: `make_keys.ps1` 실행 → 위 파일 모두 생김, `host/authorized_keys` 한 줄이 `restrict,port-forwarding,permitlisten="127.0.0.1:2201"` 로 시작
- [ ] Step 2: `host/start.ps1` (sshd -D, 로그 `host/run/sshd.log`, 이미 떠 있으면 그대로) · `stop.ps1`
- [ ] Step 3: 확인 - 터널 키로 `whoami` = 실행 안 됨 (record 만), `-R 127.0.0.1:2333` = 거부
- [ ] Step 4: 커밋

### Task 2: 점검연결.exe

**Files:**
- Create: `src/RemoteCheck/RemoteCheck.csproj` (net48, WinExe, AssemblyName `점검연결`), `src/RemoteCheck/Program.cs`, `src/RemoteCheck/Job.cs`, `build.ps1`

**Interfaces:**
- Consumes: Task 1 `stage/remote/*`
- Produces: `dist/remote/` = `점검연결.exe` + OpenSSH 파일 (sshd · sshd-session · sshd-auth · ssh · libcrypto.dll · sftp-server · scp) + 키 + `설정.txt` (`host=<이 PC IP>`, `port=2222`, `user=<이 PC 계정>`) + `사용법.txt`
- 창: 상태 글 (연결 중 / 연결됨 - 이 PC 에서 점검 가능 / 다시 시도 중: 이유), 주소 칸 + [적용] (설정.txt 저장 · 재연결), [연결 끊고 닫기]. 크기 약 420×200, 맨 위 고정 아님
- 시작: 키 icacls (`/inheritance:r /grant:r "<사용자>:F"`) → sshd_config 를 `%TEMP%\RemoteCheck\` 에 생성 (경로 = exe 폴더 절대경로, 따옴표) → sshd 시작 → 2299 를 1 s 안에 못 열면 '127.0.0.1:2299 사용 중' → 터널 `ssh -N -R ... -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=2 -o StrictHostKeyChecking=yes -o UserKnownHostsFile=<known_hosts> <user>@<host> -p <port> "hello %USERNAME% %COMPUTERNAME%"` (`-N` 대신 강제 명령이 대기, 명령 글이 이름 알림)
- '연결됨' 판단 = 터널 ssh 가 3 s 살아 있음 (ExitOnForwardFailure 로 실패면 바로 끝남), 끝나면 stderr 마지막 줄을 이유로 5 s 뒤 재시도
- Job 객체 `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` 에 sshd · ssh 넣음, 창은 콘솔 없이 (`CreateNoWindow`)

- [ ] Step 1: `build.ps1` = dotnet build Release → `dist/remote` 채움
- [ ] Step 2: 이 PC 루프백 e2e (설정.txt `host=127.0.0.1`): `host/start.ps1` → exe 실행 → `ssh -i keys/claude_key -o UserKnownHostsFile=keys/known_hosts -p 2201 <원격계정>@127.0.0.1 "echo ok"` = ok, `host/run/remote.txt` 에 이름
- [ ] Step 3: 키 파일 권한을 Everyone 읽기로 넓힌 사본 폴더에서 같은 e2e 통과
- [ ] Step 4: 커밋

### Task 3: 실패 경우 e2e (`tests/e2e.ps1`)

- [ ] Step 1: `tests/e2e.ps1` - 묶음을 `%TEMP%\점검 도구 시험\` 로 복사해 Review Focus 5 개를 차례로 (창 상태는 exe 가 `%TEMP%\RemoteCheck\status.txt` 에도 써서 시험이 읽음), 결과 PASS/FAIL 줄
- [ ] Step 2: 모두 PASS, 끝나면 남은 sshd · ssh 0 (Simple-Remote-SSH · 시험 폴더 경로 프로세스)
- [ ] Step 3: `dist/remote` 를 zip (`dist/점검연결.zip`) · 커밋
