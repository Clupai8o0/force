package com.clupai.force.engine.core

// JavaScript trims this exact set, including the byte order mark.
internal fun String.jsTrim(): String = trim {
    it in '\u0009'..'\u000D' || it == ' ' || it == '\u00A0' || it == '\u1680' ||
        it in '\u2000'..'\u200A' || it == '\u2028' || it == '\u2029' || it == '\u202F' ||
        it == '\u205F' || it == '\u3000' || it == '\uFEFF'
}

data class CheckResult(val ok: Boolean, val why: String? = null, val what: String? = null)

// Each number and day must be in the facts. This can't prove the sentence is true.
object Check {
    private val limits = mapOf("line" to 240, "review" to 1800, "talk" to 900)
    private val numberWords = mapOf(
        "zero" to "0", "two" to "2", "three" to "3", "four" to "4", "five" to "5", "six" to "6", "seven" to "7", "eight" to "8", "nine" to "9",
        "ten" to "10", "eleven" to "11", "twelve" to "12", "thirteen" to "13", "fourteen" to "14", "fifteen" to "15", "sixteen" to "16",
        "seventeen" to "17", "eighteen" to "18", "nineteen" to "19", "twenty" to "20", "thirty" to "30", "forty" to "40", "fifty" to "50",
        "sixty" to "60", "seventy" to "70", "eighty" to "80", "ninety" to "90", "hundred" to "100", "thousand" to "1000",
        "third" to "3", "fourth" to "4", "fifth" to "5", "sixth" to "6", "seventh" to "7", "eighth" to "8", "ninth" to "9", "tenth" to "10",
        "eleventh" to "11", "twelfth" to "12", "thirteenth" to "13", "fourteenth" to "14", "fifteenth" to "15", "sixteenth" to "16",
        "seventeenth" to "17", "eighteenth" to "18", "nineteenth" to "19", "twentieth" to "20", "thirtieth" to "30", "fortieth" to "40",
        "fiftieth" to "50", "sixtieth" to "60", "seventieth" to "70", "eightieth" to "80", "ninetieth" to "90", "hundredth" to "100",
        "thousandth" to "1000",
        "dozen" to "12", "fortnight" to "14", "couple" to "2", "twice" to "2", "double" to "2", "thrice" to "3", "triple" to "3",
        "quadruple" to "4", "doubled" to "2", "tripled" to "3", "quadrupled" to "4",
        // No number says what these are, so the facts have to hold the word itself.
        "half" to "half", "halves" to "half", "halved" to "half", "halfway" to "half",
        "quarter" to "quarter", "quarters" to "quarter", "quarterly" to "quarter", "dozens" to "dozens",
        "hundreds" to "hundreds", "thousands" to "thousands", "million" to "million", "millions" to "million",
        "billion" to "billion", "billions" to "billion",
    )
    private val tens = listOf("twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")
    private val weekdays = setOf("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")
    private val parts = setOf(
        "morning", "afternoon", "evening", "night", "tonight", "midnight", "noon", "midday", "dawn", "dusk",
        "sunrise", "sunset", "lunchtime", "bedtime", "overnight", "daytime", "nighttime", "weekend", "weeknight",
        "midweek", "hour", "minute", "bed", "breakfast", "lunch", "dinner", "supper",
    )

    // May is a word far more often than a month.
    private val dayNames = mapOf(
        "mon" to "monday", "tue" to "tuesday", "tues" to "tuesday", "wed" to "wednesday", "weds" to "wednesday", "thu" to "thursday",
        "thur" to "thursday", "thurs" to "thursday", "fri" to "friday", "sat" to "saturday", "sun" to "sunday",
        "january" to "january", "february" to "february", "march" to "march", "april" to "april", "june" to "june", "july" to "july",
        "august" to "august", "september" to "september", "october" to "october", "november" to "november", "december" to "december",
        "jan" to "january", "feb" to "february", "mar" to "march", "apr" to "april", "jun" to "june", "jul" to "july", "aug" to "august",
        "sep" to "september", "sept" to "september", "oct" to "october", "nov" to "november", "dec" to "december",
        "christmas" to "christmas", "xmas" to "christmas", "easter" to "easter", "halloween" to "halloween",
        "thanksgiving" to "thanksgiving", "yesterday" to "yesterday", "weekdays" to "weekdays", "nightly" to "night",
        "hr" to "hour", "hrs" to "hour", "min" to "minute", "mins" to "minute",
        "valentine" to "valentine", "valentines" to "valentine", "hanukkah" to "hanukkah", "diwali" to "diwali", "eid" to "eid",
        "ramadan" to "ramadan", "passover" to "passover", "dashain" to "dashain", "tihar" to "tihar",
    )
    private val capitalOnly = setOf("march", "mar", "wed", "weds", "sat", "sun")
    private val banned = listOf(
        "great job", "good job", "well done", "nice work", "keep it up", "keep going", "you've got this", "you got this",
        "proud", "congrat", "amazing", "awesome", "fresh start", "don't be too hard on yourself", "that's okay",
        "that's ok", "it's okay", "it's ok", "no worries",
        "%", "percent", "score", "grade", "streak",
        "you feel", "you're feeling", "you are feeling", "you must be", "you seem",
        "deprioriti", "miscalibrat", "optimi", "leverage", "robust", "retire a claim",
        "as an ai", "i'm here", "i am here",
    )
    private val advice = listOf("you should", "you need to", "try to", "make sure", "remember to", "tomorrow")

