//! Word boundaries (UAX #29, section 4.1.1, Unicode 16.0.0). Tier 0.
//!
//! `State.boundary` decides one position from the text before it, the code point after it and
//! the next code point that rule WB4 does not ignore (WB6, WB7b and WB12 look one further).
//! `Words` walks UTF-8 bytes with it. Neither allocates.

const std = @import("std");
const property = @import("property.zig");
const utf8 = @import("utf8.zig");

const Wb = property.Wb;
const Word = property.Word;

fn ignored(c: Wb) bool {
    return c == .Extend or c == .Format or c == .ZWJ;
}
fn ahletter(c: Wb) bool {
    return c == .ALetter or c == .Hebrew_Letter;
}
fn midNumLetQ(c: Wb) bool {
    return c == .MidNumLet or c == .Single_Quote;
}
fn newline(c: Wb) bool {
    return c == .Newline or c == .CR or c == .LF;
}

/// What the rules need to know about the text before a position.
pub const State = struct {
    /// The code point just before the position, as it is (WB3 to WB3d).
    raw: Word,
    /// The last two code points that WB4 keeps, `e1` nearest (WB5 to WB16).
    e1: Wb,
    e2: Wb = .Other,
    /// The run of kept Regional_Indicator ending at `e1` has odd length (WB15, WB16).
    ri_odd: bool,

    pub fn start(first: Word) State {
        return .{ .raw = first, .e1 = first.wb, .ri_odd = first.wb == .Regional_Indicator };
    }

    /// Is there a boundary between the text so far and `cur`? `next` is the first code point
    /// after `cur` that is not Extend, Format or ZWJ (`.Other` at the end of text). Advances the
    /// state to `cur` either way.
    pub fn boundary(s: *State, cur: Word, next: Wb) bool {
        const r = s.raw.wb;
        const c = cur.wb;
        const e1 = s.e1;
        const e2 = s.e2;
        const brk = if (r == .CR and c == .LF)
            false // WB3
        else if (newline(r) or newline(c))
            true // WB3a, WB3b
        else if (r == .ZWJ and cur.ext_pict)
            false // WB3c
        else if (r == .WSegSpace and c == .WSegSpace)
            false // WB3d
        else if (ignored(c))
            false // WB4
        else if (ahletter(e1) and ahletter(c))
            false // WB5
        else if (ahletter(e1) and (c == .MidLetter or midNumLetQ(c)) and ahletter(next))
            false // WB6
        else if (ahletter(e2) and (e1 == .MidLetter or midNumLetQ(e1)) and ahletter(c))
            false // WB7
        else if (e1 == .Hebrew_Letter and c == .Single_Quote)
            false // WB7a
        else if (e1 == .Hebrew_Letter and c == .Double_Quote and next == .Hebrew_Letter)
            false // WB7b
        else if (e2 == .Hebrew_Letter and e1 == .Double_Quote and c == .Hebrew_Letter)
            false // WB7c
        else if ((e1 == .Numeric or ahletter(e1)) and c == .Numeric)
            false // WB8, WB9
        else if (e1 == .Numeric and ahletter(c))
            false // WB10
        else if (e2 == .Numeric and (e1 == .MidNum or midNumLetQ(e1)) and c == .Numeric)
            false // WB11
        else if (e1 == .Numeric and (c == .MidNum or midNumLetQ(c)) and next == .Numeric)
            false // WB12
        else if (e1 == .Katakana and c == .Katakana)
            false // WB13
        else if ((ahletter(e1) or e1 == .Numeric or e1 == .Katakana or e1 == .ExtendNumLet) and c == .ExtendNumLet)
            false // WB13a
        else if (e1 == .ExtendNumLet and (ahletter(c) or c == .Numeric or c == .Katakana))
            false // WB13b
        else if (e1 == .Regional_Indicator and c == .Regional_Indicator and s.ri_odd)
            false // WB15, WB16
        else
            true; // WB999
        // WB4: Extend, Format and ZWJ join the code point before them, unless that is a newline.
        if (!(ignored(c) and !newline(r) and !newline(e1))) {
            s.ri_odd = c == .Regional_Indicator and !(e1 == .Regional_Indicator and s.ri_odd);
            s.e2 = e1;
            s.e1 = c;
        }
        s.raw = cur;
        return brk;
    }
};

