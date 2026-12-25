// What the launcher does. The first time: the list with the boxes, where the player chooses. From then on: three seconds for a key, then straight to
// work with what is remembered: bring everything chosen up to date, start the game, close.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Threading.Tasks;

sealed class Launcher
{
    const int ForKey = 3;               // seconds in which a key brings the list
    const int Linger = 5;               // seconds the window stays when the game is started
    const string WithRoad = "0.4.0";    // the first version with life on the road
    const string Tried = "1.11";        // the newest BeamNG.Earth that Rod Trip has been played with
    const string EarthHasMP = "1.7.0-beta";     // since this one BeamNG.Earth starts BeamMP itself, unless it's told not to

    const string Page = "github.com/napalmigel/rod-trip/releases";
    const string EarthPage = "github.com/TecnaGamer/BeamNG.Earth", BeamMPPage = "beammp.com";

    readonly Options options;
    readonly Places places;
    readonly Settings settings;
    readonly Web web;
    readonly Project mod, earth, beammp;
    Installer installer;                // null: BeamNG.drive's user folder isn't found
    string installed;                   // the SHA-256 of the mod that is in, or null
    string earthExe, beammpExe;         // null: not on this PC
    string newer;                       // a newer launcher's version, or null
    bool switched;                      // the player has just gone from beta to stable, or back
    string message;                     // the line under the list
    Task[] asking;                      // the questions to GitHub that are on their way

    public Launcher(Options options)
    {
        this.options = options;
        places = new Places(options);
        settings = places.Settings;
        web = new Web(options.Api);
        ServicePointManager.DefaultConnectionLimit = 4;
        mod = new Project(web, places.Own, "napalmigel/rod-trip", "releases?per_page=100", @"^beamng_fishing\.zip$");
        earth = new Project(web, places.Own, "TecnaGamer/BeamNG.Earth", "releases/latest", @"^BeamNG\.Earth-\d[^/]*\.exe$");
        beammp = new Project(web, places.Own, "BeamMP/BeamMP-Launcher", "releases/latest", @"^BeamMP-Launcher\.exe$");
    }

    public int Run()
    {
        Screen.Clear();
        Look(true);
        bool list = installer == null || !settings.chosen;
        if (options.SelfTest != null) list = false; else if (!list) list = KeyInTime();
        for (bool work = true; ; )
        {
            if (list)
            {
                if (!List()) return 0;
                settings.chosen = true;
                places.Save();
            }
            try
            {
                if (work) Work(list);
                work = true;
                if (options.SelfTest == null) Play();
                return 0;
            }
            catch (OperationCanceledException) { list = true; }         // (Esc in a download: back to the list)
            catch (Trouble trouble)
            {
                ConsoleKey key = ToPlay() == null ? Screen.Stop(trouble, "Enter", "Try again", "C", "Change", "Esc", "Close")
                    : Screen.Stop(trouble, "Enter", "Try again", "P", "Play anyway", "C", "Change", "Esc", "Close");
                if (key == ConsoleKey.Escape) return 1;
                work = key != ConsoleKey.P;
                list = key == ConsoleKey.C;
            }
        }
    }

    /// <summary>What is on this PC. first: something may be left of a time that was ended in the middle.</summary>
    void Look(bool first = false)
    {
        string mods = places.Mods();
        installer = mods == null ? null : new Installer(mods, places.Own, options.Trial);
        if (first && installer != null && !options.Dry) installer.Recover();
        installed = installer == null ? null : installer.Installed();
        bool had = earthExe != null;
        earthExe = places.Earth();
        beammpExe = places.BeamMP();
        if (!settings.chosen && !had && earthExe != null) settings.earth = true;        // (who has it wants it)
    }

    /// <summary>Asks GitHub, in the background. all: about the other two as well, for the list; else only if they have to be fetched.</summary>
    void Ask(bool all)
    {
        List<Project> whose = new List<Project>();
        if (all || settings.earth && earthExe == null) whose.Add(earth);
        if (all || settings.beammp && beammpExe == null) whose.Add(beammp);
        List<Task> tasks = whose.Select(p => Task.Run(() => p.Ask(!options.Dry))).ToList();
        tasks.Add(Task.Run(() =>
        {
            mod.Ask(!options.Dry);
            Release now = mod.WithHash(installed);
            Release stable = mod.Newest(false);
            if (!settings.chosen && !switched && (now != null && now.Beta || stable != null && stable.Number.CompareTo(new VersionNumber(WithRoad)) < 0))
                settings.beta = true;                       // (a beta put in by hand: they want betas; or the stable one is still without life on the road)
            newer = mod.NewerLauncher(settings.beta, Download.Hash(typeof(Launcher).Assembly.Location));
        }));
        asking = tasks.ToArray();
    }

