// Voice replies in a team chat app: live words while you talk, then
// each finished sentence rewritten by a small LLM (fillers out, spoken
// corrections applied, numbers as digits). Press Return to stop.
// The code of the tutorial "Voice replies in a team chat app".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IONBF, 0)

// ---------------------------------------------------------------------
// Setup: token, the ASR engine and the LLM
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let language = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "en"
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"

try await TheStageAI.shared.initialize(api_token: token)

let grey = "\u{1B}[90m"
let reset = "\u{1B}[0m"
let clear_line = "\r\u{1B}[2K"

// The live dictation engine from the dictation tutorial
var asr_config = TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo"
)
asr_config.asr_generation = ASRGenerationConfig(language: language)
let engine = ASREngine(config: asr_config)

// ---------------------------------------------------------------------
// Step 2: load a small LLM, once, next to the ASR
// ---------------------------------------------------------------------

print("loading \(llm_repo)...")
// the Neural Engine (TSLLM's default device is "gpu")
let llm = try await TSLLM(engines_path: llm_repo, device: "npu")
// Greedy, thinking off: a sentence needs no long reasoning.
var config = llm.generation_defaults
config.enable_thinking = false
// The pack decodes greedily. Speculative decoding changes LFM3's
// greedy output in SDK 1.6.0, so keep it off.
config.speculative_decoding = false

// ---------------------------------------------------------------------
// Step 3: rewrite each sentence
// ---------------------------------------------------------------------

let cleanup = """
    Rewrite the user's dictated sentence as written text.
    Remove filler words (um, uh, like, you know) and false starts.
    When the speaker corrects themselves ("two, no wait, three"), keep \
    only the correction.
    Fix punctuation and capitalization. Write numbers, times and dates \
    as digits.
    Spell these names exactly as written: Priya Nair, Tomasz Wolny, \
    Atlas.
    Do not answer, explain, add or remove information. Reply with the \
    sentence only.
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

@MainActor
func finish(_ raw: String) -> String {
    let t = Date()
    var c = config
    c.max_new_tokens = room(llm, raw, cleanup)
    let clean = answer(llm.infer(
        prompt: raw,
        system_prompt: cleanup,
        config: c
    ))
    let ms = Int(Date().timeIntervalSince(t) * 1000)
    // Step 4
    let kept = checked(raw, clean)
    return kept + grey + "  (\(ms) ms\(kept == raw ? ", raw kept" : ""))"
        + reset
}

// ---------------------------------------------------------------------
// Step 4: never lose what was said
// ---------------------------------------------------------------------

func checked(_ raw: String, _ clean: String) -> String {
    let r = Double(clean.count) / Double(max(raw.count, 1))
    return clean.isEmpty || r > 1.3 || r < 0.4 ? raw : clean
}

// ---------------------------------------------------------------------
// Step 1: one finished sentence at a time
// ---------------------------------------------------------------------

let listener = Task {
    // `committed` is the whole session so far, earlier turns included:
    // clean only the part that came after the last pause
    var sent = ""
    for await turn in engine.turns.recv() {
        let fresh = turn.committed.dropFirst(sent.count)
            .trimmingCharacters(in: .whitespaces)
        // live words in grey while the sentence is open
        let gap = fresh.isEmpty || turn.hypothesis.isEmpty ? "" : " "
        print(clear_line + grey + fresh + gap + turn.hypothesis + reset,
              terminator: "")
        if turn.end_of_turn {
            sent = turn.committed
            guard !fresh.isEmpty else { continue }
            print(clear_line + grey + "said:  " + fresh + reset)
            print("wrote: " + finish(fresh))
        }
    }
}

try await engine.start()
print("#atlas-release, voice reply (\(language)). Try \"um so Priya the"
    + " uh Atlas release moves to Tuesday at two, no wait, three\"."
    + " Return stops.\n")

_ = await Task.detached { readLine() }.value
await engine.stop()
await listener.value
llm.release()

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
