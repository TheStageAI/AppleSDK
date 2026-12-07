// Listen mode for a news app. The article is turned into a spoken
// script (title and body, no captions or bylines, links named at the
// end). Each sentence is prepared for the ear in two passes: a small
// on-device LLM expands abbreviations and replaces web addresses with
// a short mention (Step 3), then plain code reads every number, date,
// time, price, unit and phone number (Step 4, Numbers.swift). A
// neural voice reads the result one sentence at a time with the
// sentence highlighted in the original text. The next sentence is
// prepared and synthesized while the current one plays. Press Return
// to stop at any point.
// The code of the tutorial "Listen mode for a news app".
//
//   swift run -c release tutor_read_aloud              # sample article
//   swift run -c release tutor_read_aloud article.txt  # your own text
//   PREP=0 ...        read the text as it is (no LLM, no number rules)
//   NUMBERS=0 ...     LLM only, without the number rules
//   SAVE=out/ ...     also write out/listen.wav and out/script.txt
//   swift run -c release tutor_read_aloud --prep-only lines.txt
//                     prepare each line for speech, print, no audio
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IONBF, 0)

// ---------------------------------------------------------------------
// The article, as the app already has it
// ---------------------------------------------------------------------

struct Link {
    let title: String
    let url: String
}

struct Article {
    let title: String
    let byline: String
    let caption: String
    let paragraphs: [String]
    let links: [Link]
}

let sample = Article(
    title: "The lighthouse on the north cape",
    byline: "By Mara Lind · 12 Mar 2026, 14:05 · 3 min read",
    caption: "The tower at dusk. Photo: M. Lind",
    paragraphs: [
        "The lighthouse on the north cape was built in 1872. For almost "
            + "a century its keeper climbed 112 steps every evening to "
            + "light the lamp. Dr. Ellen Hart, the last keeper "
            + "(1931–1968), wrote that the storms of Jan. 1953 were the "
            + "worst she had seen.",
        "The restoration finished on 2 Mar. 2026 and cost €1,284,500, "
            + "about 18% over budget. The new 250 W LED lamp can be seen "
            + "from 37 km away.",
        "Tours run Sat–Sun, 10:00–16:30, from May 1 to Sep 30. Tickets "
            + "cost €8 (€5 for under-12s); book at "
            + "https://northcape-museum.example/tickets or call "
            + "+47 22 33 44 55.",
    ],
    links: [
        Link(title: "Book a tour",
             url: "https://northcape-museum.example/tickets"),
        Link(title: "Read Ellen Hart's diaries",
             url: "https://northcape-museum.example/diaries"),
    ]
)

// ---------------------------------------------------------------------
// Setup: token, options
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let args = Array(CommandLine.arguments.dropFirst())
let prep_only = args.first == "--prep-only"
let file = prep_only ? args.dropFirst().first : args.first
let use_llm = env["PREP"] != "0"
let use_numbers = use_llm && env["NUMBERS"] != "0"
let save_dir = env["SAVE"]
let voice = env["VOICE"] ?? "dave"
let language = env["LANGUAGE"] ?? "english"
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"

try await TheStageAI.shared.initialize(api_token: token)

// ---------------------------------------------------------------------
// Step 2: the spoken script. Pieces of the article in reading order:
// what is shown is what gets highlighted.
// ---------------------------------------------------------------------

struct Piece {
    // the text on screen (highlighted while it is read)
    let shown: String
    // false for text the app writes itself (it is already speakable)
    let prepare: Bool
}

// Split a paragraph into sentences, then join pieces that the splitter
// cut after an abbreviation ("Dr.", "Jan.", "Sat.") or before a
// lowercase word or a digit.
func sentences(_ text: String) -> [String] {
    var out: [String] = []
    text.enumerateSubstrings(
        in: text.startIndex...,
        options: .bySentences
    ) { s, _, _, _ in
        guard let s else {
            return
        }
        let piece = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if piece.isEmpty {
            return
        }
        if let last = out.last, joins(last, piece) {
            out[out.count - 1] = last + " " + piece
        } else {
            out.append(piece)
        }
    }
    return out
}

func joins(_ last: String, _ next: String) -> Bool {
    let word = last.split(separator: " ").last ?? ""
    let short_abbreviation = word.hasSuffix(".") && word.count <= 5
        && word.first?.isUppercase == true
    let continues = next.first.map { $0.isLowercase || $0.isNumber }
        ?? false
    return short_abbreviation || continues
}