    /// <summary>What is remembered will be done in three seconds. True: a key was pressed, the player wants the list.</summary>
    bool KeyInTime()
    {
        Ask(false);
        string what = "Rod Trip" + (settings.earth ? ", BeamNG.Earth" : "") + (settings.beammp ? ", BeamMP" : "");
        for (int s = ForKey; s > 0; s--)
        {
            Screen.Page(new[] { "    " + what, "", Screen.Keys("Any key", "Change", "Enter", "Play now") + Screen.Paint(Screen.Dim, "in " + s) });
            ConsoleKey? key = Screen.Key(1000);
            if (key != null) return key != ConsoleKey.Enter;
        }
        return false;
    }

    // ------------------------------------------------------------------------------------
    // the list

    enum Row { Earth, BeamMP, Versions, Play, News, Folder, Locate, Remove }

    /// <summary>The list with the boxes. True: play; false: close.</summary>
    bool List()
    {
        Row at = installer == null ? Row.Locate : Row.Play;
        int rows = Enum.GetValues(typeof(Row)).Length;
        Ask(true);
        if (options.Keys != null) Task.WaitAll(asking);     // (nobody's there to look on)
        while (true)
        {
            bool busy = !asking.All(t => t.IsCompleted);
            Screen.Page(Draw(at, busy));
            switch (Screen.Key(busy ? 200 : -1))
            {
                case ConsoleKey.UpArrow: at = (Row)(((int)at + rows - 1) % rows); break;
                case ConsoleKey.DownArrow: case ConsoleKey.Tab: at = (Row)(((int)at + 1) % rows); break;
                case ConsoleKey.LeftArrow: case ConsoleKey.RightArrow: if (at == Row.Versions) Press(at); break;
                case ConsoleKey.Spacebar: case ConsoleKey.Enter: if (at == Row.Play) return true; Press(at); break;
                case ConsoleKey.Escape: return false;
            }
        }
    }

    void Press(Row at)
    {
        message = null;
        try
        {
            switch (at)
            {
                case Row.Earth: settings.earth = !settings.earth; break;
                case Row.BeamMP: settings.beammp = !settings.beammp; break;
                case Row.Versions: settings.beta = !settings.beta; switched = true; break;
                case Row.News: News(); break;
                case Row.Folder: if (installer != null) Open(installer.Mods); break;
                case Row.Locate: Locate(); break;
                case Row.Remove: Remove(); break;
            }
        }
        catch (Trouble trouble) { message = trouble.Message + ". " + trouble.Helps; }
        catch (OperationCanceledException) { }
    }