    // Keep the Unicode classes on older phones in step with the reference. These ranges were
    // added after Unicode 13, found by comparing the JDK 17 and Node 26 character categories.
    private const val NEW_DIGITS = """\x{10D40}-\x{10D49}\x{116D0}-\x{116E3}\x{11BF0}-\x{11BF9}\x{11DE0}-\x{11DE9}\x{11F50}-\x{11F59}""" +
        """\x{16130}-\x{16139}\x{16AC0}-\x{16AC9}\x{16D70}-\x{16D79}\x{1CCF0}-\x{1CCF9}\x{1E4F0}-\x{1E4F9}""" +
        """\x{1E5F1}-\x{1E5FA}"""
    private const val NEW_NUMBERS = """\x{16FF4}-\x{16FF6}\x{1D2C0}-\x{1D2D3}"""
    private const val NEW_LETTERS = """\x{870}-\x{887}\x{889}-\x{88F}\x{8B5}\x{8C8}-\x{8C9}\x{C5C}-\x{C5D}\x{CDC}-\x{CDD}\x{170D}\x{171F}""" +
        """\x{1B4C}\x{1C89}-\x{1C8A}\x{2C2F}\x{2C5F}\x{9FFD}-\x{9FFF}\x{A7C0}-\x{A7C1}\x{A7CB}-\x{A7DC}""" +
        """\x{A7F1}-\x{A7F4}\x{10570}-\x{1057A}\x{1057C}-\x{1058A}\x{1058C}-\x{10592}\x{10594}-\x{10595}""" +
        """\x{10597}-\x{105A1}\x{105A3}-\x{105B1}\x{105B3}-\x{105B9}\x{105BB}-\x{105BC}\x{105C0}-\x{105F3}""" +
        """\x{10780}-\x{10785}\x{10787}-\x{107B0}\x{107B2}-\x{107BA}\x{10940}-\x{10959}\x{10D4A}-\x{10D65}""" +
        """\x{10D6F}-\x{10D85}\x{10EC2}-\x{10EC7}\x{10F70}-\x{10F81}\x{11071}-\x{11072}\x{11075}""" +
        """\x{1123F}-\x{11240}\x{11380}-\x{11389}\x{1138B}\x{1138E}\x{11390}-\x{113B5}\x{113B7}\x{113D1}""" +
        """\x{113D3}\x{11740}-\x{11746}\x{11AB0}-\x{11ABF}\x{11BC0}-\x{11BE0}\x{11DB0}-\x{11DDB}\x{11F02}""" +
        """\x{11F04}-\x{11F10}\x{11F12}-\x{11F33}\x{12F90}-\x{12FF0}\x{1342F}\x{13441}-\x{13446}""" +
        """\x{13460}-\x{143FA}\x{16100}-\x{1611D}\x{16A70}-\x{16ABE}\x{16D40}-\x{16D6C}\x{16EA0}-\x{16EB8}""" +
        """\x{16EBB}-\x{16ED3}\x{16FF2}-\x{16FF3}\x{187F8}-\x{187FF}\x{18CFF}\x{18D09}-\x{18D1E}""" +
        """\x{18D80}-\x{18DF2}\x{1AFF0}-\x{1AFF3}\x{1AFF5}-\x{1AFFB}\x{1AFFD}-\x{1AFFE}\x{1B11F}-\x{1B122}""" +
        """\x{1B132}\x{1B155}\x{1DF00}-\x{1DF1E}\x{1DF25}-\x{1DF2A}\x{1E030}-\x{1E06D}\x{1E290}-\x{1E2AD}""" +
        """\x{1E4D0}-\x{1E4EB}\x{1E5D0}-\x{1E5ED}\x{1E5F0}\x{1E6C0}-\x{1E6DE}\x{1E6E0}-\x{1E6E2}""" +
        """\x{1E6E4}-\x{1E6E5}\x{1E6E7}-\x{1E6ED}\x{1E6F0}-\x{1E6F4}\x{1E6FE}-\x{1E6FF}\x{1E7E0}-\x{1E7E6}""" +
        """\x{1E7E8}-\x{1E7EB}\x{1E7ED}-\x{1E7EE}\x{1E7F0}-\x{1E7FE}\x{2A6DE}-\x{2A6DF}\x{2B735}-\x{2B73F}""" +
        """\x{2CEA2}-\x{2CEAD}\x{2EBF0}-\x{2EE5D}\x{31350}-\x{33479}"""
    private const val DIGIT = """[\p{Nd}$NEW_DIGITS]"""
    private const val WORD = """[\p{L}\p{N}$NEW_LETTERS$NEW_DIGITS$NEW_NUMBERS]"""

