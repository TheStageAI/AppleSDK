// Step 4 of the tutorial: read numbers with plain code.
//
// Runs on the text after the LLM (Step 3), which leaves every digit as
// written. Each rule turns one kind of number into the words a
// newsreader says, so the same digits are always read the same way.
// The words are English; for another language, change the words and
// the order of the rules, not the code around them.
import Foundation

func say_numbers(_ text: String) -> String {
    var t = text
    // phone numbers: "+47 22 33 44 55", digit by digit, in groups
    t = replace(t, #"\+\d{1,3}(?: \d{2,4}){2,}"#) { m in
        let groups = m[0].dropFirst().split(separator: " ")
        let said = groups.map { digits(String($0)) }
        return "plus " + said.joined(separator: ", ")
    }
    // money: "€1,284,500", "€8", "A$2", "$4.50"
    t = replace(t, #"(A\$|US\$|C\$|NZ\$|[€$£])("# + number + ")") { m in
        money(m[2], m[1])
    }
    // times and time ranges: "10:00–16:30", "9:30"
    t = replace(t, #"\b(\d{1,2}):(\d{2})\s*[–-]\s*(\d{1,2}):(\d{2})\b"#) {
        m in
        clock(m[1], m[2]) + " to " + clock(m[3], m[4])
    }
    // "08:16am", "9:30 p.m.", "10:00 AM"
    t = replace(t, #"\b(\d{1,2}):(\d{2}) ?([aApP])\.?[mM]\b\.?"#) { m in
        clock(m[1], m[2]) + (m[3].lowercased() == "a" ? " a.m." : " p.m.")
    }
    t = replace(t, #"\b(\d{1,2}):(\d{2})\b"#) { m in
        clock(m[1], m[2])
    }
    // year ranges: "1931–1968"
    t = replace(t, #"\b(1[1-9]\d\d|20\d\d)\s*[–-]\s*(1[1-9]\d\d|20\d\d)\b"#) {
        m in
        year(Int(m[1])!) + " to " + year(Int(m[2])!)
    }
    // dates: "2 March", "May 1"
    t = replace(t, #"\b(\d{1,2}) ("# + months + #")\b"#) { m in
        "the " + ordinal(Int(m[1])!) + " of " + m[2]
    }
    t = replace(t, "\\b(" + months + #") (\d{1,2})\b(?!\d)"#) { m in
        m[1] + " " + ordinal(Int(m[2])!)
    }
    // ordinals: "98th", "1st", "22nd"
    t = replace(t, #"\b(\d{1,4})(st|nd|rd|th)\b"#) { m in
        ordinal(Int(m[1])!)
    }
    // years after a month or a preposition: "in 1872", "January 1953"
    let before = months + "|in|since|from|until|to|by|of"
    t = replace(
        t,
        "\\b(" + before + #")( |, )(1[1-9]\d\d|20\d\d)\b(?![\d,.]\d)"#
    ) { m in
        m[1] + m[2] + year(Int(m[3])!)
    }
    // percentages: "18%"
    t = replace(t, "(" + number + #")\s?%"#) { m in
        cardinal(m[1]) + " percent"
    }
    // a number and a unit: "37 km", "250 W"
    let unit_names = units.keys.sorted { $0.count > $1.count }
        .map { NSRegularExpression.escapedPattern(for: $0) }
        .joined(separator: "|")
    t = replace(t, "(" + number + ") ?(" + unit_names + #")(?![\w/])"#) {
        m in
        let (one, many) = units[m[2]]!
        return cardinal(m[1]) + " " + (m[1] == "1" ? one : many)
    }
    // every other number: "112", "12,000", "5.19"
    t = replace(t, number) { m in
        cardinal(m[0])
    }
    return t
}

// ---------------------------------------------------------------------
// The words
// ---------------------------------------------------------------------

// "1,284,500", "5.19", "112"
let number = #"\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?"#

let months = "January|February|March|April|May|June|July|August"
    + "|September|October|November|December"

let currencies: [String: (String, String)] = [
    "€": ("euro", "euros"),
    "$": ("dollar", "dollars"),
    "£": ("pound", "pounds"),
    "A$": ("Australian dollar", "Australian dollars"),
    "US$": ("US dollar", "US dollars"),
    "C$": ("Canadian dollar", "Canadian dollars"),
    "NZ$": ("New Zealand dollar", "New Zealand dollars"),
]

let units: [String: (String, String)] = [
    "km": ("kilometre", "kilometres"),
    "m": ("metre", "metres"),
    "cm": ("centimetre", "centimetres"),
    "kg": ("kilogram", "kilograms"),
    "g": ("gram", "grams"),
    "W": ("watt", "watts"),
    "kW": ("kilowatt", "kilowatts"),
    "L": ("litre", "litres"),
    "km/h": ("kilometre per hour", "kilometres per hour"),
    "mph": ("mile per hour", "miles per hour"),
    "°C": ("degree Celsius", "degrees Celsius"),
    "°F": ("degree Fahrenheit", "degrees Fahrenheit"),
]

