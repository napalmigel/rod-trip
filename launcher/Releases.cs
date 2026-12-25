// The network. Everything the launcher asks for goes through Web.Open below, and that refuses every address but GitHub's.
// Nothing is sent but the request itself: no name, no number, no word about this PC.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

/// <summary>A file attached to a release.</summary>
sealed class Asset
{
    public string Name, Url;
    public long Size;
    public string Sha256;       // as GitHub worked it out when the file was uploaded, or null if it doesn't say
}

/// <summary>A version, as published on GitHub.</summary>
sealed class Release
{
    public string Tag, Version, Title, Page, Notes;
    public bool Beta;           // a pre-release
    public Asset File;          // what is wanted of it: the mod, or the program
    public Asset Launcher;      // a launcher of ours that came with it, or null
    public VersionNumber Number;
}

/// <summary>A version that can be compared: 0.4.0-alpha.1, 0.4.0-alpha.2, 0.4.0-beta.1, 0.4.0, 0.4.1.</summary>
sealed class VersionNumber : IComparable<VersionNumber>
{
    readonly string[] numbers, label;

    public VersionNumber(string text)
    {
        string[] halves = text.TrimStart('v').Split(new[] { '-' }, 2);
        numbers = halves[0].Split('.');
        label = halves.Length > 1 ? halves[1].Split('.', '-') : null;
    }

    public int CompareTo(VersionNumber other)
    {
        int c = Compare(numbers, other.numbers);
        if (c != 0 || label == null && other.label == null) return c;
        if (label == null || other.label == null) return label == null ? 1 : -1;     // (the finished one comes after its betas)
        return Compare(label, other.label);
    }

    static int Compare(string[] a, string[] b)
    {
        for (int i = 0; i < Math.Min(a.Length, b.Length); i++)
        {
            int x, y;
            bool xs = int.TryParse(a[i], out x), ys = int.TryParse(b[i], out y);
            int c = xs && ys ? x.CompareTo(y) : xs != ys ? (xs ? -1 : 1) : string.CompareOrdinal(a[i], b[i]);
            if (c != 0) return c;
        }
        return a.Length.CompareTo(b.Length);
    }
}

sealed class Web
{
    public const string Github = "https://api.github.com";
    const int Patience = 20000;         // ms without a word from the server before it counts as gone

    public readonly string Api;
    readonly Uri test;                  // (--api: a test's own server, and then only that one)

    public Web(string api)
    {
        Api = api ?? Github;
        test = api == null ? null : new Uri(api);
    }

    /// <summary>The only addresses there are: GitHub's.</summary>
    bool Allowed(Uri to)
    {
        if (test != null) return to.Authority == test.Authority;
        return to.Scheme == "https" && (to.Host == "github.com" || to.Host == "api.github.com" || to.Host.EndsWith(".githubusercontent.com"));
    }

    /// <summary>Asks for an address, and goes along when GitHub sends it on to another one of its own. etag: the answer may be 304, "as before".
    /// from: the answer may be 206, the rest of a file from that byte on.</summary>
    public HttpWebResponse Open(string address, string etag = null, long from = 0)
    {
        Uri at = new Uri(address);
        for (int hops = 0; hops < 6; hops++)
        {
            if (!Allowed(at)) throw new Trouble("Not GitHub's address, refused: " + at.Host, "Nothing changed.");
            HttpWebRequest request = WebRequest.CreateHttp(at);
            request.UserAgent = "RodTripLauncher";          // (GitHub wants one)
            request.AllowAutoRedirect = false;
            request.Timeout = request.ReadWriteTimeout = Patience;
            if (etag != null) request.Headers["If-None-Match"] = etag;
            if (from > 0) request.AddRange(from);
            HttpWebResponse answer;
            try { answer = (HttpWebResponse)request.GetResponse(); }
            catch (WebException e)
            {
                answer = e.Response as HttpWebResponse;
                if (answer == null || answer.StatusCode != HttpStatusCode.NotModified) throw;
            }
            string on = answer.Headers["Location"];
            if (on == null) return answer;
            answer.Close();
            at = new Uri(at, on);
        }
        throw new WebException("Sent on too often");
    }

    /// <summary>What a failed question means for the player.</summary>
    public static Trouble Say(WebException e)
    {
        HttpWebResponse answer = e.Response as HttpWebResponse;
        if (answer == null) return new Trouble("No connection to GitHub", "Check the internet, then try again.");
        long again;
        if (answer.Headers["X-RateLimit-Remaining"] == "0" && long.TryParse(answer.Headers["X-RateLimit-Reset"], out again))
            return new Trouble("GitHub's hourly limit", "Try again at " + DateTimeOffset.FromUnixTimeSeconds(again).LocalDateTime.ToShortTimeString() + ".");
        return new Trouble("GitHub trouble (" + (int)answer.StatusCode + ")", "Try again later.");
    }
}

/// <summary>The releases of one project. GitHub's last answer is kept in the launcher's folder: without a connection it still knows which version is
/// in, and GitHub only sends the list again when it has changed (it allows 60 questions an hour).</summary>
sealed class Project
{
    public List<Release> All = new List<Release>();
    public Trouble Trouble;             // why the last question had no answer, or null
    readonly Web web;
    readonly string address, kept;
    readonly Regex file;
    string etag;