    // Let the JVM look back two UTF-16 units so it sees a preceding supplementary letter or digit.
    private const val BEFORE = """(?<!$WORD{1,2})"""
    private const val AFTER = """(?!$WORD)"""
    private const val JOINS = """\- \t\n\r\u00a0\u2009\u202f\u2013"""
    private const val GAP = "[$JOINS,/]{1,3}"

    // Spelling out both cases keeps letters outside A to Z, such as the Kelvin sign, out.
    private val dateBeforeMay = Regex("""$DIGIT(?:[Ss][Tt]|[Nn][Dd]|[Rr][Dd]|[Tt][Hh])?$GAP(?:[Oo][Ff]$GAP)?\z""")
    private val dateAfterMay = Regex("""^$GAP(?:[Tt][Hh][Ee]$GAP)?$DIGIT""")
    private val wordBeforeMay = Regex("""$WORD[ \t\u00a0\u2009\u202f]{1,3}\z""")

    private const val OCLOCK = "[Oo]'?[Cc][Ll][Oo][Cc][Kk]"
    private const val CLOCK_WORD = """(?:(?:[AaPp]\.[Mm]\.?|[AaPp][Mm]|[Hh](?:$DIGIT{2})?)$AFTER|$OCLOCK)"""
    private val clocks = Regex(
        """$DIGIT{1,2}:$DIGIT{2}(?:[$JOINS]{0,3}$CLOCK_WORD)?|(?<!$DIGIT{1,2})$DIGIT+[$JOINS]{0,3}$CLOCK_WORD""" +
            """|$BEFORE(?:[AaPp]\.[Mm]\.?|[AP]M|[Pp][Mm])$AFTER|$BEFORE$OCLOCK""",
    )
    private val clockMarks = Regex("""[^\p{Nd}${NEW_DIGITS}a-z:]""")
    private val twoWords = listOf(
        Regex("$BEFORE[Nn][Ee][Ww][$JOINS]{1,3}[Yy][Ee][Aa][Rr]") to "newyear",
        Regex("$BEFORE[Bb][Oo][Xx][Ii][Nn][Gg][$JOINS]{1,3}[Dd][Aa][Yy]") to "boxingday",
        Regex("$BEFORE[Mm][Ii][Dd][\u2013-][Ww][Ee][Ee][Kk]") to "midweek",
        Regex("$BEFORE[Ww][Ee][Ee][Kk][\u2013-][Ee][Nn][Dd][Ss]?$AFTER") to "weekend",
    )
    private val words = Regex("[A-Za-z]+")
    private val tokens = Regex("""$DIGIT+(?:[.,]$DIGIT+)*+|[\p{No}\p{Nl}$NEW_NUMBERS]|[A-Za-z]+""")
    private val leadingZeros = Regex("""^0+(?=$DIGIT)""")
    private val listStart = Regex("""^[ \t]*(?:[-•]|[0-9]+[.)])[ \t]""")

    private fun plain(text: String?): String = text.orEmpty().replace('’', '\'')

    // Match once from left to right, taking the longest whole name at each position.
    private fun finder(names: List<String>): Regex? {
        val sorted = names.distinct().filter { it.isNotEmpty() }.sortedByDescending { it.length }
        if (sorted.isEmpty()) {
            return null
        }
        val alternatives = sorted.joinToString("|") { Regex.escape(it) }
        return Regex("$BEFORE(?:$alternatives)$AFTER")
    }

    private fun numberOf(word: String): String? {
        numberWords[word]?.let { return it }
        if (word.endsWith("ies")) {
            numberWords[word.dropLast(3) + "y"]?.let { return it }
        }
        if (word.endsWith("es")) {
            numberWords[word.dropLast(2)]?.let { return it }
        }
        return if (word.endsWith("s")) numberWords[word.dropLast(1)] else null
    }

