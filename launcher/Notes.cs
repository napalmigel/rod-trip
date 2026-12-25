// A release's notes, made short for the terminal: the headings, and of every point and paragraph the first sentence. Pictures, tables and what's
// about installing by hand are left out; the page on GitHub has all of it.
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

/// <summary>One line of the notes.</summary>
sealed class Note
{
    public char Kind;           // '#' a heading, '-' a point, ' ' a paragraph
    public string Text;
}

static class Notes
{
    static readonly Regex ByHand = new Regex("^(install|update|set it up|known)", RegexOptions.IgnoreCase);
    static readonly Regex Sentence = new Regex(@"^.+?[.!?](?=\s|$)");

    public static List<Note> Short(string markdown)
    {
        List<Note> all = new List<Note>();
        bool code = false, skip = false, open = false;          // (open: the next line goes on with the last one)
        foreach (string raw in markdown.Replace("\r", "").Split('\n'))
        {
            string line = raw.Trim();
            if (line.StartsWith("```")) { code = !code; continue; }
            Match heading = Regex.Match(line, @"^#+\s+(.*)$"), point = Regex.Match(line, @"^([-*+]|\d+\.)\s+(.*)$");
            if (heading.Success)
            {
                skip = ByHand.IsMatch(Plain(heading.Groups[1].Value));
                if (!skip && !line.StartsWith("# ")) all.Add(new Note { Kind = '#', Text = heading.Groups[1].Value });      // (the title stands above)
                open = false;
            }
            else if (code || skip || line == "" || "|!<".IndexOf(line[0]) >= 0 || line.StartsWith("**Install")) open = false;
            else if (point.Success) { all.Add(new Note { Kind = '-', Text = point.Groups[2].Value }); open = true; }
            else if (open) all[all.Count - 1].Text += " " + line;
            else { all.Add(new Note { Kind = ' ', Text = line }); open = true; }
        }
        foreach (Note note in all)
        {
            note.Text = Plain(note.Text);
            Match first = Sentence.Match(note.Text);
            if (first.Success && note.Kind != '#') note.Text = first.Value;
        }
        return all.Where((n, i) => n.Text != "" && (n.Kind != '#' || i + 1 < all.Count && all[i + 1].Kind != '#')).ToList();
    }

    /// <summary>Without links, marks for bold, italics and code, and without emoji: an old terminal can't draw them.</summary>
    static string Plain(string text)
    {
        text = Regex.Replace(text, @"!?\[([^\]]*)\]\([^)]*\)", "$1");
        text = Regex.Replace(text, @"[`*]|</?\w+[^>]*>", "");
        return Regex.Replace(text, @"[\uD800-\uDFFF\u2190-\u2BFF\uFE0F\u200D]", "").Trim();
    }
}