    IEnumerable<string> Draw(Row at, bool busy)
    {
        Release now = mod.WithHash(installed), newest = mod.Newest(settings.beta), newEarth = earth.Newest(false), newMP = beammp.Newest(false);
        string blocked = installer == null ? null : installer.Blocked(), wait = busy ? "..." : "-";
        string myEarth = earthExe == null ? null : Places.EarthVersion(earthExe), myMP = beammpExe == null ? null : Places.FileVersion(beammpExe);
        bool load = newest != null && blocked == null && newest != now && (now == null || now.Number.CompareTo(newest.Number) < 0);

        yield return "         " + Screen.Paint(Screen.Dim, Cells("", "Installed", "Newest", "Download"));
        yield return "    " + Box(true) + Cells("Rod Trip", blocked != null ? "Own copy" : Named(installed, now),
            newest == null ? wait : newest.Version, load ? MB(newest) : "");
        yield return Screen.Mark(at == Row.Earth) + Box(settings.earth) + Cells("BeamNG.Earth", myEarth ?? "None",
            newEarth == null ? wait : newEarth.Version, Others(myEarth, newEarth));
        yield return "         " + Screen.Paint(Screen.Dim, "The whole planet. By TecnaGamer, " + EarthPage);
        yield return Screen.Mark(at == Row.BeamMP) + Box(settings.beammp) + Cells("BeamMP", myMP ?? "None",
            newMP == null ? wait : newMP.Version, Others(myMP, newMP));
        yield return "         " + Screen.Paint(Screen.Dim, "Play together. By BeamMP, " + BeamMPPage);
        yield return "";
        yield return Screen.Mark(at == Row.Versions) + "Versions".PadRight(20) + (settings.beta ? "( ) Stable   (x) Beta" : "(x) Stable   ( ) Beta");
        yield return "";
        yield return Screen.Mark(at == Row.Play) + Screen.PlayButton(at == Row.Play);
        yield return "";
        yield return Screen.Mark(at == Row.News) + "What's new".PadRight(20) + (newest == null ? wait : newest.Title);
        yield return Screen.Mark(at == Row.Folder) + "Mods folder".PadRight(20) + Shorter(installer == null ? "Not found" : installer.Mods, 54);
        yield return Screen.Mark(at == Row.Locate) + "Locate".PadRight(20) + "BeamNG.drive, BeamNG.Earth or BeamMP, if not found";
        yield return Screen.Mark(at == Row.Remove) + "Remove Rod Trip";
        yield return "";
        Trouble trouble = busy ? null : mod.Trouble ?? earth.Trouble ?? beammp.Trouble;
        yield return "    " + (message ?? (installer == null ? "BeamNG.drive's user folder not found. Start the game once, or: Locate."
            : blocked != null ? blocked + ", left as it is"
            : trouble != null ? trouble.Message
            : newer != null ? "Launcher " + newer + " is out: " + Page : ""));
        yield return "";
        string enter = at <= Row.Versions ? "Change" : at == Row.News || at == Row.Folder ? "Open" : at.ToString();
        yield return Screen.Keys("Arrows", "Move", "Enter", enter, "Esc", "Close");
    }

    static string Cells(string name, string installed, string newest, string size)
    {
        return name.PadRight(15) + installed.PadRight(21) + newest.PadRight(17) + size.PadLeft(14);
    }
    static string Box(bool ticked) { return ticked ? "[" + Screen.Paint(Screen.Orange, "x") + "]  " : "[ ]  "; }
    static string MB(Release r) { return Math.Ceiling(r.File.Size / 1e6) + " MB"; }
    static string Named(string hash, Release release) { return hash == null ? "None" : release == null ? "Unknown version" : release.Version; }

    /// <summary>C:\...\BeamNG.drive\current\mods</summary>
    static string Shorter(string path, int most)
    {
        if (path.Length <= most) return path;
        string end = path.Substring(path.Length - most + 6);
        return path.Substring(0, 3) + "..." + end.Substring(Math.Max(0, end.IndexOf('\\')));
    }

    /// <summary>The last column for the other two: they load their own updates.</summary>
    static string Others(string here, Release newest)
    {
        if (newest == null) return "";
        return here == null ? MB(newest) : new VersionNumber(here).CompareTo(newest.Number) < 0 ? "updates itself" : "";
    }

    // ------------------------------------------------------------------------------------
    // the small things in the list

    void News()
    {
        Release newest = mod.Newest(settings.beta);
        if (newest == null) return;
        List<string> lines = new List<string>();
        foreach (Note note in Notes.Short(newest.Notes))
        {
            if (note.Kind == '#') { lines.Add(""); lines.Add("    " + Screen.Paint(Screen.Orange, note.Text)); }
            else lines.AddRange(Screen.Wrap(note.Text, note.Kind == '-' ? "    - " : "    "));
        }
        for (int top = 0; ; )
        {
            Screen.Page(new[] { "    " + Screen.Paint(Screen.Bold, newest.Version + ": " + newest.Title), "" }.Concat(lines.Skip(top).Take(14))
                .Concat(new[] { "", Screen.Keys("Arrows", "Scroll", "Enter", "All of it on GitHub", "Esc", "Back") }));
            ConsoleKey key = Screen.Key(-1).Value;
            if (key == ConsoleKey.DownArrow && top + 14 < lines.Count) top++;
            if (key == ConsoleKey.UpArrow && top > 0) top--;
            if (key == ConsoleKey.Enter) { Open("https://" + Page + "/tag/" + newest.Tag); return; }
            if (key == ConsoleKey.Escape) return;
        }
    }

