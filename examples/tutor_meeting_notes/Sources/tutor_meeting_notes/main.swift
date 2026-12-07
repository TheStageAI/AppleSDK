// Meeting notes on device: recording -> who said what -> summary and
// action items -> notes.md. The code of the tutorial "Build an on-device
// meeting note-taker", step by step.
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IOLBF, 0)

// ---------------------------------------------------------------------
// Setup: token, arguments
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let args = CommandLine.arguments
guard args.count >= 3 else {
    fail("usage: swift run -c release tutor_meeting_notes"
        + " <recording.wav> <notes.md> [language]")
}
let input = args[1]
let output = args[2]
let language = args.count > 3 ? args[3] : "en"
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"

try await TheStageAI.shared.initialize(api_token: token)

// ---------------------------------------------------------------------
// Step 1: audio the models accept (16 kHz mono Float)
// ---------------------------------------------------------------------

let samples = try AudioIO.load_wav(
    path: input,
    target_sample_rate: 16_000
)
print("audio: \(String(format: "%.1f", Double(samples.count) / 16_000)) s")

// ---------------------------------------------------------------------
// Step 2: who said what
// ---------------------------------------------------------------------

struct Turn {
    let speaker: String
    let start: Double
    let end: Double
    let text: String
}

let engine = ASREngine(config: TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo",
    // nil = anonymous labels (speaker-0, speaker-1, ...)
    speakers: .conversation(voices: nil)
))

// A file: no start(); the models load on the first call
let t_asr = Date()
let result = try await engine.infer(
    audio: samples,
    config: ASRGenerationConfig(language: language, timestamps: .WORD)
)
let names = Dictionary(
    result.speakers.map { ($0.id, $0.name ?? $0.id) },
    uniquingKeysWith: { a, _ in a }
)
let turns = result.speaker_turns
    // turns under 0.5 s of speech are not transcribed
    .filter { $0.transcribed }
    .map {
        Turn(
            speaker: names[$0.speaker_id] ?? $0.speaker_id,
            start: $0.start,
            end: $0.end,
            text: $0.text
        )
    }
print("turns: \(turns.count), speakers: \(result.speakers.count),"
    + " asr: \(seconds(since: t_asr)) s")

// ---------------------------------------------------------------------
// Step 3: a transcript people can read
// ---------------------------------------------------------------------

var merged: [Turn] = []
for turn in turns {
    if let last = merged.last,
       last.speaker == turn.speaker,
       turn.start - last.end < 2.0 {
        merged[merged.count - 1] = Turn(
            speaker: last.speaker,
            start: last.start,
            end: turn.end,
            text: last.text + " " + turn.text
        )
    } else {
        merged.append(turn)
    }
}
let lines = merged.map {
    "[\(clock($0.start))] \(display($0.speaker)): \($0.text)"
}

// ---------------------------------------------------------------------
// Step 4: summary and next steps (map, then reduce)
// ---------------------------------------------------------------------

let map_prompt = """
    You write the recap of a sales call. From this part of a \
    transcript, write:
    - 3 to 6 short bullet points: the customer's problem, numbers, \
    budget, timeline and decisions
    - next steps as "- [ ] Owner: task" (Owner is the speaker who \
    agreed to do it)
    Use only what the transcript says. No introduction.
    """
let reduce_prompt = """
    Merge these partial recaps into one recap with exactly two \
    sections:
    ## Summary
    (at most 6 bullet points)
    ## Next steps
    (one "- [ ] Owner: task" per line, no duplicates)
    Use only what the recaps say.
    """

let llm = try await TSLLM(
    engines_path: llm_repo,
    // the Neural Engine (TSLLM's default device is "gpu")
    device: "npu",
    max_context_size: 4096
)
defer { llm.release() }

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

// Greedy, thinking off: on long transcripts thinking can fill the
// whole context before the answer starts.
var config = llm.generation_defaults
config.enable_thinking = false
// The pack decodes greedily. Speculative decoding changes LFM3's
// greedy output in SDK 1.6.0, so keep it off.
config.speculative_decoding = false

@MainActor
func ask(_ prompt: String, _ system: String) -> String {
    var c = config
    c.max_new_tokens = room(llm, prompt, system)
    return answer(
        llm.infer(prompt: prompt, system_prompt: system, config: c))
}

let t_llm = Date()
let partials = chunks(lines, max_chars: 6_000).map {
    ask($0, map_prompt)
}
let summary = ask(partials.joined(separator: "\n\n"), reduce_prompt)
print("llm: \(seconds(since: t_llm)) s, \(partials.count) chunk(s)")

// ---------------------------------------------------------------------
// Step 5: write notes.md
// ---------------------------------------------------------------------

let title = URL(fileURLWithPath: input)
    .deletingPathExtension()
    .lastPathComponent
let transcript = lines.joined(separator: "\n\n")
let notes = "# \(title)\n\n"
    + summary.trimmingCharacters(in: .whitespacesAndNewlines)
    + "\n\n## Transcript\n\n\(transcript)\n"
try notes.write(toFile: output, atomically: true, encoding: .utf8)
print("wrote \(output)")

// ---------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------

// speaker-0 / SPEAKER_00 -> "Speaker 1"; saved names stay as they are
func display(_ id: String) -> String {
    let digits = id.reversed().prefix { $0.isNumber }
    guard !digits.isEmpty,
          id.lowercased().hasPrefix("speaker"),
          let n = Int(String(digits.reversed())) else {
        return id
    }
    return "Speaker \(n + 1)"
}

// 75.3 -> "01:15"
func clock(_ s: Double) -> String {
    String(format: "%02d:%02d", Int(s) / 60, Int(s) % 60)
}

// Lines grouped into chunks of at most max_chars characters
func chunks(_ lines: [String], max_chars: Int) -> [String] {
    var out: [String] = []
    var current = ""
    for line in lines {
        if !current.isEmpty, current.count + line.count + 1 > max_chars {
            out.append(current)
            current = ""
        }
        current += current.isEmpty ? line : "\n" + line
    }
    if !current.isEmpty {
        out.append(current)
    }
    return out
}

func seconds(since t: Date) -> String {
    String(format: "%.1f", Date().timeIntervalSince(t))
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
