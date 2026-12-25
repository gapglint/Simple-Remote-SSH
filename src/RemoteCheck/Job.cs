using System;
using System.Runtime.InteropServices;

// 이 프로세스를 '닫히면 모두 죽임' Job 에 넣음 → 뒤에 띄운 sshd · ssh 도 같은 Job.
// 창을 닫든 작업 관리자로 죽이든 Job 핸들이 닫히며 자식이 모두 꺼짐 = 연결 끊김.
static class Job
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int cls, ref ExtInfo info, int len);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr proc);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();

    [StructLayout(LayoutKind.Sequential)]
    struct BasicInfo { public long a, b; public uint LimitFlags; public UIntPtr c, d; public uint e; public UIntPtr f; public uint g, h; }
    [StructLayout(LayoutKind.Sequential)]
    struct Io { public ulong a, b, c, d, e, f; }
    [StructLayout(LayoutKind.Sequential)]
    struct ExtInfo { public BasicInfo Basic; public Io Io; public UIntPtr p, j, pp, jj; }

    static IntPtr handle;   // 프로세스가 끝날 때까지 쥐고 있음

    public static void KillChildrenWithMe()
    {
        handle = CreateJobObject(IntPtr.Zero, null);
        var info = new ExtInfo();
        info.Basic.LimitFlags = 0x2000;   // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if (!SetInformationJobObject(handle, 9, ref info, Marshal.SizeOf(typeof(ExtInfo))) ||
            !AssignProcessToJobObject(handle, GetCurrentProcess()))
            throw new InvalidOperationException("Job 객체 실패 " + Marshal.GetLastWin32Error());
    }
}