let ones = [
    "zero", "one", "two", "three", "four", "five", "six", "seven",
    "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen",
    "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
]
let tens = [
    "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy",
    "eighty", "ninety",
]

// 1284500 -> "one million two hundred eighty-four thousand five hundred"
func words(_ n: Int) -> String {
    if n < 20 {
        return ones[n]
    }
    if n < 100 {
        return tens[n / 10] + (n % 10 > 0 ? "-" + ones[n % 10] : "")
    }
    if n < 1000 {
        let rest = n % 100 > 0 ? " " + words(n % 100) : ""
        return ones[n / 100] + " hundred" + rest
    }
    let scales = [
        (1_000_000_000, "billion"),
        (1_000_000, "million"),
        (1000, "thousand"),
    ]
    for (size, name) in scales where n >= size {
        let rest = n % size > 0 ? " " + words(n % size) : ""
        return words(n / size) + " " + name + rest
    }
    return String(n)
}

// "5.19" -> "five point one nine", "12,000" -> "twelve thousand"
func cardinal(_ s: String) -> String {
    let parts = s.replacingOccurrences(of: ",", with: "")
        .split(separator: ".")
    let whole = words(Int(parts[0]) ?? 0)
    guard parts.count > 1 else {
        return whole
    }
    return whole + " point " + digits(String(parts[1]))
}

// "47" -> "four seven"
func digits(_ s: String) -> String {
    s.compactMap { $0.wholeNumberValue }
        .map { ones[$0] }
        .joined(separator: " ")
}

// 1 -> "first", 30 -> "thirtieth", 22 -> "twenty-second"
func ordinal(_ n: Int) -> String {
    let w = words(n)
    let cut = w.lastIndex { $0 == " " || $0 == "-" }
    let head = cut.map { String(w[...$0]) } ?? ""
    let last = cut.map { String(w[w.index(after: $0)...]) } ?? w
    let special = [
        "one": "first", "two": "second", "three": "third",
        "five": "fifth", "eight": "eighth", "nine": "ninth",
        "twelve": "twelfth",
    ]
    if let s = special[last] {
        return head + s
    }
    if last.hasSuffix("y") {
        return head + String(last.dropLast()) + "ieth"
    }
    return head + last + "th"
}

// 1872 -> "eighteen seventy-two", 2009 -> "two thousand nine",
// 1905 -> "nineteen oh-five", 1900 -> "nineteen hundred"
func year(_ y: Int) -> String {
    if y >= 2000 && y < 2010 {
        return words(y)
    }
    let (high, low) = (y / 100, y % 100)
    if low == 0 {
        return words(high) + " hundred"
    }
    let end = low < 10 ? "oh-" + ones[low] : words(low)
    return words(high) + " " + end
}

// "10", "00" -> "ten o'clock"; "16", "30" -> "sixteen thirty"
func clock(_ h: String, _ m: String) -> String {
    let hour = words(Int(h) ?? 0)
    let minute = Int(m) ?? 0
    if minute == 0 {
        return hour + " o'clock"
    }
    return hour + " " + (minute < 10 ? "oh-" + ones[minute] : words(minute))
}

// Large amounts in a short form that stays true:
// €1,284,500 -> "over one point two million euros".
// "$4.50" -> "four dollars fifty".
func money(_ amount: String, _ sign: String) -> String {
    let (one, many) = currencies[sign] ?? ("", "")
    let plain = amount.replacingOccurrences(of: ",", with: "")
    let value = Double(plain) ?? 0
    if value >= 1_000_000 {
        let tenths = Int(value / 100_000)
        let exact = Double(tenths) * 100_000 == value
        let m = tenths % 10 == 0
            ? words(tenths / 10)
            : words(tenths / 10) + " point " + ones[tenths % 10]
        return (exact ? "" : "over ") + m + " million " + many
    }
    let parts = plain.split(separator: ".")
    let whole = Int(parts[0]) ?? 0
    var said = words(whole) + " " + (whole == 1 ? one : many)
    if parts.count > 1, let cents = Int(parts[1]), cents > 0 {
        said += " " + words(cents)
    }
    return said
}

// Replace every match of a pattern; m[0] is the match, m[1]... groups.
func replace(
    _ text: String,
    _ pattern: String,
    _ with: ([String]) -> String
) -> String {
    let re = try! NSRegularExpression(pattern: pattern)
    let ns = text as NSString
    let all = NSRange(location: 0, length: ns.length)
    var out = text
    for match in re.matches(in: text, range: all).reversed() {
        let groups = (0..<match.numberOfRanges).map { i in
            let r = match.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
        let range = Range(match.range, in: out)!
        out.replaceSubrange(range, with: with(groups))
    }
    return out
}
