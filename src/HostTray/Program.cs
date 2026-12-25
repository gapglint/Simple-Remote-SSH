using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

// 점검 받기 트레이: host/start.ps1 · stop.ps1 을 창 없이 실행 (켜기 · 끄기), 2222 · 2201 포트로 상태 표시.
// exe 는 저장소 안 (dist/) 에 둠 - 위로 올라가며 host/start.ps1 을 찾음 (host/sshd_config 가 저장소 절대 경로를 씀)
static class Program
{
    static string Host;
    static NotifyIcon tray;
    static Icon on, off;
    static ToolStripMenuItem toggle;
    static Control ui;   // 작업 스레드 → UI 스레드. 메뉴는 한 번 열기 전엔 핸들이 없어 BeginInvoke 가 예외 (시작 때 켜기에서 죽었음)
    static volatile bool busy;

    [STAThread]
    static void Main()
    {
        using (var one = new Mutex(true, "SimpleRemoteSSH.HostTray", out bool first)) {
            if (!first) return;   // 이미 트레이에 있음
            for (var d = new DirectoryInfo(AppDomain.CurrentDomain.BaseDirectory); d != null && Host == null; d = d.Parent)
                if (File.Exists(Path.Combine(d.FullName, "host", "start.ps1"))) Host = Path.Combine(d.FullName, "host");
            if (Host == null) { MessageBox.Show("host\\start.ps1 을 못 찾음 - exe 를 저장소 안 (dist\\) 에서 실행", "점검 받기"); return; }

            Application.EnableVisualStyles();
            ui = new Control(); var _ = ui.Handle;
            on = new Icon(typeof(Program).Assembly.GetManifestResourceStream("icon.ico"), 16, 16);
            off = Icon.FromHandle(((Bitmap)ToolStripRenderer.CreateDisabledImage(on.ToBitmap())).GetHicon());
            toggle = new ToolStripMenuItem("켜기", null, (s, e) => Toggle());
            var menu = new ContextMenuStrip();
            menu.Items.Add(toggle);
            menu.Items.Add("로그 폴더 열기", null, (s, e) => Process.Start("explorer.exe", Path.Combine(Host, "run")));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("끄고 종료", null, (s, e) => { Run("stop.ps1"); tray.Visible = false; Application.Exit(); });
            tray = new NotifyIcon { Icon = off, Text = "점검 받기", ContextMenuStrip = menu, Visible = true };
            tray.DoubleClick += (s, e) => { Refresh(); tray.ShowBalloonTip(3000, "점검 받기", tray.Text, ToolTipIcon.Info); };   // 끄기는 메뉴에서만 - 더블클릭 실수로 점검 연결이 끊김
            var timer = new System.Windows.Forms.Timer { Interval = 2000 };
            timer.Tick += (s, e) => Refresh();
            timer.Start();
            if (!PortOpen(2222)) Toggle();   // 켜면 바로 받기 시작
            else Refresh();
            Application.Run();
        }
    }

    static void Toggle()
    {
        if (busy) return;
        busy = true; toggle.Enabled = false;
        bool start = !PortOpen(2222);
        new Thread(() =>
        {
            string err = Run(start ? "start.ps1" : "stop.ps1");
            ui.BeginInvoke((Action)(() =>
            {
                busy = false; toggle.Enabled = true; Refresh();
                if (start && !PortOpen(2222)) tray.ShowBalloonTip(5000, "켜기 실패", err.Length > 0 ? err : "sshd 가 안 뜸 - 로그 폴더 확인", ToolTipIcon.Error);
            }));
        }) { IsBackground = true }.Start();
    }

    static void Refresh()
    {
        if (busy) return;
        bool up = PortOpen(2222), remote = up && PortOpen(2201);
        tray.Icon = up ? on : off;
        toggle.Text = up ? "끄기" : "켜기";
        tray.Text = !up ? "점검 받기 - 꺼짐" : remote ? "점검 받기 - 원격 PC 연결됨 (2201)" : "점검 받기 - 켜짐, 원격 대기 (2222)";
    }

    /// <summary>ps1 을 창 없이 실행, 끝날 때까지 기다림 → stderr 마지막 줄</summary>
    static string Run(string ps1)
    {
        var psi = new ProcessStartInfo("powershell.exe", "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(Host, ps1) + "\"")
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardError = true, RedirectStandardOutput = true };
        using (var p = Process.Start(psi))
        {
            var errTask = p.StandardError.ReadToEndAsync();
            p.StandardOutput.ReadToEnd();
            p.WaitForExit(15000);
            var lines = errTask.Result.Trim().Split('\n');
            return lines[0].Trim();
        }
    }

    // 접속해 보지 않고 듣는 포트만 봄 - 2 s 마다 접속하면 sshd.log 가 불고, 2201 은 터널 너머 원격 sshd 까지 접속이 감
    static bool PortOpen(int port) =>
        System.Net.NetworkInformation.IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Any(e => e.Port == port);
}