func script(_ a: Article) -> [Piece] {
    // title and author: the date, read time and photo caption are
    // for the eye, so they are not read
    var pieces = [Piece(shown: a.title + ".", prepare: false)]
    let author = a.byline.components(separatedBy: " · ").first ?? ""
    if author.hasPrefix("By ") {
        pieces.append(Piece(shown: author + ".", prepare: false))
    }
    for p in a.paragraphs {
        pieces += sentences(p).map { Piece(shown: $0, prepare: true) }
    }
    // links are named, never spelled out
    if !a.links.isEmpty {
        let names = a.links.map { $0.title }
        let list = names.count == 1
            ? names[0]
            : names.dropLast().joined(separator: ", ") + " and "
                + names.last!
        let n = a.links.count == 1 ? "one link" : "\(a.links.count) links"
        pieces.append(
            Piece(shown: "This article has \(n): \(list).", prepare: false)
        )
    }
    return pieces
}

// ---------------------------------------------------------------------
// Step 3: expand abbreviations and name links with a small LLM
// ---------------------------------------------------------------------

let for_speech = """
    You prepare news text to be read aloud by a text-to-speech voice.
    Rewrite the user's sentence so that it sounds natural when spoken \
    by a newsreader:
    - Expand abbreviations and short forms of words: titles, months, \
    days of the week, and words such as "approx." or "incl.".
    - Replace web addresses, email addresses and long reference codes \
    with a short mention of what they are, for example "on the city's \
    website".
    - Replace symbols that are not part of a number with words, for \
    example "&" with "and".
    - Leave every digit, number, date, time, price, percentage, unit \
    and phone number exactly as written. A later step reads them.
    Keep every fact, name and the meaning. Do not add, summarize, \
    explain or answer anything. Reply with the rewritten sentence only.
    """

var llm: TSLLM? = nil
var config: LLMGenerationConfig? = nil
if use_llm {
    print("loading \(llm_repo)...")
    // the Neural Engine (TSLLM's default device is "gpu")
    let model = try await TSLLM(engines_path: llm_repo, device: "npu")
    // Greedy, thinking off: a sentence needs no long reasoning.
    var c = model.generation_defaults
    c.enable_thinking = false
    // The pack decodes greedily. Speculative decoding changes LFM3's
    // greedy output in SDK 1.6.0, so keep it off.
    c.speculative_decoding = false
    llm = model
    config = c
}

// Thinking is off, but LFM3 can still write some (a stray </think>
// or an unclosed <think>): never show it to the user.
func strip_thinking(_ s: String) -> String {
    var t = s
    // keep only what follows the last </think>
    if let end = t.range(of: "</think>", options: .backwards) {
        t = String(t[end.upperBound...])
    }
    // an unclosed <think> holds no answer: drop it to the end
    if let start = t.range(of: "<think>") {
        t = String(t[..<start.lowerBound])
    }
    return t.trimmingCharacters(in: .whitespacesAndNewlines)
}

func answer(_ r: LLMResult) -> String {
    strip_thinking(r.final_text)
}

// No fixed output cap: the reply (thinking included) may use all the
// context the prompt leaves free. 64 tokens cover the chat template.
func room(_ llm: TSLLM, _ texts: String...) -> Int {
    llm.max_cache_len - texts.map { llm.count_tokens($0) }.reduce(0, +) - 64
}

// Returns what to say for one piece, and how long the LLM took.
@MainActor
func spoken(_ piece: Piece) -> (String, Int) {
    guard piece.prepare, let llm, var config else {
        return (piece.shown, 0)
    }
    config.max_new_tokens = room(llm, piece.shown, for_speech)
    let t = Date()
    let out = answer(llm.infer(
        prompt: piece.shown,
        system_prompt: for_speech,
        config: config
    ))
    let ms = Int(Date().timeIntervalSince(t) * 1000)
    let kept = checked(piece.shown, out)
    // Step 4: numbers, read by plain code (Numbers.swift)
    return (use_numbers ? say_numbers(kept) : kept, ms)
}

// Never read something the article does not say: an empty or chatty
// answer, or one with a number that is not in the sentence (the LLM
// was told to leave numbers as written), falls back to the original.
func checked(_ shown: String, _ out: String) -> String {
    let r = Double(out.count) / Double(max(shown.count, 1))
    let chatty = out.lowercased().hasPrefix("here")
        || out.lowercased().hasPrefix("sure")
    let known = Set(numbers_in(shown))
    let new_number = numbers_in(out).contains { !known.contains($0) }
    let bad = out.isEmpty || chatty || r > 3.0 || r < 0.4 || new_number
    return bad ? shown : out
}

