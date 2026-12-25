// Checks a model's words against the facts and the shape each ask allows (spec/ENGINE.md, The check).
// It proves that every number and day in the words is in the facts. It can't prove the sentence is true.

const limits = { line: 240, review: 1800, talk: 900 };
const numberWords = new Map(Object.entries({
    zero: "0", two: "2", three: "3", four: "4", five: "5", six: "6", seven: "7", eight: "8", nine: "9",
    ten: "10", eleven: "11", twelve: "12", thirteen: "13", fourteen: "14", fifteen: "15", sixteen: "16",
    seventeen: "17", eighteen: "18", nineteen: "19", twenty: "20", thirty: "30", forty: "40", fifty: "50",
    sixty: "60", seventy: "70", eighty: "80", ninety: "90", hundred: "100", thousand: "1000",
    third: "3", fourth: "4", fifth: "5", sixth: "6", seventh: "7", eighth: "8", ninth: "9", tenth: "10",
    eleventh: "11", twelfth: "12", thirteenth: "13", fourteenth: "14", fifteenth: "15", sixteenth: "16",
    seventeenth: "17", eighteenth: "18", nineteenth: "19", twentieth: "20", thirtieth: "30", fortieth: "40",
    fiftieth: "50", sixtieth: "60", seventieth: "70", eightieth: "80", ninetieth: "90", hundredth: "100",
    thousandth: "1000",
    dozen: "12", fortnight: "14", couple: "2", twice: "2", double: "2", thrice: "3", triple: "3",
    quadruple: "4", doubled: "2", tripled: "3", quadrupled: "4",
    // No number says what these are, so the facts have to hold the word itself.
    half: "half", halves: "half", halved: "half", halfway: "half",
    quarter: "quarter", quarters: "quarter", quarterly: "quarter", dozens: "dozens",
    hundreds: "hundreds", thousands: "thousands", million: "million", millions: "million",
    billion: "billion", billions: "billion"
}));
const tens = ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"];
const weekdays = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"];
// The record holds days, never a time of day.
const parts = [
    "morning", "afternoon", "evening", "night", "tonight", "midnight", "noon", "midday", "dawn", "dusk",
    "sunrise", "sunset", "lunchtime", "bedtime", "overnight", "daytime", "nighttime", "weekend", "weeknight",
    "midweek", "hour", "minute", "bed", "breakfast", "lunch", "dinner", "supper"
];
// Read just as they are written, in any case. May is not here: it is a word far more often than a month.
const dayNames = new Map(Object.entries({
    mon: "monday", tue: "tuesday", tues: "tuesday", wed: "wednesday", weds: "wednesday", thu: "thursday",
    thur: "thursday", thurs: "thursday", fri: "friday", sat: "saturday", sun: "sunday",
    january: "january", february: "february", march: "march", april: "april", june: "june", july: "july",
    august: "august", september: "september", october: "october", november: "november", december: "december",
    jan: "january", feb: "february", mar: "march", apr: "april", jun: "june", jul: "july", aug: "august",
    sep: "september", sept: "september", oct: "october", nov: "november", dec: "december",
    christmas: "christmas", xmas: "christmas", easter: "easter", halloween: "halloween",
    thanksgiving: "thanksgiving", yesterday: "yesterday", weekdays: "weekdays", nightly: "night",
    hr: "hour", hrs: "hour", min: "minute", mins: "minute",
    valentine: "valentine", valentines: "valentine", hanukkah: "hanukkah", diwali: "diwali", eid: "eid",
    ramadan: "ramadan", passover: "passover", dashain: "dashain", tihar: "tihar"
}));
// Plain words too, so each is a day only with a capital first letter.
const capitalOnly = new Set(["march", "mar", "wed", "weds", "sat", "sun"]);
const banned = [
    "great job", "good job", "well done", "nice work", "keep it up", "keep going", "you've got this", "you got this",
    "proud", "congrat", "amazing", "awesome", "fresh start", "don't be too hard on yourself", "that's okay",
    "that's ok", "it's okay", "it's ok", "no worries",
    "%", "percent", "score", "grade", "streak",
    "you feel", "you're feeling", "you are feeling", "you must be", "you seem",
    "deprioriti", "miscalibrat", "optimi", "leverage", "robust", "retire a claim",
    "as an ai", "i'm here", "i am here"
];
const advice = ["you should", "you need to", "try to", "make sure", "remember to", "tomorrow"];

