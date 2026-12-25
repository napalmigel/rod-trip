// Where things are on this PC: BeamNG.drive's mods folder, and the three programs that can be started. It only looks; the one thing it writes
// is the launcher's own settings, in %LOCALAPPDATA%\RodTrip.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using Microsoft.Win32;

/// <summary>What the launcher remembers: settings.json.</summary>
sealed class Settings
{
    public bool chosen;                 // the player has been asked once
    public bool beta, earth, beammp;    // beta versions too; BeamNG.Earth and BeamMP ticked
    public string modsAt, driveAt, earthAt, beammpAt;       // what the player had to show: the mods folder, and an .exe each
}

sealed class Places
{
    public const string Steam = "steam://rungameid/284160";         // BeamNG.drive in Steam
    static readonly Regex EarthFile = new Regex(@"^BeamNG\.Earth-(\d.*)\.exe$", RegexOptions.IgnoreCase);       // (its version is in its name)

    public readonly string Own;         // the launcher's own folder
    public readonly Settings Settings;
    readonly Options options;
    readonly string local, roaming;

    public Places(Options options)
    {
        this.options = options;
        local = options.Home != null ? Path.Combine(options.Home, "Local") : Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        roaming = options.Home != null ? Path.Combine(options.Home, "Roaming") : Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        Own = Path.Combine(local, "RodTrip");
        try { Settings = new JavaScriptSerializer().Deserialize<Settings>(File.ReadAllText(Path.Combine(Own, "settings.json"))); }
        catch (Exception) { }           // (none yet, or not readable: begin anew)
        if (Settings == null) Settings = new Settings();
        if (options.Beta) Settings.beta = true;
    }

    public void Save()
    {
        if (options.Dry) return;
        try
        {
            Directory.CreateDirectory(Own);
            File.WriteAllText(Path.Combine(Own, "settings.json"), new JavaScriptSerializer().Serialize(Settings));
        }
        catch (IOException) { }         // (then it's asked again next time)
        catch (UnauthorizedAccessException) { }
    }

    // ------------------------------------------------------------------------------------
    // the mods folder

    /// <summary>What BeamNG.drive notes about itself in %LOCALAPPDATA%\BeamNG\BeamNG.drive.ini: "userFolder", "installPath"; or null.</summary>
    string Ini(string key)
    {
        string file = Path.Combine(local, "BeamNG", "BeamNG.drive.ini");
        if (!File.Exists(file)) return null;
        foreach (string line in File.ReadAllLines(file))
        {
            int at = line.IndexOf('=');
            if (at > 0 && line.Substring(0, at).Trim() == key && line.Substring(at + 1).Trim() != "") return line.Substring(at + 1).Trim();
        }
        return null;
    }

    /// <summary>The mods folder, or null if BeamNG.drive's user folder isn't found: then the player is asked for it.</summary>
    public string Mods()
    {
        if (options.Mods != null) return options.Mods;
        return ModsIn(Ini("userFolder") ?? Path.Combine(local, "BeamNG", "BeamNG.drive")) ?? ModsIn(Settings.modsAt);
    }

    /// <summary>The mods folder in what the player shows: the user folder, its "current", or the mods folder itself.</summary>
    static string ModsIn(string folder)
    {
        if (folder == null) return null;
        if (Directory.Exists(Path.Combine(folder, "current"))) return Path.Combine(folder, "current", "mods");
        if (Directory.Exists(Path.Combine(folder, "mods"))) return Path.Combine(folder, "mods");
        return Path.GetFileName(folder.TrimEnd('\\', '/')).ToLowerInvariant() == "mods" && Directory.Exists(folder) ? folder : null;
    }

    // ------------------------------------------------------------------------------------
    // the programs: an .exe, or null

    /// <summary>BeamNG.drive: through Steam if it's Steam's copy, else its own launcher.</summary>
    public string Drive()
    {
        string install = Ini("installPath");
        if (options.Home == null && (install == null || install.IndexOf("steamapps", StringComparison.OrdinalIgnoreCase) >= 0)
            && Equals(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam\Apps\284160", "Installed", 0), 1)) return Steam;
        return There(Settings.driveAt) ?? (install == null ? null : There(Path.Combine(install, "BeamNG.drive.exe")));
    }

    /// <summary>BeamMP's launcher: where its own installer puts it, where its makers say to put it by hand, and where BeamNG.Earth looks for it.</summary>
    public string BeamMP() { return There(Settings.beammpAt) ?? There(NewBeamMP); }
    public string NewBeamMP { get { return Path.Combine(roaming, "BeamMP-Launcher", "BeamMP-Launcher.exe"); } }

    /// <summary>BeamNG.Earth: the newest one, in the folder the player showed, else in the places people put such a file. (It loads its own updates
    /// into the folder it lies in.)</summary>
    public string Earth()
    {
        string shown = Settings.earthAt == null ? null : Path.GetDirectoryName(Settings.earthAt);
        List<string> found = new List<string>();
        foreach (string folder in new[] { shown }.Concat(EarthFolders()))
        {
            try { if (folder != null && Directory.Exists(folder)) found.AddRange(Directory.GetFiles(folder).Where(f => EarthVersion(f) != null)); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            if (folder == shown && found.Count > 0) break;
        }
        return found.OrderByDescending(f => new VersionNumber(EarthVersion(f))).FirstOrDefault();
    }
    public string NewEarth { get { return Path.Combine(Own, "BeamNG.Earth"); } }

    IEnumerable<string> EarthFolders()
    {
        yield return NewEarth;
        if (options.Home != null)
        {
            yield return Path.Combine(options.Home, "Desktop");
            yield return Path.Combine(options.Home, "Downloads");
            yield break;
        }
        yield return AppDomain.CurrentDomain.BaseDirectory;
        yield return Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
        yield return Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders",
            "{374DE290-123F-4565-9164-39C4925E467B}", null) as string;      // (Downloads, wherever it was moved to)
        foreach (DriveInfo drive in DriveInfo.GetDrives())
        {
            if (drive.DriveType != DriveType.Fixed || !drive.IsReady) continue;
            foreach (string folder in new[] { "BeamNG.Earth", @"Games\BeamNG.Earth", "Games" }) yield return Path.Combine(drive.Name, folder);
        }
    }

    public static string EarthVersion(string exe)
    {
        Match m = EarthFile.Match(Path.GetFileName(exe));
        return m.Success ? m.Groups[1].Value : null;
    }

    public static string FileVersion(string exe) { return FileVersionInfo.GetVersionInfo(exe).FileVersion ?? "Unknown version"; }

    /// <summary>The player shows a folder or a program: remembered, if it's one that is wanted here.</summary>
    public bool Remember(string shown)
    {
        string name = Path.GetFileName(shown);
        if (ModsIn(shown) != null) Settings.modsAt = shown;
        else if (!File.Exists(shown)) return false;
        else if (EarthVersion(shown) != null) Settings.earthAt = shown;
        else if (name.Equals("BeamNG.drive.exe", StringComparison.OrdinalIgnoreCase)) Settings.driveAt = shown;
        else if (name.Equals("BeamMP-Launcher.exe", StringComparison.OrdinalIgnoreCase)) Settings.beammpAt = shown;
        else return false;
        Save();
        return true;
    }

    static string There(string file) { return file != null && File.Exists(file) ? file : null; }
}
