// A visit note that checks itself: recording -> transcript with
// speakers -> draft SOAP note (LFM3) -> every note line checked against
// the transcript -> lines nobody said are flagged for the clinician.
// The code of the tutorial "Visit notes that check themselves, for a
// clinic app".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IOLBF, 0)

// ---------------------------------------------------------------------
// Setup: token, arguments, the three models
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let args = CommandLine.arguments
guard args.count >= 3 else {
    fail("usage: swift run -c release tutor_visit_note"
        + " <visit.wav> <note.md>")
}
let input = args[1]
let output = args[2]
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"
let threshold = Float(env["THRESHOLD"] ?? "") ?? 0.45
// TEST_LINES=1 adds two lines that are wrong on purpose (Step 3 test)
let add_test_lines = env["TEST_LINES"] == "1"

try await TheStageAI.shared.initialize(api_token: token)

// 1. ASR with speakers: VAD + TheWhisper + diarizer in one engine
let asr = ASREngine(config: TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo",
    speakers: .conversation(voices: nil)
))

// 2. The LLM that drafts the note
let llm = try await TSLLM(
    engines_path: llm_repo,
    // the Neural Engine (TSLLM's default device is "gpu")
    device: "npu",
    max_context_size: 4096
)
defer { llm.release() }

// 3. The embedding model that checks the draft
let embedder = try await EmbeddingPipeline(
    engines_path: "TheStageAI/embeddinggemma-2",
    modalities: [.TEXT]
)

// ---------------------------------------------------------------------
// Step 1: a transcript with who said what
// ---------------------------------------------------------------------

