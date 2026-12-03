//! Script itemisation: split UTF-8 text into runs of one script, the unit a shaper takes.
//! Tier 0.
//!
//! Common and Inherited characters (spaces, digits, punctuation, combining marks) join the run
//! around them: the run before, or at the start of text the first real script after them. A
//! closing bracket takes the script of its opening bracket (UAX #24 section 5.2, as HarfBuzz and
//! ICU do it), so "abc (αβγ) def" is Latin, Greek, Latin with both brackets Latin.
//! Script_Extensions is not used: a character with several scripts counts as its Script value.

const std = @import("std");
const property = @import("property.zig");
const utf8 = @import("utf8.zig");

const Script = property.Script;

pub const Run = struct { end: usize, script: Script };

pub const Scripts = struct {
    text: []const u8,
    pos: usize = 0,
    /// Open brackets not yet closed, with the script of the run they opened in (null while
    /// that run has seen only Common characters). Deeper nesting than this is not tracked.
    open: [32]Open = undefined,
    depth: usize = 0,

    const Open = struct { want: u21, script: ?Script };

    // tidy: hot
    /// The next run; it starts where the previous one ended (0 first). A text of only Common
    /// characters is one Common run.
    pub fn next(it: *Scripts) ?Run {
        const t = it.text;
        if (it.pos >= t.len) return null;
        var cur: ?Script = null;
        var i = it.pos;
        // The bracket depth lives in a local for the loop and is stored once on the way out:
        // through `it` the compiler must assume a store may alias `t` (C1).
        var depth = it.depth;
        defer it.depth = depth;
        while (i < t.len) {
            const d = utf8.decode(t, i);
            const s = property.script(d.cp);
            // Every paired bracket is Common, Tibetan or Ogham (tested below): other code
            // points skip the binary search of the bracket list.
            const none: property.Bracket = .{ .pair = d.cp, .kind = .none };
            // Predictable within a word: the script changes at its edges, not inside it.
            const b = if (mayBracket(s)) property.bracket(d.cp) else none;
            // Predictable within a word, as above.
            var eff: ?Script = if (s == .Common or s == .Inherited) null else s;
            var match: ?usize = null;
            // Rare: closing brackets only.
            if (b.kind == .close) {
                const want = canonical(d.cp);
                var k = depth;
                while (k > 0) {
                    k -= 1;
                    // Rare: the search runs for closing brackets only.
                    if (it.open[k].want == want) {
                        match = k;
                        // Rare, as above.
                        if (it.open[k].script) |os| eff = os;
                        break;
                    }
                }
            }
            // The loop's exit: taken once per call, never more.
            if (eff != null and cur != null and eff.? != cur.?) break;
            // Rare: once per call, at the run's first character with a real script.
            if (cur == null and eff != null) {
                cur = eff;
                for (it.open[0..depth]) |*o| {
                    // Rare: inside the once-per-call branch above.
                    if (o.script == null) o.script = cur;
                }
            }
            // Rare: closing brackets only.
            if (match) |k| depth = k;
            // Rare: opening brackets only.
            if (b.kind == .open and depth < it.open.len) {
                it.open[depth] = .{ .want = canonical(b.pair), .script = cur };
                depth += 1;
            }
            i += d.len;
        }
        // The first code point always joins the run (`cur` is null until it), so runs are
        // never empty.
        std.debug.assert(i > it.pos);
        std.debug.assert(it.depth <= it.open.len);
        it.pos = i;
        return .{ .end = i, .script = cur orelse .Common };
    }
};

/// Whether a code point of script `s` can be a paired bracket (Bidi_Paired_Bracket_Type).
fn mayBracket(s: Script) bool {
    return s == .Common or s == .Tibetan or s == .Ogham;
}

test mayBracket {
    // The bracket list of BidiBrackets.txt: the gate in `next` drops none of it.
    const tables = @import("unicode_tables");
    for (tables.bracket_cp) |cp| try std.testing.expect(mayBracket(property.script(cp)));
}

fn canonical(cp: u21) u21 {
    return switch (cp) {
        0x2329 => 0x3008,
        0x232A => 0x3009,
        else => cp,
    };
}

test Scripts {
    const text = "12 abc (αβγ) def, Привет!";
    var it = Scripts{ .text = text };
    var got: [8]Run = undefined;
    var n: usize = 0;
    while (it.next()) |r| : (n += 1) got[n] = r;
    const greek = std.mem.indexOf(u8, text, "α").?;
    const close = std.mem.indexOf(u8, text, ")").?;
    const cyr = std.mem.indexOf(u8, text, "П").?;
    try std.testing.expectEqualSlices(Run, &.{
        .{ .end = greek, .script = .Latin },
        .{ .end = close, .script = .Greek },
        .{ .end = cyr, .script = .Latin },
        .{ .end = text.len, .script = .Cyrillic },
    }, got[0..n]);
}
