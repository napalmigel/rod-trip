# One program's sound and nothing else (Windows' process loopback, Windows 10 2004 on), as 48 kHz stereo 16-bit PCM into
# a named pipe that ffmpeg reads (record.py starts both). It ends when the reader goes, or after -Seconds.
#   powershell -MTA -File tools/trailer/gamesound.ps1 -ProcessId 1234 -Pipe bfsound -Seconds 30
param([int]$ProcessId, [string]$Pipe = 'bfsound', [double]$Seconds = 60)
Add-Type -TypeDefinition @"
using System; using System.IO; using System.IO.Pipes; using System.Threading; using System.Diagnostics;
using System.Runtime.InteropServices;

[ComImport, Guid("94ea2b94-e9cc-49e0-c0ff-ee64ca8f5b90"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAgileObject {}
[ComImport, Guid("72A22D78-CDE4-431D-B8CC-843A71199B6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IActivateOperation {
  void GetActivateResult(out int hr, [MarshalAs(UnmanagedType.IUnknown)] out object unk); }
[ComImport, Guid("41D949AB-9862-444A-80F6-C261334DA5EB"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IActivateHandler { void ActivateCompleted(IActivateOperation op); }
[ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioClient {
  void Initialize(int share, uint flags, long buffer, long period, IntPtr format, IntPtr session);
  void GetBufferSize(out uint n); void GetStreamLatency(out long t); void GetCurrentPadding(out uint n);
  void IsFormatSupported(int share, IntPtr f, out IntPtr c); void GetMixFormat(out IntPtr f);
  void GetDevicePeriod(out long d, out long m); void Start(); void Stop(); void Reset(); void SetEventHandle(IntPtr h);
  void GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ICapture {
  void GetBuffer(out IntPtr data, out uint frames, out uint flags, out ulong pos, out ulong qpc);
  void ReleaseBuffer(uint frames); void GetNextPacketSize(out uint frames); }

public class Done : IActivateHandler, IAgileObject {
  public ManualResetEvent E = new ManualResetEvent(false);
  public void ActivateCompleted(IActivateOperation op) { E.Set(); } }

public static class GameSound {
  [DllImport("Mmdevapi.dll", ExactSpelling = true, PreserveSig = false)]
  static extern void ActivateAudioInterfaceAsync([MarshalAs(UnmanagedType.LPWStr)] string path, ref Guid iid, IntPtr args,
    IActivateHandler h, out IActivateOperation op);

  public static string Run(int pid, string pipe, double seconds) {
    IntPtr args = Marshal.AllocHGlobal(12);                        // AUDIOCLIENT_ACTIVATION_PARAMS: a process and its children
    Marshal.WriteInt32(args, 0, 1); Marshal.WriteInt32(args, 4, pid); Marshal.WriteInt32(args, 8, 0);
    IntPtr pv = Marshal.AllocHGlobal(24);                          // PROPVARIANT, a blob
    for (int i = 0; i < 24; i++) Marshal.WriteByte(pv, i, 0);
    Marshal.WriteInt16(pv, 0, 65); Marshal.WriteInt32(pv, 8, 12); Marshal.WriteIntPtr(pv, 16, args);
    Guid iid = typeof(IAudioClient).GUID; Done done = new Done(); IActivateOperation op;
    ActivateAudioInterfaceAsync("VAD\\Process_Loopback", ref iid, pv, done, out op);
    if (!done.E.WaitOne(5000)) return "no answer from Windows";
    int hr; object o; op.GetActivateResult(out hr, out o);
    if (hr != 0) return "refused: 0x" + hr.ToString("X8");
    IAudioClient c = (IAudioClient)o;
    IntPtr f = Marshal.AllocHGlobal(18);                           // WAVEFORMATEX
    Marshal.WriteInt16(f, 0, 1); Marshal.WriteInt16(f, 2, 2); Marshal.WriteInt32(f, 4, 48000); Marshal.WriteInt32(f, 8, 192000);
    Marshal.WriteInt16(f, 12, 4); Marshal.WriteInt16(f, 14, 16); Marshal.WriteInt16(f, 16, 0);
    c.Initialize(0, 0x00020000u | 0x80000000u | 0x08000000u, 2000000, 0, f, IntPtr.Zero);
    object so; Guid ci = typeof(ICapture).GUID; c.GetService(ref ci, out so);
    ICapture cap = (ICapture)so;
    long sent = 0;
    using (NamedPipeServerStream p = new NamedPipeServerStream(pipe, PipeDirection.Out, 1, PipeTransmissionMode.Byte,
        PipeOptions.None, 1 << 20, 1 << 20)) {
      Console.WriteLine("ready"); Console.Out.Flush();
      again:                                                       // (a reader may look at the pipe before it opens it)
      p.WaitForConnection();
      sent = 0;
      c.Start();
      Stopwatch w = Stopwatch.StartNew();
      try {
        while (w.Elapsed.TotalSeconds < seconds) {
          uint n; cap.GetNextPacketSize(out n);
          while (n > 0) {
            IntPtr d; uint k, flags; ulong a, b; cap.GetBuffer(out d, out k, out flags, out a, out b);
            byte[] buf = new byte[k * 4];
            if ((flags & 2) == 0) Marshal.Copy(d, buf, 0, buf.Length);
            cap.ReleaseBuffer(k); p.Write(buf, 0, buf.Length); sent += k;
            cap.GetNextPacketSize(out n);
          }
          long due = (long)(w.Elapsed.TotalSeconds * 48000) - 9600;   // (a silent program may send nothing: silence then)
          if (!p.IsConnected) throw new IOException();
          if (sent < due) { byte[] z = new byte[(due - sent) * 4]; p.Write(z, 0, z.Length); sent = due; }
          Thread.Sleep(5);
        }
      } catch (IOException) { if (w.Elapsed.TotalSeconds < 0.5) { c.Stop(); c.Reset(); p.Disconnect(); goto again; } }
      c.Stop();
    }
    return "sound: " + (sent / 48000.0).ToString("0.0") + " s";
  }
}
"@
[GameSound]::Run($ProcessId, $Pipe, $Seconds)