    private data class Token(val written: String, val value: String)

    private fun numbers(text: String): List<Token> = buildList {
        for (match in tokens.findAll(text)) {
            val token = match.value
            // Only the words are ASCII. Keep other number signs and joined digits as written.
            if (token.first() !in 'A'..'Z' && token.first() !in 'a'..'z') {
                add(Token(token, token.replaceFirst(leadingZeros, "")))
                continue
            }
            val low = token.lowercase()
            val number = numberOf(low) ?: if (low.endsWith("fold")) numberWords[low.dropLast(4)] else null
            if (number != null) {
                add(Token(token, number))
                continue
            }
            // Tens and a unit run together: twentythree is 20 and 3.
            val ten = tens.firstOrNull { low.startsWith(it) } ?: continue
            val unit = low.drop(ten.length)
            val value = numberOf(unit)
            if (value != null || unit == "one" || unit == "first" || unit == "second") {
                add(Token(token, numberWords.getValue(ten)))
                if (value != null) {
                    add(Token(token, value))
                }
            }
        }
    }

    private fun dayValue(token: String, text: String, at: Int): String? {
        if (token == "May" || token == "MAY") {
            val head = text.substring(0, at)
            val dated = dateBeforeMay.containsMatchIn(head) || wordBeforeMay.containsMatchIn(head) ||
                dateAfterMay.containsMatchIn(text.substring(at + token.length))
            return if (dated) "may" else null
        }
        val low = token.lowercase()
        if (low in dayNames) {
            return if (low in capitalOnly && token.first() !in 'A'..'Z') null else dayNames[low]
        }
        val one = low.removeSuffix("s")
        return one.takeIf { it in weekdays || it in parts }
    }

    // Check single words first, then two-word names in rule order, then times.
    private fun dayWords(text: String): List<Token> = buildList {
        for (match in words.findAll(text)) {
            val value = dayValue(match.value, text, match.range.first) ?: continue
            add(Token(match.value, value))
        }
        for ((pattern, value) in twoWords) {
            for (match in pattern.findAll(text)) {
                add(Token(match.value, value))
            }
        }
        for (match in clocks.findAll(text)) {
            val time = match.value.lowercase().replace(clockMarks, "")
            add(Token(match.value, "clock $time"))
        }
    }

    private fun unknown(found: List<Token>, known: List<Token>): String? {
        val values = known.mapTo(mutableSetOf()) { it.value }
        return found.firstOrNull { it.value !in values }?.written
    }

    private fun shaped(text: String, ask: String): Boolean {
        val line = ask == "line"
        val limit = if (line) 1 else 2
        return text.any { it in "!*#`|" } ||
            text.codePoints().anyMatch {
                it in 0x1F000..0x1FAFF || it in 0x2600..0x27BF || it in 0x2B00..0x2BFF || it == 0xFE0F
            } ||
            text.split('\n', '\r', '\u2028', '\u2029').any { listStart.containsMatchIn(it) } ||
            (line && ('\r' in text || '\n' in text)) || text.count { it == '?' } > limit
    }

    fun check(ask: String, text: String?, facts: String?, names: List<String>): CheckResult {
        val clean = plain(text).jsTrim()
        if (clean.isEmpty()) {
            return CheckResult(false, "empty")
        }
        if (clean.length > (limits[ask] ?: Int.MAX_VALUE)) {
            return CheckResult(false, "long")
        }
        val named = names.map(::plain)
        if (ask == "line" && finder(named.take(1))?.containsMatchIn(clean) != true) {
            return CheckResult(false, "name")
        }
        // Mask names in both places. A habit called "Monday yoga" doesn't put a Monday on record.
        val theirs = finder(named)
        fun swap(words: String): String = theirs?.replace(words, "x") ?: words
        val rest = swap(clean)
        if (shaped(rest, ask)) {
            return CheckResult(false, "shape")
        }
        val low = rest.lowercase()
        for (phrase in if (ask == "talk") banned else banned + advice) {
            var from = low.indexOf(phrase)
            while (from != -1) {
                if (from == 0 || low[from - 1] !in 'a'..'z') {
                    return CheckResult(false, "banned", phrase)
                }
                from = low.indexOf(phrase, from + 1)
            }
        }
        val known = swap(plain(facts))
        unknown(numbers(rest), numbers(known))?.let { return CheckResult(false, "number", it) }
        unknown(dayWords(rest), dayWords(known))?.let { return CheckResult(false, "day", it) }
        return CheckResult(true)
    }
}