    void Locate()
    {
        Screen.Page(new[]
        {
            "    Drag one of these into this window, then press Enter:", "",
            "    - BeamNG.drive's user folder (its launcher: Manage user folder)",
            "    - BeamNG.drive.exe",
            "    - BeamNG.Earth's .exe",
            "    - BeamMP-Launcher.exe", "",
            Screen.Keys("Esc", "Back"), ""
        });
        string shown = Screen.Line();
        if (shown == "") return;
        bool known;
        try { known = places.Remember(shown); }
        catch (ArgumentException) { known = false; }        // (no path at all)
        message = known ? null : "None of these: " + shown;
        Look();
    }

    void Remove()
    {
        if (installed == null) { message = "Not installed"; return; }
        string which = "    Remove Rod Trip " + Named(installed, mod.WithHash(installed)) + "?";
        Screen.Page(new[] { which, "    " + Screen.Paint(Screen.Dim, "Money and gear are kept."), "" });
        if (Screen.Ask("R", "Remove", "Esc", "Keep") != ConsoleKey.R) return;
        if (options.Dry) { message = "Would remove " + Installer.Name; return; }
        installer.Remove(what => Screen.Going("Waiting", what), Screen.Escaped);
        installed = null;
        settings.chosen = false;                            // (the next start asks, and doesn't put it back)
        places.Save();
        message = "Removed";
    }

    /// <summary>A folder in the Explorer, a page in the browser.</summary>
    void Open(string what)
    {
        if (options.Trial) { message = "Would open " + what; return; }
        if (!what.StartsWith("https:")) Directory.CreateDirectory(what);
        Process.Start(new ProcessStartInfo(what) { UseShellExecute = true });
    }

    // ------------------------------------------------------------------------------------
    // the work

    /// <summary>Brings everything chosen up to date. byHand: the player comes from the list, and can be asked.</summary>
    void Work(bool byHand)
    {
        Screen.Clear();
        if (byHand) Look();                                 // (the list may have been open for a while)
        if (installer == null) throw new Trouble("BeamNG.drive's user folder not found", "Start the game once, or show it: Change, Locate.");
        if (asking == null) Ask(false);
        Screen.Going("GitHub", "asking for the newest versions");
        Task.WaitAll(asking);
        asking = null;
        RodTrip(byHand);
        if (settings.earth) earthExe = Fetched("BeamNG.Earth", earth, earthExe, Places.EarthVersion, r => Path.Combine(places.NewEarth, r.File.Name));
        if (settings.beammp) beammpExe = Fetched("BeamMP", beammp, beammpExe, Places.FileVersion, r => places.NewBeamMP);
        if (newer != null) Screen.Step("--", "Launcher", newer + " is out: " + Page);
    }

    void RodTrip(bool byHand)
    {
        const string name = "Rod Trip";
        Release now = mod.WithHash(installed), newest = mod.Newest(settings.beta);
        string old = Named(installed, now);
        if (installer.Blocked() != null) { Screen.Step("--", name, installer.Blocked() + ", left as it is"); return; }
        if (mod.Trouble != null || newest == null)
        {
            if (installed == null) throw mod.Trouble ?? new Trouble("No version to install", "Change: Beta. Or try again later.");
            Screen.Step("--", name, old + (mod.Trouble == null ? "" : "   (" + mod.Trouble.Message + ")"));
            return;
        }
        bool go = installed == null || now != null && now.Number.CompareTo(newest.Number) < 0;
        if (installed != null && now == null)               // (somebody's own copy, or a damaged one)
            go = options.SelfTest != null || byHand && Sure(name, old, "R", "Replace with " + newest.Version);
        if (now != null && now.Number.CompareTo(newest.Number) > 0)
            go = byHand && switched && Sure(name, old + " is newer: its saves may not load in " + newest.Version, "B", "Back to " + newest.Version);
        switched = false;
        if (!go) { Screen.Step("ok", name, old); return; }
        if (options.Dry) { Screen.Step("--", name, old + ", would become " + newest.Version); return; }
        installer.Install(web, newest, Progress(name, newest.File), what => Screen.Going(name, what), Screen.Escaped);
        installed = newest.File.Sha256;
        Screen.Step("ok", name, newest.Version + (now == null ? "" : "   (was " + old + ")"));
        Screen.Step("ok", "What's new", newest.Title);
    }

    static bool Sure(string name, string what, string key, string does)
    {
        Screen.Step("--", name, what);
        return Screen.Ask(key, does, "Enter", "Keep") != ConsoleKey.Enter;
    }