// "cost €1,284,500, about 18%" -> ["1,284,500", "18"]
func numbers_in(_ text: String) -> [String] {
    let re = try! NSRegularExpression(pattern: #"\d(?:[\d,.]*\d)?"#)
    let ns = text as NSString
    let all = NSRange(location: 0, length: ns.length)
    return re.matches(in: text, range: all).map {
        ns.substring(with: $0.range)
    }
}

// --prep-only: rewrite each line of a file and print it (no audio)
if prep_only {
    guard let file else {
        fail("--prep-only needs a file with one sentence per line")
    }
    let lines = try String(contentsOfFile: file, encoding: .utf8)
        .split(separator: "\n").map(String.init)
    for line in lines where !line.isEmpty {
        let (out, ms) = spoken(Piece(shown: line, prepare: true))
        print("IN\t\(line)\nOUT\t\(out)\nMS\t\(ms)\n")
    }
    exit(0)
}

let article: Article
if let file {
    let text = try String(contentsOfFile: file, encoding: .utf8)
    let paragraphs = text.components(separatedBy: "\n\n")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    article = Article(title: paragraphs.first ?? "Article",
                      byline: "", caption: "",
                      paragraphs: Array(paragraphs.dropFirst()),
                      links: [])
} else {
    article = sample
}
let pieces = script(article)

// ---------------------------------------------------------------------
// Step 1: load a voice, once
// ---------------------------------------------------------------------

print("loading the voice (the first run downloads about 400 MB)...")
let tts = try await NeuTTSMultilingualPipeline(
    engines_path: "TheStageAI/neutts-nano-multilingual",
    voice_id: voice,
    language: language
)
let player = AudioStreamPlayer(config: AudioStreamConfig(sample_rate: 24_000))
player.start()
print("\(pieces.count) pieces; Return stops\n")

// ---------------------------------------------------------------------
// Step 4: speak and highlight, without gaps
// ---------------------------------------------------------------------

let on = "\u{1B}[7m"
let off = "\u{1B}[0m"
let grey = "\u{1B}[90m"

var recording: [Float] = []
var said: [String] = []

// The "text view": the piece on screen, inverted, and what is said
@MainActor
func highlight(_ piece: Piece?, _ say: String, _ ms: Int, _ tts_ms: Int) {
    guard let piece else {
        print("(done)")
        return
    }
    print(on + piece.shown + off)
    if say != piece.shown {
        print(grey + "  says: " + say + off)
    }
    print(grey + "  prep \(ms) ms, voice \(tts_ms) ms" + off)
}

@MainActor
func read() async {
    let start = Date()
    var first = true
    for piece in pieces {
        if Task.isCancelled {
            return
        }
        // prepared and made while the previous piece is still playing
        let (say, ms) = spoken(piece)
        let t = Date()
        let clip = tts.infer(text: say)
        let tts_ms = Int(Date().timeIntervalSince(t) * 1000)
        await player.drain()
        if first {
            let s = Date().timeIntervalSince(start)
            print(grey + String(format: "first audio after %.2f s", s) + off)
            first = false
        }
        highlight(piece, say, ms, tts_ms)
        player.enqueue(clip.samples)
        recording += clip.samples
        said.append(say)
    }
    await player.drain()
    highlight(nil, "", 0, 0)
}

// ---------------------------------------------------------------------
// Step 5: stop
// ---------------------------------------------------------------------

let reading = Task { await read() }
let stopper = Task.detached { _ = readLine() }
// whichever comes first: the end of the text or Return
await withTaskGroup(of: Void.self) { group in
    group.addTask { await reading.value }
    group.addTask { await stopper.value }
    await group.next()
    group.cancelAll()
}
reading.cancel()
player.stop()
print("stopped")

if let save_dir {
    try FileManager.default.createDirectory(
        atPath: save_dir,
        withIntermediateDirectories: true
    )
    let dir = URL(fileURLWithPath: save_dir)
    let audio = wav(recording, 24_000)
    try audio.write(to: dir.appendingPathComponent("listen.wav"))
    try said.joined(separator: "\n")
        .write(to: dir.appendingPathComponent("script.txt"),
               atomically: true, encoding: .utf8)
    print("saved \(save_dir)/listen.wav and script.txt")
}
llm?.release()
exit(0)

// 16-bit mono PCM WAV
func wav(_ samples: [Float], _ rate: Int) -> Data {
    var d = Data()
    func u32(_ v: UInt32) {
        withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) }
    }
    func u16(_ v: UInt16) {
        withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) }
    }
    let bytes = UInt32(samples.count * 2)
    d.append(contentsOf: Array("RIFF".utf8))
    u32(36 + bytes)
    d.append(contentsOf: Array("WAVEfmt ".utf8))
    u32(16)
    u16(1)
    u16(1)
    u32(UInt32(rate))
    u32(UInt32(rate * 2))
    u16(2)
    u16(16)
    d.append(contentsOf: Array("data".utf8))
    u32(bytes)
    for s in samples {
        let v = Int16(max(-1, min(1, s)) * 32767)
        u16(UInt16(bitPattern: v))
    }
    return d
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