// Not a letter or a digit of any script: where a word of its own starts and ends.
const before = "(?<![\\p{L}\\p{N}])";
const after = "(?![\\p{L}\\p{N}])";
// What may stand between a number and its word: a space of any common kind, a tab, a line break
// of either kind, a hyphen or an en dash.
const space = " \\t\\n\\r\\u00a0\\u2009\\u202f";
const joins = `\\-${space}\\u2013`;
const gap = `[${joins},/]{1,3}`;
// Each letter is spelled out in both cases. Asking the pattern to ignore case would also let in
// letters from outside A to Z, such as the Kelvin sign for a k.
const dateBeforeMay = new RegExp(`\\p{Nd}(?:[Ss][Tt]|[Nn][Dd]|[Rr][Dd]|[Tt][Hh])?${gap}(?:[Oo][Ff]${gap})?$`, "u");
const dateAfterMay = new RegExp(`^${gap}(?:[Tt][Hh][Ee]${gap})?\\p{Nd}`, "u");
// A word before May on the same line: `in May`, `last May`. A sentence does not start there.
const wordBeforeMay = /[\p{L}\p{N}][ \t\u00a0\u2009\u202f]{1,3}$/u;
const oclock = "[Oo]'?[Cc][Ll][Oo][Cc][Kk]";
// What follows the digits of a time. `2o'clock` is one too, so o'clock needs no gap before it.
const clockWord = `(?:(?:[AaPp]\\.[Mm]\\.?|[AaPp][Mm]|[Hh](?:\\p{Nd}{2})?)${after}|${oclock})`;
const clocks = new RegExp(
    `\\p{Nd}{1,2}:\\p{Nd}{2}(?:[${joins}]{0,3}${clockWord})?|(?<!\\p{Nd})\\p{Nd}+[${joins}]{0,3}${clockWord}`
        // With no number: `in the a.m.`, `in the PM`. Not `am` in small letters, which is a word.
        + `|${before}(?:[AaPp]\\.[Mm]\\.?|[AP]M|[Pp][Mm])${after}`
        // And `seven o'clock`, where the number is a word.
        + `|${before}${oclock}`,
    "gu"
);
// Days and parts of a day that are written as two words, and what each counts as. After `New Year`
// and `Boxing Day` nothing more is looked at, so `New Year's` is one too.
const twoWords = [
    [`[Nn][Ee][Ww][${joins}]{1,3}[Yy][Ee][Aa][Rr]`, "newyear"],
    [`[Bb][Oo][Xx][Ii][Nn][Gg][${joins}]{1,3}[Dd][Aa][Yy]`, "boxingday"],
    [`[Mm][Ii][Dd][\\u2013-][Ww][Ee][Ee][Kk]`, "midweek"],
    [`[Ww][Ee][Ee][Kk][\\u2013-][Ee][Nn][Dd][Ss]?${after}`, "weekend"]
].map(([source, value]) => [new RegExp(before + source, "gu"), value]);

function plain(text)
{
    return String(text ?? "").replaceAll("’", "'");
}

// Finds each of the names where it stands as a word of its own, the longest first.
function finder(names)
{
    const sorted = [...new Set(names)].filter((name) => name !== "").sort((a, b) => b.length - a.length);
    if (sorted.length === 0) {
        return null;
    }
    const escaped = sorted.map((name) => name.replace(/[\\^$.*+?()[\]{}|/]/g, "\\$&"));
    return new RegExp(`${before}(?:${escaped.join("|")})${after}`, "gu");
}

// What a number word counts as, with or without s, es or ies on the end: thirds is 3, sixes is 6,
// twenties is 20. Null when it is not one.
function numberOf(low)
{
    if (numberWords.has(low)) {
        return numberWords.get(low);
    }
    for (const [end, put] of [["ies", "y"], ["es", ""], ["s", ""]]) {
        const one = low.slice(0, low.length - end.length) + put;
        if (low.endsWith(end) && numberWords.has(one)) {
            return numberWords.get(one);
        }
    }
    return null;
}

