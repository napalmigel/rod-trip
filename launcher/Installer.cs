// A download with its check (class Download), and what is done to the player's mods folder (class Installer). All of the latter is about one file,
// mods\beamng_fishing.zip:
//   1. the new one is downloaded beside it as beamng_fishing.download, a name the game doesn't load,
//   2. its size and its SHA-256 must be the ones GitHub gives for it,
//   3. the old one is copied into the launcher's own folder,
//   4. the new one takes its place in one step; the copy goes when the new one is in, or goes back if anything fails.
// No other file in there is opened, changed or deleted.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Threading;

static class Download
{
    const int Tries = 3;                // broken lines in a row, without a byte in between, before it's given up

    /// <summary>Loads a file and checks it. What is there already of an earlier try is kept, and it goes on from there. say: bytes so far. stop: the
    /// player called it off.</summary>
    public static void To(string file, Web web, Asset asset, Action<long> say, Func<bool> stop)
    {
        if (asset.Sha256 == null) throw new Trouble("Release without a checksum", "Nothing changed. Look for the next one.");
        Directory.CreateDirectory(Path.GetDirectoryName(file));
        NeedRoom(Path.GetDirectoryName(file), asset.Size - Length(file));
        for (int broken = 0; Length(file) < asset.Size; )
        {
            long before = Length(file);
            try { Part(file, web, asset, say, stop); }
            catch (WebException e) { if (e.Response != null) throw Web.Say(e); }
            if (Length(file) > before) broken = 0;
            else if (++broken == Tries) throw new Trouble("Connection lost", "Check the internet, then try again.");
            else Thread.Sleep(1000);
        }
        if (Length(file) == asset.Size && Hash(file) == asset.Sha256) return;
        File.Delete(file);
        throw new Trouble("Download damaged", "Nothing changed. Try again.");
    }

    static void Part(string file, Web web, Asset asset, Action<long> say, Func<bool> stop)
    {
        using (FileStream to = new FileStream(file, FileMode.OpenOrCreate, FileAccess.Write, FileShare.None))
        using (HttpWebResponse answer = web.Open(asset.Url, null, to.Length))
        using (Stream from = answer.GetResponseStream())
        {
            if (answer.StatusCode != HttpStatusCode.PartialContent) to.SetLength(0);        // (it sends all of it again)
            to.Seek(0, SeekOrigin.End);
            byte[] part = new byte[1 << 17];
            for (int n; to.Length <= asset.Size && (n = Read(from, part)) > 0; say(to.Length))
            {
                if (stop()) throw new OperationCanceledException();
                to.Write(part, 0, n);
            }
        }
    }

    /// <summary>(So that a broken line and a full disk stay two things: both are an IOException.)</summary>
    static int Read(Stream from, byte[] part)
    {
        try { return from.Read(part, 0, part.Length); }
        catch (IOException) { return 0; }
        catch (WebException) { return 0; }
    }

