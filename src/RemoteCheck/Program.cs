using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Windows.Forms;

// 점검 연결: 켜 있는 동안만 이 PC 의 sshd (127.0.0.1:2299) 를 점검 PC 로 역방향 터널 (점검 PC 127.0.0.1:2201).
static class Program
{
    const int LocalPort = 2299, TunnelPort = 2201;
    // exe 하나 (사용자 2026-11-24): OpenSSH · 키는 exe 안 리소스 → 여기에 풀어 씀. 설정도 여기 (exe 옆에 파일을 안 만듦)
    static readonly string Home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "RemoteCheck");
    static readonly string Dir = Path.Combine(Home, "bin");
    static readonly string Work = Path.Combine(Path.GetTempPath(), "RemoteCheck");
    static readonly string Settings = Path.Combine(Home, "설정.txt");
    static readonly string User = Environment.UserName, Pc = Environment.MachineName;

    static Form form; static Label status, detail; static TextBox addr;
    static volatile bool closing; static volatile int generation;
    static Process sshd;

    [STAThread]
    static void Main()
    {
        Job.KillChildrenWithMe();
        Directory.CreateDirectory(Work);
        Application.EnableVisualStyles();
        form = new Form { Text = "점검 연결", ClientSize = new Size(440, 190), FormBorderStyle = FormBorderStyle.FixedDialog,
                          MaximizeBox = false, StartPosition = FormStartPosition.CenterScreen, Font = new Font("맑은 고딕", 10f),
                          Icon = new Icon(typeof(Program).Assembly.GetManifestResourceStream("icon.ico")) };
        status = new Label { Location = new Point(16, 14), Size = new Size(408, 30), Font = new Font("맑은 고딕", 13f, FontStyle.Bold) };
        detail = new Label { Location = new Point(16, 48), Size = new Size(408, 42), ForeColor = Color.DimGray };
        var lab = new Label { Text = "점검 PC 주소", Location = new Point(16, 100), AutoSize = true };
        addr = new TextBox { Location = new Point(112, 97), Width = 200, Text = ReadAddress() };
        var apply = new Button { Text = "적용", Location = new Point(320, 95), Width = 104 };
        var quit = new Button { Text = "연결 끊고 닫기", Location = new Point(16, 140), Size = new Size(408, 34) };
        apply.Click += (s, e) => { Directory.CreateDirectory(Home); File.WriteAllText(Settings, "address=" + addr.Text.Trim() + "\r\n", new UTF8Encoding(false)); Restart(); };
        quit.Click += (s, e) => form.Close();
        form.FormClosing += (s, e) => { closing = true; Kill(sshd); };
        form.Controls.AddRange(new Control[] { status, detail, lab, addr, apply, quit });
        form.Shown += (s, e) => new Thread(Start) { IsBackground = true }.Start();
        Application.Run(form);
    }

    static string ReadAddress()
    {
        if (File.Exists(Settings))
            foreach (var line in File.ReadAllLines(Settings))
                if (line.StartsWith("address=")) return line.Substring(8).Trim();
        return (Meta("DefaultHost") ?? "127.0.0.1") + ":2222";
    }

    /// <summary>빌드한 PC (점검 PC) 의 이름 · 계정 - build.ps1 이 -p:DefaultHost · HostUser 로 넣음 (저장소에 개인정보를 안 남김)</summary>
    static string Meta(string key)
    {
        foreach (System.Reflection.AssemblyMetadataAttribute m in typeof(Program).Assembly.GetCustomAttributes(typeof(System.Reflection.AssemblyMetadataAttribute), false))
            if (m.Key == key) return m.Value;
        return null;
    }

    static void Show(string head, string sub, Color c)
    {
        try { File.WriteAllText(Path.Combine(Work, "status.txt"), head + "\n" + sub + "\n", Encoding.UTF8); } catch { }
        if (closing) return;
        try { form.BeginInvoke((Action)(() => { status.Text = head; status.ForeColor = c; detail.Text = sub; })); } catch { }
    }

    static void Start()
    {
        try
        {
            if (PortOpen(LocalPort)) { Show("시작 못 함", "127.0.0.1:" + LocalPort + " 사용 중 - 이 창을 이미 켰거나 다른 프로그램이 씀", Color.OrangeRed); return; }
            Extract();
            foreach (var k in new[] { "tun_key", "remote_host_key" })   // 복사한 키는 권한이 넓어 ssh · sshd 가 거부 → 지금 사용자만 (다른 항목 모두 지움)
            {
                var me = System.Security.Principal.WindowsIdentity.GetCurrent().User;
                var acl = new System.Security.AccessControl.FileSecurity();
                acl.SetAccessRuleProtection(true, false);
                acl.SetOwner(me);
                acl.AddAccessRule(new System.Security.AccessControl.FileSystemAccessRule(me, System.Security.AccessControl.FileSystemRights.FullControl,
                                                                                        System.Security.AccessControl.AccessControlType.Allow));
                File.SetAccessControl(Path.Combine(Dir, k), acl);
            }
            File.Delete(Path.Combine(Work, "sshd.log"));
            sshd = Launch("sshd.exe", "-D -f " + Q(WriteSshdConfig()) + " -E " + Q(Path.Combine(Work, "sshd.log")), Path.Combine(Work, "sshd.err"));
            for (int i = 0; i < 20 && !PortOpen(LocalPort); i++) Thread.Sleep(100);
            if (!PortOpen(LocalPort)) { Show("시작 못 함", "sshd 가 안 뜸 - " + LastLine(Path.Combine(Work, "sshd.log")), Color.OrangeRed); return; }
        }
        catch (Exception ex) { Show("시작 못 함", ex.Message, Color.OrangeRed); return; }
        Restart();
    }

    /// <summary>exe 안 payload/* 를 Dir 에 - 내용이 같으면 그대로 (다른 판의 키 · 파일이면 덮어씀)</summary>
    static void Extract()
    {
        Directory.CreateDirectory(Dir);
        var asm = typeof(Program).Assembly;
        foreach (var name in asm.GetManifestResourceNames())
        {
            if (!name.StartsWith("payload/")) continue;
            byte[] data;
            using (var s = asm.GetManifestResourceStream(name)) using (var m = new MemoryStream()) { s.CopyTo(m); data = m.ToArray(); }
            string f = Path.Combine(Dir, name.Substring(8));
            if (File.Exists(f) && Same(File.ReadAllBytes(f), data)) continue;
            if (File.Exists(f)) File.SetAttributes(f, FileAttributes.Normal);
            File.WriteAllBytes(f, data);
        }
    }

    static bool Same(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }

    static void Restart()
    {
        int gen = Interlocked.Increment(ref generation);
        new Thread(() => TunnelLoop(gen)) { IsBackground = true }.Start();
    }

    static void TunnelLoop(int gen)
    {
        while (!closing && gen == generation)
        {
            string a = ReadAddress(), host = a, port = "2222";
            int c = a.LastIndexOf(':');
            if (c > 0) { host = a.Substring(0, c); port = a.Substring(c + 1); }
            Show("연결 중…", a + " 로 접속", Color.DarkGoldenrod);
            string log = Path.Combine(Work, "tunnel.log");
            var p = Launch("ssh.exe", Common(host, port) + " -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=2 -R 127.0.0.1:" + TunnelPort + ":127.0.0.1:" + LocalPort, log);
            if (!p.WaitForExit(3000))
            {
                var hello = Launch("ssh.exe", Common(host, port) + " " + Q("hello " + User + " " + Pc), Path.Combine(Work, "hello.log"));
                // 3 s 만으론 모름 - PC 이름 찾기 (LLMNR · NetBIOS) 가 몇 초 걸리면 ssh 가 아직 접속 전. hello 가 들어가고 터널이 살아 있어야 연결됨
                bool ok = hello.WaitForExit(15000) && hello.ExitCode == 0; Kill(hello);
                if (ok && !p.HasExited) Show("연결됨 - 점검 가능", a + " · " + User + " @ " + Pc + "\n이 창을 닫으면 연결이 끊김", Color.ForestGreen);
                while (!p.WaitForExit(500)) if (closing || gen != generation) { Kill(p); return; }
            }
            Kill(p);
            if (closing || gen != generation) return;
            for (int s = 5; s > 0 && !closing && gen == generation; s--)
            {
                Show("다시 시도 중 (" + s + " s)", LastLine(log), Color.OrangeRed);
                Thread.Sleep(1000);
            }
        }
    }

    // -4: PC 이름이 IPv6 링크 로컬 (fe80::) 로 먼저 풀리면 Win32-OpenSSH 가 IPv4 로 넘어가지 않음, 받기 sshd 는 0.0.0.0 만
    static string Common(string host, string port) =>
        "-4 -i " + Q(Path.Combine(Dir, "tun_key")) + " -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=yes" +
        " \"-oUserKnownHostsFile=\\\"" + Path.Combine(Dir, "known_hosts").Replace('\\', '/') + "\\\"\" -p " + port + " " + (Meta("HostUser") ?? Environment.UserName) + "@" + host;

    static string WriteSshdConfig()
    {
        string F(string n) => "\"" + Path.Combine(Dir, n).Replace('\\', '/') + "\"";
        string cfg = Path.Combine(Work, "sshd_config");
        File.WriteAllText(cfg, string.Join("\n", new[] {
            "Port " + LocalPort, "ListenAddress 127.0.0.1",
            "HostKey " + F("remote_host_key"), "AuthorizedKeysFile " + F("authorized_keys"),
            "PasswordAuthentication no", "KbdInteractiveAuthentication no", "PubkeyAuthentication yes", "StrictModes no",
            "PidFile \"" + Path.Combine(Work, "sshd.pid").Replace('\\', '/') + "\"",
            "Subsystem sftp " + F("sftp-server.exe"), "" }), new UTF8Encoding(false));
        return cfg;
    }

    static Process Launch(string exe, string args, string errLog)
    {
        var psi = new ProcessStartInfo(Path.Combine(Dir, exe), args)
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardError = true, RedirectStandardInput = true, RedirectStandardOutput = true };
        // sshd 가 명령마다 띄우는 cmd 를 창 없이 (CREATE_NO_WINDOW) - Win32-OpenSSH w32fd.c spawn_child_internal 의 is_bash_test_env 분기.
        // 없으면 Windows 11 이 명령마다 cmd 창을 Windows Terminal 로 띄움 (사용자 2026-11-24 '검은창 지저분', Windows 설정은 안 바꿈)
        psi.EnvironmentVariables["SSH_TEST_ENVIRONMENT"] = "1";
        var p = Process.Start(psi);
        var fs = new FileStream(errLog, FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete);
        var w = new StreamWriter(fs, new UTF8Encoding(false)) { AutoFlush = true };
        p.ErrorDataReceived += (s, e) =>   // e.Data == null = 끝 → 그때 닫음 (Exited 에서 닫으면 늦게 온 줄에서 예외 → 창이 죽음)
        {
            lock (w) { try { if (e.Data != null) w.WriteLine(e.Data); else w.Dispose(); } catch { } }
        };
        p.OutputDataReceived += (s, e) => { };
        p.BeginErrorReadLine(); p.BeginOutputReadLine();
        return p;
    }

    static bool PortOpen(int port)
    {
        try { using (var t = new TcpClient()) return t.ConnectAsync("127.0.0.1", port).Wait(300) && t.Connected; }
        catch { return false; }
    }

    static string LastLine(string f)
    {
        try
        {
            Thread.Sleep(100);
            using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var r = new StreamReader(s))
            {
                string last = "", l;
                while ((l = r.ReadLine()) != null) if (l.Trim().Length > 0 && !l.StartsWith("Warning: Permanently")) last = l.Trim();
                return last;
            }
        }
        catch { return ""; }
    }

    static void Kill(Process p) { try { if (p != null && !p.HasExited) p.Kill(); } catch { } }
    static string Q(string s) => "\"" + s + "\"";
}
