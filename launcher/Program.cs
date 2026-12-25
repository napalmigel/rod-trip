// Rod Trip's launcher: a program in a terminal window that puts the newest version of the mod into BeamNG.drive's mods folder and starts the
// game; if the player ticks them, it also fetches BeamNG.Earth and BeamMP from their makers' own pages.
//   Program.cs    where it begins: the command line, and the check without questions (--selftest)
//   Launcher.cs   what it does, step by step: the list with the boxes, the work, the start
//   Screen.cs     what is drawn in the terminal, and the keys
//   Places.cs     where things are on this PC: the mods folder, the three programs; what the launcher remembers
//   Releases.cs   the network: the releases on GitHub, and which addresses are allowed at all
//   Installer.cs  a download and its check; what is done to the mods folder
//   Notes.cs      a release's notes, made short
// Written for the C# compiler that Windows itself brings (C# 5): build.cmd builds it.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.Versioning;
using System.Threading;

[assembly: AssemblyTitle("Rod Trip")]
[assembly: AssemblyProduct("Rod Trip launcher")]
[assembly: AssemblyDescription("Installs, updates and starts Rod Trip, a mod for BeamNG.drive")]
[assembly: AssemblyCompany("napalmigel")]
[assembly: AssemblyCopyright("Copyright (C) 2026 napalmigel")]
[assembly: TargetFramework(".NETFramework,Version=v4.8", FrameworkDisplayName = ".NET Framework 4.8")]

/// <summary>Something went wrong, in words for the player: what happened, and what helps.</summary>
sealed class Trouble : Exception
{
    public readonly string Helps;
    public Trouble(string what, string helps) : base(what) { Helps = helps; }
}

/// <summary>The command line. A player needs none of it: it's for tests, and for a look at what the launcher does.</summary>
sealed class Options
{
    public string SelfTest;     // --selftest DIR   install the newest into DIR as if it were the mods folder, ask and start nothing; exit code 0 or 1
    public bool Dry;            // --dry            change nothing and start nothing: say what would be done
    public string Mods;         // --mods DIR       this is the mods folder
    public string Api;          // --api URL        stands in for https://api.github.com, and no other server is asked for anything
    public string Home;         // --home DIR       stands in for this PC: DIR\Local for %LOCALAPPDATA%, DIR\Roaming, DIR\Desktop, DIR\Downloads
    public bool Beta;           // --beta           beta versions too, whatever is remembered
    public Queue<string> Keys;  // --keys A|B|=C    these keys are pressed, by their names in .NET (DownArrow, Spacebar, Enter ...); =C: the text C

    /// <summary>A trial: then nothing is started but what lies in --home.</summary>
    public bool Trial { get { return Dry || SelfTest != null || Mods != null || Api != null || Home != null; } }

    public Options(string[] args)
    {
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "--dry") { Dry = true; continue; }
            if (args[i] == "--beta") { Beta = true; continue; }
            if (i + 1 == args.Length) throw new ArgumentException("Unknown, or without its value: " + args[i]);
            string value = args[i + 1];
            switch (args[i++])
            {
                case "--selftest": SelfTest = Mods = Path.GetFullPath(value); break;
                case "--mods": Mods = Path.GetFullPath(value); break;
                case "--api": Api = value.TrimEnd('/'); break;
                case "--home": Home = Path.GetFullPath(value); break;
                case "--keys": Keys = new Queue<string>(value.Split('|')); break;
                default: throw new ArgumentException("Unknown: " + args[i - 1]);
            }
        }
    }
}

static class Program
{
    public static readonly string Version = Assembly.GetExecutingAssembly().GetName().Version.ToString(3);

    static int Main(string[] args)
    {
        Options options;
        try { options = new Options(args); }
        catch (Exception e) { Console.WriteLine(e.Message); return 2; }

        string temp = null;
        if (options.SelfTest != null && options.Home == null)       // (a check leaves nothing behind but the mod in its folder)
            options.Home = temp = Path.Combine(Path.GetTempPath(), "RodTripLauncher-" + Process.GetCurrentProcess().Id);
        bool alone;
        using (new Mutex(true, "RodTripLauncher", out alone))
        {
            Screen.Open(options);
            try
            {
                if (!alone && !options.Trial) { Screen.Stop(new Trouble("Already open", "Look for its other window."), "Esc", "Close"); return 1; }
                return new Launcher(options).Run();
            }
            catch (Exception e)         // (a mistake of the launcher's own: said in full, so that it can be reported)
            {
                Screen.Stop(new Trouble(e.ToString(), "Please report it: github.com/napalmigel/rod-trip/issues"), "Esc", "Close");
                return 1;
            }
            finally
            {
                Screen.Close();
                if (temp != null && Directory.Exists(temp)) Directory.Delete(temp, true);
            }
        }
    }
}