// Each number in a text: as written, and what it counts as.
function numbers(text)
{
    const found = [];
    // Digits joined by a comma or a full stop are one number: `2,023` is not a 2 and a 23.
    for (const token of text.match(/\p{Nd}+(?:[.,]\p{Nd}+)*|[\p{No}\p{Nl}]|[A-Za-z]+/gu) ?? []) {
        const low = token.toLowerCase();
        if (/^\p{Nd}/u.test(token)) {
            found.push([token, token.replace(/^0+(?=\p{Nd})/u, "")]);
        } else if (/^[\p{No}\p{Nl}]/u.test(token)) {
            found.push([token, token]);
        } else if (numberOf(low) !== null) {
            found.push([token, numberOf(low)]);
        } else if (low.endsWith("fold") && numberWords.has(low.slice(0, -4))) {
            found.push([token, numberWords.get(low.slice(0, -4))]);
        } else {
            // Tens and a unit run together: twentythree is 20 and 3.
            const ten = tens.find((word) => low.startsWith(word));
            const unit = ten === undefined ? "" : low.slice(ten.length);
            if (ten !== undefined && (["one", "first", "second"].includes(unit) || numberOf(unit) !== null)) {
                found.push([token, numberWords.get(ten)]);
                if (numberOf(unit) !== null) {
                    found.push([token, numberOf(unit)]);
                }
            }
        }
    }
    return found;
}

// What a run of letters counts as, when it is a day, a month, a part of a day or a named day.
function dayValue(token, text, at)
{
    const low = token.toLowerCase();
    if (token === "May" || token === "MAY") {
        const head = text.slice(0, at);
        const dated = dateBeforeMay.test(head) || wordBeforeMay.test(head)
            || dateAfterMay.test(text.slice(at + token.length));
        return dated ? "may" : null;
    }
    if (dayNames.has(low)) {
        return capitalOnly.has(low) && !/^[A-Z]/.test(token) ? null : dayNames.get(low);
    }
    const one = low.endsWith("s") ? low.slice(0, -1) : low;
    return weekdays.includes(one) || parts.includes(one) ? one : null;
}

// Each day word in a text, then each named day of two words, then each time: as written, and what
// it counts as.
function dayWords(text)
{
    const found = [];
    for (const match of text.matchAll(/[A-Za-z]+/g)) {
        const value = dayValue(match[0], text, match.index);
        if (value !== null) {
            found.push([match[0], value]);
        }
    }
    for (const [pattern, value] of twoWords) {
        for (const match of text.matchAll(pattern)) {
            found.push([match[0], value]);
        }
    }
    // A time counts as itself, so `2 am` is not the `2 pm` the person wrote. `2 PM` and `2 p.m.` are.
    for (const match of text.matchAll(clocks)) {
        found.push([match[0], `clock ${match[0].toLowerCase().replace(/[^\p{Nd}a-z:]/gu, "")}`]);
    }
    return found;
}

// The first of `found` that the facts don't hold.
function unknown(found, known)
{
    const values = new Set(known.map(([, value]) => value));
    return found.find(([, value]) => !values.has(value)) ?? null;
}

function shaped(text, ask)
{
    return /[!*#`|]/.test(text)
        || /[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\uFE0F]/u.test(text)
        || /^[ \t]*(?:[-•]|\d+[.)])[ \t]/m.test(text)
        || (ask === "line" && /[\r\n]/.test(text))
        || (text.match(/\?/g) ?? []).length > (ask === "line" ? 1 : 2);
}

export function check(ask, text, facts, names)
{
    const clean = plain(text).trim();
    if (clean === "") {
        return { ok: false, why: "empty" };
    }
    if (clean.length > limits[ask]) {
        return { ok: false, why: "long" };
    }
    const named = names.map(plain);
    if (ask === "line" && !(finder(named.slice(0, 1))?.test(clean) ?? false)) {
        return { ok: false, why: "name" };
    }
    // A name may hold a number, a day or a mark of its own, so it is read as one plain letter,
    // in the facts as well: a habit called "Monday yoga" doesn't put a Monday on record.
    const theirs = finder(named);
    const swap = (words) => (theirs === null ? words : words.replace(theirs, "x"));
    const rest = swap(clean);
    const known = swap(plain(facts));
    if (shaped(rest, ask)) {
        return { ok: false, why: "shape" };
    }
    const low = rest.toLowerCase();
    for (const phrase of ask === "talk" ? banned : [...banned, ...advice]) {
        let from = low.indexOf(phrase);
        while (from !== -1) {
            if (from === 0 || !/[a-z]/.test(low[from - 1])) {
                return { ok: false, why: "banned", what: phrase };
            }
            from = low.indexOf(phrase, from + 1);
        }
    }
    const number = unknown(numbers(rest), numbers(known));
    if (number !== null) {
        return { ok: false, why: "number", what: number[0] };
    }
    const day = unknown(dayWords(rest), dayWords(known));
    if (day !== null) {
        return { ok: false, why: "day", what: day[0] };
    }
    return { ok: true };
}