    public static string Hash(string file)
    {
        using (SHA256 sha = new SHA256CryptoServiceProvider())
        using (FileStream from = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            return BitConverter.ToString(sha.ComputeHash(from)).Replace("-", "").ToLowerInvariant();
    }

    public static void NeedRoom(string folder, long bytes)
    {
        long free, all, unused;
        if (GetDiskFreeSpaceEx(folder, out free, out all, out unused) && free < bytes) throw NoRoom(folder, bytes);
    }

    static Trouble NoRoom(string folder, long bytes)
    {
        return new Trouble("Disk full: " + folder, Math.Ceiling(bytes / 1e6) + " MB needed. Make room, then try again.");
    }

    static long Length(string file) { return File.Exists(file) ? new FileInfo(file).Length : 0; }

    /// <summary>What Windows says about a file that can't be written, in words for the player.</summary>
    public static Trouble Say(Exception e, string folder)
    {
        int code = e.HResult & 0xFFFF;                          // (112 and 39 are Windows' words for a full disk)
        if (code == 112 || code == 39) return new Trouble("Disk full: " + folder, "Nothing changed. Make room, then try again.");
        if (e is UnauthorizedAccessException) return new Trouble("No write access: " + folder, "Nothing changed. Check the folder's permissions.");
        return new Trouble(e.Message, "Nothing changed. Try again.");
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern bool GetDiskFreeSpaceEx(string folder, out long free, out long all, out long unused);
}

sealed class Installer
{
    public const string Name = "beamng_fishing.zip";
    const int Look = 500;               // ms between two looks whether the game is closed

    public readonly string Mods;
    readonly string target, loading, kept;
    readonly string[] game;

    /// <summary>own: the launcher's own folder. trial: the folder isn't the real one, so the real game may run.</summary>
    public Installer(string mods, string own, bool trial)
    {
        Mods = mods;
        target = Path.Combine(mods, Name);
        loading = Path.Combine(mods, "beamng_fishing.download");
        kept = Path.Combine(own, "old", Name);
        game = trial ? new[] { "RodTripTestGame" } : new[] { "BeamNG.drive.x64", "BeamNG.drive.arm64" };
    }

    /// <summary>The SHA-256 of the mod that is in, or null if there's none.</summary>
    public string Installed() { return File.Exists(target) ? Download.Hash(target) : null; }

    /// <summary>Why nothing may be installed, or null: a second copy of the mod is there, and the game would load both.</summary>
    public string Blocked()
    {
        if (Directory.Exists(Path.Combine(Mods, "unpacked", "beamng_fishing"))) return @"Developer's copy in mods\unpacked";
        if (File.Exists(Path.Combine(Mods, "repo", Name))) return @"Copy from BeamNG's repository in mods\repo";
        return null;
    }

    public bool GameRuns { get { return game.Any(name => Process.GetProcessesByName(name).Length > 0); } }

    /// <summary>Installs a release over whatever is there. say: bytes so far. waiting: what it waits for.</summary>
    public void Install(Web web, Release release, Action<long> say, Action<string> waiting, Func<bool> stop)
    {
        try
        {
            Download.To(loading, web, release.File, say, stop);
            Swap(release.File.Sha256, waiting, stop);
        }
        catch (UnauthorizedAccessException e) { throw Download.Say(e, Mods); }
        catch (IOException e) { throw Download.Say(e, Mods); }
        finally { Delete(loading); }
    }

    /// <summary>Takes the mod out: that one file. The player's money and gear are kept by the game elsewhere, and stay.</summary>
    public void Remove(Action<string> waiting, Func<bool> stop)
    {
        for (string busy; (busy = Busy()) != null; Wait(stop)) waiting(busy);
        try { File.Delete(target); }
        catch (UnauthorizedAccessException e) { throw Download.Say(e, Mods); }
    }

    /// <summary>The launcher was ended in the middle of something the last time: what was there before is put back.</summary>
    public void Recover()
    {
        Delete(loading);
        try { if (File.Exists(target)) Delete(kept); else if (File.Exists(kept)) PutBack(); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    // ------------------------------------------------------------------------------------

    void Swap(string sha256, Action<string> waiting, Func<bool> stop)
    {
        bool copied = false;
        for (int refused = 0; ; Wait(stop))
        {
            string busy = Busy();
            if (busy == null)
            {
                if (!copied && File.Exists(target)) { Copy(target, kept); copied = true; }
                int error = Rename(loading, target);
                if (error == 0) break;
                if (error != 5 && error != 32 && error != 33 || ++refused > 5) throw new UnauthorizedAccessException();
                busy = "File in use: " + Name;          // (somebody was quicker: 5, 32 and 33 are Windows' words for that)
            }
            waiting(busy);
        }
        if (Download.Hash(target) == sha256) { Delete(kept); return; }
        if (copied) PutBack(); else Delete(target);
        throw new Trouble("Install failed", "Everything is as before. Try again.");
    }

    /// <summary>What has to end first, or null.</summary>
    string Busy()
    {
        if (GameRuns) return "Close BeamNG.drive to go on";
        if (!File.Exists(target)) return null;
        try { using (new FileStream(target, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) return null; }
        catch (IOException) { return "File in use: " + Name; }
    }

    static void Wait(Func<bool> stop)
    {
        if (stop()) throw new OperationCanceledException();
        Thread.Sleep(Look);
    }

    void PutBack()
    {
        File.Copy(kept, loading, true);
        if (Rename(loading, target) == 0) Delete(kept);         // (else the copy stays, for the next start)
    }

    static void Copy(string from, string to)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(to));
        Download.NeedRoom(Path.GetDirectoryName(to), new FileInfo(from).Length);
        File.Copy(from, to + ".part", true);
        Rename(to + ".part", to);                               // (what bears its name is whole)
    }

    static void Delete(string file)
    {
        try { File.Delete(file); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    /// <summary>In one step: whatever happens, the old file is there or the new one, whole. 0, or Windows' number of the error.</summary>
    static int Rename(string from, string to)
    {
        const int replace = 1, writeThrough = 8;
        return MoveFileEx(from, to, replace | writeThrough) ? 0 : Marshal.GetLastWin32Error();
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool MoveFileEx(string from, string to, int how);
}
