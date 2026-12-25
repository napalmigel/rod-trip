// The terminal: what is drawn, and the keys. Plain letters only (an old console shows no others for sure); what looks like more is color.
// Without a terminal (its output goes into a file or a pipe) the same words come as plain lines.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class Screen
{
    // The mod's orange; the rest are the terminal's own colors, so that it reads on a dark one and on a light one.
    public const string Orange = "38;2;255;102;0", Dim = "90", Red = "91", Bold = "1";
    const string Button = "1;38;2;255;255;255;48;2;218;87;6", BarDone = "48;2;218;87;6", BarRest = "48;2;80;84;86", White = "48;2;240;240;238";
    const int Label = 18, BarWide = 20;

    static bool live, colors;                   // a real terminal; one that knows colors
    static Queue<string> keys;                  // --keys: pressed for the player
    static bool goesOn;                         // the last step's line isn't finished: the next one is written over it
    static string said, doing;                  // the last line; what is being done, for an error
    static uint inputBefore;
    static Encoding codeBefore;

    public static void Open(Options options)
    {
        live = !Console.IsOutputRedirected;
        keys = options.Keys ?? (Console.IsInputRedirected || options.SelfTest != null ? new Queue<string>() : null);
        codeBefore = Console.OutputEncoding;
        if (!live) { Console.SetOut(new System.IO.StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true }); return; }
        Console.OutputEncoding = Encoding.UTF8;                     // (names of folders)
        Console.Title = "Rod Trip";
        Console.CursorVisible = false;
        Console.CancelKeyPress += (o, e) => Close();
        uint mode;
        IntPtr input = GetStdHandle(-10), output = GetStdHandle(-11);
        const uint escapes = 4, quickEdit = 0x40, extended = 0x80;
        colors = GetConsoleMode(output, out mode) && SetConsoleMode(output, mode | escapes);
        // (without "quick edit": there a stray click stops a download until the next key)
        if (GetConsoleMode(input, out inputBefore)) SetConsoleMode(input, inputBefore & ~quickEdit | extended);
    }

    public static void Close()
    {
        if (!live) return;
        Console.CursorVisible = true;
        Console.OutputEncoding = codeBefore;
        if (inputBefore != 0) SetConsoleMode(GetStdHandle(-10), inputBefore);
    }

    static int Wide { get { return live ? Math.Max(40, Math.Min(100, Console.WindowWidth - 1)) : 100; } }
    static int High { get { return live ? Math.Max(10, Console.WindowHeight - 1) : 1000; } }

    // ------------------------------------------------------------------------------------
    // words and colors

    public static string Paint(string color, string text) { return colors ? "\x1b[" + color + "m" + text + "\x1b[0m" : text; }

    /// <summary>The two lines at the top: a float, orange over white, and the name.</summary>
    static IEnumerable<string> Title()
    {
        yield return "";
        yield return "   " + Paint(BarDone, "    ") + "   " + Paint(Bold, "Rod Trip") + Paint(Dim, ("Launcher " + Program.Version).PadLeft(57));
        yield return "   " + Paint(White, "    ") + "   " + Paint(Dim, "Fishing and old cars for BeamNG.drive");
        yield return "";
    }

    /// <summary>A whole page, over what was there.</summary>
    public static void Page(IEnumerable<string> lines)
    {
        List<string> all = Title().Concat(lines).Take(High).ToList();
        if (!live) { foreach (string line in all) Console.WriteLine(line.TrimEnd()); return; }
        StringBuilder page = new StringBuilder();
        if (!colors) Console.Clear();
        Console.SetCursorPosition(0, Console.WindowTop);
        foreach (string line in all) page.Append(line).Append(colors ? "\x1b[K\r\n" : "\r\n");
        Console.Write(page.Append(colors ? "\x1b[J" : ""));
        goesOn = false;
    }

    public static void Clear() { if (live) Console.Clear(); Page(new string[0]); }

    public static string PlayButton(bool here) { return here ? Paint(Button, "   Play   ") : "   " + Paint(Orange, "Play") + "   "; }
    public static string Mark(bool here) { return here ? Paint(Orange, " >  ") : "    "; }
    public static string Keys(params string[] pairs)
    {
        StringBuilder s = new StringBuilder("   ");
        for (int i = 0; i < pairs.Length; i += 2) s.Append(' ').Append(Paint(Orange, pairs[i])).Append(' ').Append(Paint(Dim, pairs[i + 1])).Append("   ");
        return s.ToString();
    }

    /// <summary>A text in lines that fit. first: what stands before it, and as much room before the others.</summary>
    public static IEnumerable<string> Wrap(string text, string first)
    {
        string line = first;
        foreach (string word in text.Split(' '))
        {
            bool begun = line.Length > first.Length;
            if (begun && line.Length + word.Length > Math.Min(Wide, 90)) { yield return line; line = new string(' ', first.Length); begun = false; }
            line += (begun ? " " : "") + word;
        }
        yield return line;
    }

    // ------------------------------------------------------------------------------------
    // the work: a line a step, with its mark: "ok" done, "--" left out, ".." going on, "!!" stopped

    public static void Step(string mark, string label, string text)
    {
        Write(mark, label, Paint(Bold, text), text, false);
    }

    /// <summary>Something that takes its time: its line is written again and again until the next Step.</summary>
    public static void Going(string label, string text, double part = -1)
    {
        doing = label;
        if (!live && part >= 0) return;
        string bar = "";
        if (part >= 0)
        {
            int n = (int)(BarWide * Math.Min(1, part));
            bar = colors ? Paint(BarDone, new string(' ', n)) + Paint(BarRest, new string(' ', BarWide - n)) : new string('#', n).PadRight(BarWide, '.');
            bar += "  ";
        }
        int room = Wide - 8 - Label - (part >= 0 ? BarWide + 2 : 0);
        if (live && text.Length > room) text = text.Substring(0, Math.Max(0, room));
        Write("..", label, bar + text, text, true);
    }

    static void Write(string mark, string label, string line, string plain, bool more)
    {
        if (!live && more && plain == said) return;
        said = plain;
        string start = "   " + Paint(mark == "ok" ? Orange : mark == "!!" ? Red : Dim, mark) + "   " + label.PadRight(Label);
        string rest = !live ? "" : colors ? "\x1b[K" : new string(' ', Math.Max(0, Wide - 8 - Label - plain.Length));
        Console.Write((goesOn ? "\r" : "") + start + line + rest + (live && more ? "" : Console.Out.NewLine));       // (in one piece, or it flickers)
        goesOn = live && more;
        if (!more) doing = null;
    }

    /// <summary>An error: what happened, what helps, and the keys. Returns the one that was pressed.</summary>
    public static ConsoleKey Stop(Trouble trouble, params string[] pairs)
    {
        Step("!!", doing ?? "Stopped", trouble.Message);
        Console.WriteLine(new string(' ', 8 + Label) + trouble.Helps);
        Console.WriteLine();
        return Ask(pairs);
    }

    /// <summary>Waits for one of the keys: "Enter", "Esc", or a letter.</summary>
    public static ConsoleKey Ask(params string[] pairs)
    {
        Console.WriteLine(Keys(pairs));
        Console.WriteLine();
        while (true)
        {
            ConsoleKey key = Key(-1).Value;
            for (int i = 0; i < pairs.Length; i += 2)
                if (key == (pairs[i] == "Enter" ? ConsoleKey.Enter : pairs[i] == "Esc" ? ConsoleKey.Escape : (ConsoleKey)pairs[i][0])) return key;
        }
    }

    // ------------------------------------------------------------------------------------
    // keys

    /// <summary>The next key; null when none came in so many ms. (-1: as long as it takes.) With --keys, or without a keyboard, there comes an Esc
    /// when they're through.</summary>
    public static ConsoleKey? Key(int ms)
    {
        if (keys != null)
        {
            if (keys.Count > 0) return (ConsoleKey)Enum.Parse(typeof(ConsoleKey), keys.Dequeue());
            if (ms >= 0) { Thread.Sleep(Math.Min(ms, 50)); return null; }
            return ConsoleKey.Escape;
        }
        for (Stopwatch t = Stopwatch.StartNew(); !Console.KeyAvailable; Thread.Sleep(20))
            if (ms >= 0 && t.ElapsedMilliseconds >= ms) return null;
        return Console.ReadKey(true).Key;
    }

    /// <summary>Was Esc pressed in the meantime?</summary>
    public static bool Escaped()
    {
        while (keys == null && Console.KeyAvailable) if (Console.ReadKey(true).Key == ConsoleKey.Escape) return true;
        return false;
    }

    /// <summary>A line typed, or a file dragged into the window: that writes its path there. Empty: Esc.</summary>
    public static string Line()
    {
        if (keys != null) return keys.Count > 0 ? keys.Dequeue().TrimStart('=') : "";
        StringBuilder line = new StringBuilder();
        Console.CursorVisible = true;
        while (true)
        {
            ConsoleKeyInfo key = Console.ReadKey(true);
            if (key.Key == ConsoleKey.Escape) line.Clear();
            if (key.Key == ConsoleKey.Escape || key.Key == ConsoleKey.Enter) break;
            if (key.Key == ConsoleKey.Backspace) { if (line.Length > 0) { line.Length--; Console.Write("\b \b"); } }
            else if (key.KeyChar >= ' ') { line.Append(key.KeyChar); Console.Write(key.KeyChar); }
        }
        Console.CursorVisible = false;
        return line.ToString().Trim(' ', '"');
    }

    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
    [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr handle, out uint mode);
    [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr handle, uint mode);
}