/// Word segments of UTF-8 text. `next` returns the end offset of the next segment; the segment
/// starts where the previous one ended (0 first).
pub const Words = struct {
    text: []const u8,
    pos: usize = 0,
    /// Offset after the last code point folded into `state`.
    scan: usize = 0,
    state: State = undefined,

    // tidy: hot
    pub fn next(it: *Words) ?usize {
        const t = it.text;
        if (it.pos >= t.len) return null;
        if (it.scan == 0) {
            const first = utf8.decode(t, 0);
            it.state = .start(property.word(first.cp));
            it.scan = first.len;
        }
        // The scan offset and the state live in locals for the loop and are stored once on
        // the way out: through `it` the compiler must assume a store may alias `t` (C1).
        var scan = it.scan;
        var state = it.state;
        defer {
            it.scan = scan;
            it.state = state;
        }
        // The first code point after `scan` that WB4 keeps, found once and reused until it is
        // reached: a code point is decoded and looked up once instead of twice (as itself and
        // as `next`). `nextObvious` is the plain version.
        var look: Kept = undefined;
        var have = false;
        while (scan < t.len) {
            const at = scan;
            var cur: Word = undefined;
            // Predictable: false only for the first code point of a call and for Extend,
            // Format and ZWJ.
            if (have and look.start == at) {
                cur = look.word;
                scan = look.end;
                look = keptFrom(t, scan);
            } else {
                // The first code point of this call, or an ignored one before `look` (which
                // stays valid: it was found from an offset at or before this one).
                const d = utf8.decode(t, at);
                scan += d.len;
                cur = property.word(d.cp);
                // Rare: once per call.
                if (!have) {
                    look = keptFrom(t, scan);
                    have = true;
                }
            }
            std.debug.assert(look.start >= scan);
            // The loop's exit: taken once per call, never more.
            if (state.boundary(cur, look.word.wb)) {
                it.pos = at;
                return at;
            }
        }
        it.pos = t.len;
        return t.len;
    }

    /// A code point WB4 keeps and its bytes; `.Other` with `start == end == t.len` past the
    /// end of text.
    const Kept = struct { word: Word, start: usize, end: usize };

    /// The first code point at or after `from` that is not Extend, Format or ZWJ.
    fn keptFrom(t: []const u8, from: usize) Kept {
        var i = from;
        while (i < t.len) {
            const d = utf8.decode(t, i);
            const w = property.word(d.cp);
            if (!ignored(w.wb)) return .{ .word = w, .start = i, .end = i + d.len };
            i += d.len;
        }
        return .{ .word = .{ .wb = .Other, .ext_pict = false }, .start = t.len, .end = t.len };
    }

    /// `next` as the rules read: each position decodes the code point after it and looks for
    /// the kept one after that afresh. The reference `next` is tested against.
    fn nextObvious(it: *Words) ?usize {
        const t = it.text;
        if (it.pos >= t.len) return null;
        if (it.scan == 0) {
            const first = utf8.decode(t, 0);
            it.state = .start(property.word(first.cp));
            it.scan = first.len;
        }
        while (it.scan < t.len) {
            const d = utf8.decode(t, it.scan);
            const at = it.scan;
            // tidy: allow(member-accumulator) the reference version, kept as first written
            it.scan += d.len;
            if (it.state.boundary(property.word(d.cp), nextKept(t, it.scan))) {
                std.debug.assert(at > it.pos); // segments are never empty
                it.pos = at;
                return at;
            }
        }
        it.pos = t.len;
        return t.len;
    }

    fn nextKept(t: []const u8, from: usize) Wb {
        var i = from;
        while (i < t.len) {
            const d = utf8.decode(t, i);
            const c = property.word(d.cp).wb;
            if (!ignored(c)) return c;
            i += d.len;
        }
        return .Other;
    }
};

test Words {
    const text = "Can't stop 3.14, e.g.\u{301} 日本";
    var it = Words{ .text = text };
    var start: usize = 0;
    var words: [16][]const u8 = undefined;
    var n: usize = 0;
    while (it.next()) |e| : (n += 1) {
        words[n] = text[start..e];
        start = e;
    }
    const want = [_][]const u8{ "Can't", " ", "stop", " ", "3.14", ",", " ", "e.g", ".\u{301}", " ", "日", "本" };
    try std.testing.expectEqual(want.len, n);
    for (want, words[0..n]) |a, b| try std.testing.expectEqualStrings(a, b);
}

test "Words.next matches the obvious version" {
    // Every prefix of mixed text with Extend, Format and ZWJ runs, newlines, quotes, numbers,
    // Hebrew and regional indicators: the reused lookahead of `next` against `nextObvious`.
    const text = "Can't a\u{301}\u{200D}\u{301}b 3.14,5 e.g.\u{301} \u{5D0}\"\u{5D1}\r\n" ++
        "\u{1F1E9}\u{1F1EA}\u{1F1EB}" ++
        " \u{65E5}\u{672C} \u{30AB}\u{30BF} \u{200D}\u{1F44D}\u{AD}x_y \u{627}\u{644}";
    for (0..text.len + 1) |n| {
        var fast = Words{ .text = text[0..n] };
        var slow = Words{ .text = text[0..n] };
        var guard: usize = 0;
        while (guard <= n + 1) : (guard += 1) {
            const a = fast.next();
            const b = slow.nextObvious();
            try std.testing.expectEqual(b, a);
            if (a == null) break;
        }
    }
}