    /// <summary>A program of somebody else's: the one that is here (it loads its own updates), else its makers' newest from their own page.</summary>
    string Fetched(string name, Project from, string exe, Func<string, string> version, Func<Release, string> place)
    {
        if (exe != null) { Screen.Step("ok", name, version(exe)); return exe; }
        Release newest = from.Newest(false);
        if (from.Trouble != null) throw new Trouble(name + ": " + from.Trouble.Message, from.Trouble.Helps);
        if (newest == null) throw new Trouble(name + ": no download found", "Get it from its own page, then: Change, Locate.");
        string to = place(newest), part = Path.Combine(places.Own, name + " " + newest.Version + ".part");
        if (options.Dry) { Screen.Step("--", name, "None, would become " + newest.Version); return null; }
        try
        {
            Directory.CreateDirectory(places.Own);
            foreach (string old in Directory.GetFiles(places.Own, name + " *.part").Where(f => f != part)) File.Delete(old);     // (an older version, begun)
            Download.To(part, web, newest.File, Progress(name, newest.File), Screen.Escaped);
            Directory.CreateDirectory(Path.GetDirectoryName(to));
            File.Move(part, to);
        }
        catch (IOException e) { throw Download.Say(e, places.Own); }
        catch (UnauthorizedAccessException e) { throw Download.Say(e, places.Own); }
        Screen.Step("ok", name, newest.Version);
        return to;
    }

    /// <summary>The bar of a download, with its speed since it began.</summary>
    static Action<long> Progress(string name, Asset file)
    {
        Stopwatch since = Stopwatch.StartNew();
        long first = -1, drawn = -1000;
        return done =>
        {
            if (first < 0) first = done;
            if (since.ElapsedMilliseconds - drawn < 100 && done < file.Size) return;
            drawn = since.ElapsedMilliseconds;
            double speed = (done - first) / 1e6 / Math.Max(0.1, since.Elapsed.TotalSeconds);
            double part = (double)done / file.Size;
            Screen.Going(name, string.Format(CultureInfo.InvariantCulture, "{0:0} of {1:0} MB  {2:0} %  {3:0.0} MB/s",
                done / 1e6, Math.Ceiling(file.Size / 1e6), Math.Floor(100 * part), speed), part);
        };
    }

    // ------------------------------------------------------------------------------------
    // the start

    /// <summary>What Play starts, or null. BeamNG.Earth starts the game itself, and BeamMP before it.</summary>
    string ToPlay()
    {
        return settings.earth && earthExe != null ? earthExe : settings.beammp && beammpExe != null ? beammpExe : places.Drive();
    }

    void Play()
    {
        string what = ToPlay(), with = "", name = what == earthExe ? "BeamNG.Earth" : what == beammpExe ? "BeamMP" : "BeamNG.drive";
        if (what == null) throw new Trouble("BeamNG.drive not found", "Rod Trip is in: start the game yourself. Or show it: Change, Locate.");
        if (what == earthExe)
        {
            string text = Places.EarthVersion(earthExe);
            VersionNumber version = new VersionNumber(text);
            if (version.CompareTo(new VersionNumber(Tried + ".999")) > 0) Screen.Step("--", name, text + ": Rod Trip was tried with " + Tried);
            if (settings.beammp) name += ", BeamMP";
            else if (version.CompareTo(new VersionNumber(EarthHasMP)) >= 0) with = "--no-beammp";
        }
        if (installer != null && installer.GameRuns) { Screen.Step("ok", "Running", "BeamNG.drive"); return; }
        bool only = options.Dry || options.Trial && (options.Home == null || !what.StartsWith(options.Home));       // (a trial starts nothing real)
        if (only) { Screen.Step("--", "Would start", (what + " " + with).Trim()); return; }
        ProcessStartInfo start = new ProcessStartInfo(what, with) { UseShellExecute = true, ErrorDialog = true };       // (as with a double-click)
        if (what != Places.Steam) start.WorkingDirectory = Path.GetDirectoryName(what);
        try { Process.Start(start); }
        catch (Win32Exception e) { throw new Trouble(name + " didn't start: " + e.Message, "Start it yourself: " + what); }
        Screen.Step("ok", "Started", name);
        if (what == earthExe) Screen.Step("--", "In the game", "Freeroam, BeamNG.Earth" + (settings.beammp ? ". Together: Multiplayer" : ""));
        for (int s = Linger; s > 0; s--)
        {
            Screen.Going("Closing", "in " + s);
            if (Screen.Key(1000) != null) return;
        }
    }
}