    /// <summary>which: "releases", or "releases/latest" for the one its makers call the latest. file: the name of what is wanted of it.</summary>
    public Project(Web web, string own, string name, string which, string file)
    {
        this.web = web;
        this.file = new Regex(file);
        address = web.Api + "/repos/" + name + "/" + which;
        kept = Path.Combine(own, name.Substring(name.IndexOf('/') + 1) + ".json");
        try
        {
            string[] text = File.ReadAllText(kept).Split(new[] { '\n' }, 3);       // (whose list, its etag, the list)
            if (text[0] != address) return;
            All = Read(text[2]);
            etag = text[1];
        }
        catch (Exception) { }           // (none yet, or damaged: GitHub will send it)
    }

    /// <summary>Asks GitHub for the list. What was remembered stays if that fails. keep: for the next time.</summary>
    public void Ask(bool keep)
    {
        Trouble = null;
        try
        {
            using (HttpWebResponse answer = web.Open(address, etag))
            {
                if (answer.StatusCode == HttpStatusCode.NotModified) return;
                string text = new StreamReader(answer.GetResponseStream(), Encoding.UTF8).ReadToEnd();
                All = Read(text);
                if (keep) Keep(address + "\n" + answer.Headers["ETag"] + "\n" + text);
            }
        }
        catch (Trouble trouble) { Trouble = trouble; }
        catch (WebException e) { Trouble = Web.Say(e); }
        catch (IOException) { Trouble = new Trouble("No connection to GitHub", "Check the internet, then try again."); }
        catch (InvalidDataException) { Trouble = new Trouble("GitHub's answer can't be read", "Try again later."); }
    }

    void Keep(string text)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(kept));
            File.WriteAllText(kept, text);
        }
        catch (IOException) { }                         // (not kept, but known)
        catch (UnauthorizedAccessException) { }
    }

    /// <summary>The newest version: of the finished ones, or of all; or null.</summary>
    public Release Newest(bool beta) { return All.Where(r => beta || !r.Beta).OrderByDescending(r => r.Number).FirstOrDefault(); }

    /// <summary>Which version a file is, by its SHA-256; null: none of them.</summary>
    public Release WithHash(string sha256) { return sha256 == null ? null : All.FirstOrDefault(r => r.File.Sha256 == sha256); }

    /// <summary>The version of a launcher that came with a newer release than this one, or null. (Which one it is stands in launcher/version.txt of
    /// the same tag.)</summary>
    public string NewerLauncher(bool beta, string me)
    {
        Release with = All.Where(r => r.Launcher != null && (beta || !r.Beta)).OrderByDescending(r => r.Number).FirstOrDefault();
        if (with == null || with.Launcher.Sha256 == me) return null;
        string raw = web.Api == Web.Github ? "https://raw.githubusercontent.com" : web.Api;
        try
        {
            using (HttpWebResponse answer = web.Open(raw + "/napalmigel/rod-trip/" + with.Tag + "/launcher/version.txt"))
            {
                string version = new StreamReader(answer.GetResponseStream()).ReadLine() ?? "";
                return Regex.IsMatch(version, @"^\d+\.\d+\.\d+$") && new VersionNumber(version).CompareTo(new VersionNumber(Program.Version)) > 0 ? version : null;
            }
        }
        catch (WebException) { return null; }
        catch (IOException) { return null; }
    }

    // ------------------------------------------------------------------------------------

    List<Release> Read(string json)
    {
        object read;
        try { read = new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.DeserializeObject(json); }
        catch (ArgumentException) { throw new InvalidDataException(); }
        List<Release> all = new List<Release>();
        foreach (Dictionary<string, object> r in (read as object[] ?? new[] { read }).OfType<Dictionary<string, object>>())
        {
            List<Asset> assets = (Value(r, "assets") as object[] ?? new object[0]).OfType<Dictionary<string, object>>().Select(ReadAsset).ToList();
            Release release = new Release { Tag = Text(r, "tag_name"), Page = Text(r, "html_url"), Notes = Text(r, "body"), Beta = Equals(Value(r, "prerelease"), true) };
            release.File = assets.FirstOrDefault(a => file.IsMatch(a.Name));
            release.Launcher = assets.FirstOrDefault(a => a.Name == "RodTripLauncher.exe");
            if (release.File == null || !Regex.IsMatch(release.Tag, @"^v\d+(\.\d+)*(-[\w.-]+)?$") || Equals(Value(r, "draft"), true)) continue;
            release.Version = release.Tag.Substring(1);
            release.Number = new VersionNumber(release.Version);
            string name = Text(r, "name"), title = name.Substring(name.IndexOf(": ") + 1).Trim();      // ("0.4.0-beta.1: Where do you begin?")
            release.Title = title == "" ? release.Version : char.ToUpperInvariant(title[0]) + title.Substring(1);
            all.Add(release);
        }
        return all;
    }

    static Asset ReadAsset(Dictionary<string, object> a)
    {
        Match digest = Regex.Match(Text(a, "digest"), "^sha256:([0-9a-fA-F]{64})$");
        return new Asset
        {
            Name = Text(a, "name"), Url = Text(a, "browser_download_url"), Size = Convert.ToInt64(Value(a, "size") ?? 0),
            Sha256 = digest.Success ? digest.Groups[1].Value.ToLowerInvariant() : null
        };
    }

    static object Value(Dictionary<string, object> d, string key) { object v; return d.TryGetValue(key, out v) ? v : null; }
    static string Text(Dictionary<string, object> d, string key) { return Value(d, key) as string ?? ""; }
}