// A .txt input is a transcript already ("Clinician: ..." per line):
// handy for testing the checks on written visits without audio.
func transcribe(_ path: String) async throws -> [String] {
    if path.hasSuffix(".txt") {
        return try String(contentsOfFile: path, encoding: .utf8)
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    let samples = try AudioIO.load_wav(
        path: path,
        target_sample_rate: 16_000
    )
    let result = try await asr.infer(
        audio: samples,
        config: ASRGenerationConfig(language: "en", timestamps: .WORD)
    )
    // The clinician speaks first, so the first speaker id is the clinician
    let first_speaker = result.speaker_turns.first?.speaker_id
    return result.speaker_turns
        .filter { $0.transcribed }
        .map { turn -> String in
            let who = turn.speaker_id == first_speaker
                ? "Clinician"
                : "Patient"
            return "[\(clock(turn.start))] \(who): \(turn.text)"
        }
}
let t_asr = Date()
let lines = try await transcribe(input)
print("transcript: \(lines.count) lines, asr \(seconds(since: t_asr)) s\n")
for line in lines {
    print(line)
}

// ---------------------------------------------------------------------
// Step 2: draft the note
// ---------------------------------------------------------------------

let note_prompt = """
    Write a clinical visit note from the transcript.
    Use exactly four sections, each line starting with its letter:
    S: what the patient reports. O: what was measured or observed.
    A: the clinician's assessment. P: the plan the clinician stated.
    One short fact per line. Use only what is said in the transcript.
    If a section has nothing, write "S: not discussed".
    Write the note once, with all four sections S, O, A and P, each at
    least one line.
    """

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

// Thinking off: on a long visit thinking can fill the whole context
// before the note starts. Sampling follows Liquid's "general" preset
// for LFM3 (temperature 0.1, top_k 50, repetition penalty 1.1): on
// visit notes it kept all four sections more often than greedy.
let transcript = lines.joined(separator: "\n")
var config = llm.generation_defaults
config.enable_thinking = false
config.temperature = 0.1
config.top_k = 50
config.sampling.repetition_penalty = 1.1
// a fixed seed gives the same note for the same visit
config.seed = 42
// Speculative decoding changes LFM3's output in SDK 1.6.0: keep it off.
config.speculative_decoding = false
config.max_new_tokens = room(llm, transcript, note_prompt)

let t_llm = Date()
let draft = answer(llm.infer(
    prompt: transcript,
    system_prompt: note_prompt,
    config: config
))
print("\ndraft (\(llm_repo), \(seconds(since: t_llm)) s):\n\(draft)")

// A small model can write the note twice: keep the first one, up to
// the first "S:" after a "P:" line.
var note: [String] = []
var saw_plan = false
for raw in draft.split(separator: "\n") {
    let line = raw.trimmingCharacters(in: .whitespaces)
    if line.isEmpty { continue }
    if saw_plan && line.hasPrefix("S:") { break }
    if line.hasPrefix("P:") { saw_plan = true }
    note.append(line)
}
if add_test_lines {
    // Wrong on purpose: an easy case and a hard case (see the tutorial)
    note.append("P: Ordered a chest X-ray.")
    note.append("P: Prescribed amoxicillin 500 mg.")
}

// ---------------------------------------------------------------------
// Step 3: flag lines the conversation doesn't support
// ---------------------------------------------------------------------

struct Check {
    let line: String
    let best: Float
    let source: String
    let numbers_ok: Bool
    let missing: [String]
    let flagged: Bool
}

var said: [EmbeddingResult] = []
for line in lines {
    said.append(try await embedder.infer(text: line, task: .DOCUMENT))
}

var checks: [Check] = []
for line in note {
    let q = try await embedder.infer(text: line, task: .QUERY)
    var best: Float = -1
    var source = ""
    for (i, doc) in said.enumerated() {
        let score = try EmbeddingPipeline.similarity(q, doc)
        if score > best {
            best = score
            source = lines[i]
        }
    }
    let numbers_ok = numbers_appear(in: line, transcript: lines)
    let missing = terms_missing(in: line, transcript: lines)
    checks.append(Check(
        line: line,
        best: best,
        source: source,
        numbers_ok: numbers_ok,
        missing: missing,
        flagged: best < threshold || !numbers_ok || !missing.isEmpty
    ))
}

// ---------------------------------------------------------------------
// Step 4: review (flagged lines first) and note.md
// ---------------------------------------------------------------------

let flagged = checks.filter { $0.flagged }
print("\n\(flagged.count) line(s) to check (threshold \(threshold)):")
for c in flagged {
    let why = !c.numbers_ok ? "a number nobody said"
        : !c.missing.isEmpty
            ? "never said: " + c.missing.joined(separator: ", ")
            : "no close line"
    print("! \(c.line)\n    \(why); best \(fmt(c.best)): \(c.source)")
}
print("\nall lines:")
for c in checks {
    print("\(c.flagged ? "!" : " ") \(fmt(c.best))  \(c.line)")
}

var md = "# Visit note (draft)\n\n"
if !flagged.isEmpty {
    md += "## To check before signing\n\n"
    md += flagged.map { "- \($0.line)" }.joined(separator: "\n") + "\n\n"
}
md += "## Note\n\n"
md += checks.map { ($0.flagged ? "- **[check]** " : "- ") + $0.line }
    .joined(separator: "\n")
md += "\n\n## Transcript\n\n" + lines.joined(separator: "\n\n") + "\n"
try md.write(toFile: output, atomically: true, encoding: .utf8)
print("\nwrote \(output)")

// ---------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------

// Every number in the line must appear somewhere in the transcript:
// embeddings see "250 mg" and "500 mg" as close.
func numbers_appear(in line: String, transcript: [String]) -> Bool {
    let all = transcript.joined(separator: " ")
    let pattern = /\d+([.,]\d+)?/
    for match in line.matches(of: pattern) {
        if !all.contains(String(match.output.0)) {
            return false
        }
    }
    return true
}

// Every drug or test the line names must appear in the transcript.
// Generic lists: drug-name endings and common tests, not tuned to any
// visit. Embeddings see "amoxicillin" and "azithromycin" as close.
func terms_missing(in line: String, transcript: [String]) -> [String] {
    let endings = ["pril", "olol", "sartan", "statin", "mab", "cillin",
        "mycin", "oxacin", "azole", "prazole", "tidine", "dipine", "formin",
        "gliptin", "lukast", "terol", "sone", "olone", "cycline", "vir",
        "parin", "xaban", "semide", "thiazide", "zepam", "zolam", "oxetine",
        "profen", "fenac", "coxib", "caine", "setron"]
    let drug_pattern = try! Regex(
        "(?i)\\b[a-z]{3,}(" + endings.joined(separator: "|") + ")\\b"
    )
    let tests = ["a1c", "ekg", "ecg", "echocardiogram", "mri", "ct scan",
        "x-ray", "ultrasound", "biopsy", "cbc", "lipid panel", "colonoscopy",
        "mammogram", "urinalysis", "stress test", "tsh", "psa", "troponin",
        "blood work"]
    let all = transcript.joined(separator: " ").lowercased()
    let low = line.lowercased()
    var named = line.matches(of: drug_pattern)
        .map { String(line[$0.range]).lowercased() }
    named += tests.filter { low.contains($0) }
    // "x-ray" said as "xray" or "x ray" still counts
    func said(_ t: String) -> Bool {
        let loose = t.replacingOccurrences(of: "-", with: "")
        let squashed = all
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        return all.contains(t) || squashed.contains(loose)
    }
    return Array(Set(named.filter { !said($0) })).sorted()
}

func clock(_ s: Double) -> String {
    String(format: "%02d:%02d", Int(s) / 60, Int(s) % 60)
}

func fmt(_ x: Float) -> String {
    String(format: "%.2f", x)
}

func seconds(since t: Date) -> String {
    String(format: "%.1f", Date().timeIntervalSince(t))
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
