// A daily speaking drill: talk Spanish (or French, German, ...) with an
// on-device tutor who plays a waiter in Madrid, answers in simple
// sentences, corrects one mistake at a time and shows what it heard.
// After 5 minutes (or Return) it prints today's result: turns and the
// corrections, saved to drill.json. Use headphones.
// The code of the tutorial "A daily speaking drill for a language app".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IOLBF, 0)

// ---------------------------------------------------------------------
// Setup: token, practice language
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
// TTS language name and the matching ASR code
let languages = [
    "spanish": "es", "french": "fr", "german": "de",
    "italian": "it", "portuguese": "pt",
]
let language = (env["PRACTICE"] ?? "spanish").lowercased()
guard let asr_code = languages[language] else {
    fail("PRACTICE must be one of: "
        + languages.keys.sorted().joined(separator: ", "))
}
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"

let tutor_prompt = """
    You are a friendly \(language.capitalized) tutor for a beginner (A2 \
    level).
    Always answer in short, simple \(language.capitalized): one or two \
    sentences.
    If the learner made a mistake, first repeat the correct form once \
    (Decimos: «...»).
    Fix only the most important mistake. Then ask one simple question to \
    keep talking.
    Never switch to English unless the learner asks.
    Today's scenario: ordering at a café in Madrid. You are the waiter.
    """
let scenario = "Ordering at a café in Madrid"

try await TheStageAI.shared.initialize(api_token: token)

// The LLM under a handle, as in the voice assistant tutorial
print("loading \(llm_repo)...")
try await TheStageAI.shared.start_model(
    model_name: "llm",
    engines_path: llm_repo
)

// ---------------------------------------------------------------------
// Step 1: a tutor that answers and corrects
// ---------------------------------------------------------------------

let llm = TSLocalLLMProvider(
    model_path: "llm",
    // a tutor does not need tools
    tools: [],
    system_prompt: tutor_prompt
)
var config = TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo",
    tts: "TheStageAI/neutts-nano-multilingual",
    llm: llm
)
config.asr_generation = ASRGenerationConfig(language: asr_code)
config.tts_voice = env["VOICE"] ?? "dave"
config.tts_language = language
// Step 3: let learners pause to think
config.silence_timeout_ms = 1500
let agent = TSVoiceAgent(config: config)

// ---------------------------------------------------------------------
// Step 2: show what the tutor heard (subscribe before start)
// ---------------------------------------------------------------------

// Step 5 needs the tutor's replies and how often the learner spoke
let chat = Chat()

Task {
    for await text in agent.transcripts.recv() {
        await chat.add_heard()
        print("\nheard: \(text)")
        print("tutor: ", terminator: "")
    }
}
Task {
    for await delta in agent.llm_deltas.recv() {
        await chat.append_tutor(delta)
        print(delta, terminator: "")
        fflush(stdout)
    }
}

try await agent.start()
print("drill: \(scenario), 5 minutes (\(language)). Say something, e.g."
    + " \"Quiero una café con leche\". Return ends early.")

// Step 4 (switch the practice language) needs a settings screen: see
// agent.set_voice(voice_id:language:) and agent.set_system_prompt(_:)
// in the tutorial.

// ---------------------------------------------------------------------
// Step 5: end the drill and save progress
// ---------------------------------------------------------------------

// after 5 minutes, or when the learner presses Return
let input = Task.detached { _ = readLine() }
let timer = Task { try? await Task.sleep(for: .seconds(5 * 60)) }
await withTaskGroup(of: Void.self) { group in
    group.addTask { await input.value }
    group.addTask { await timer.value }
    await group.next()
    group.cancelAll()
}
await agent.stop()

// The "Decimos «...»" phrases from the tutor's replies. The model
// does not always write them the same way: "Decimos: «...»",
// "Decimos «...»" or no quotes at all, so take the quoted part when
// there is one, else the rest of the sentence.
func corrections(in replies: [String]) -> [String] {
    // local: a top-level Regex is main-actor isolated in Swift 6
    let decimos = /Decimos\s*:?\s*(?:[«"“]([^»"”]+)[»"”]|([^.!?¿¡\n]+))/
    return replies.flatMap { reply in
        reply.matches(of: decimos).compactMap { m in
            let fix = m.1 ?? m.2
            return fix.map {
                String($0).trimmingCharacters(in: .whitespaces)
            }
        }
    }
}

let result: [String: Any] = [
    "scenario": scenario,
    "minutes": 5,
    "turns": await chat.heard_count,
    "corrections": corrections(in: await chat.tutor_replies),
]
// progress.save: in an app, local storage plus POST /v1/me/drills
let data = try JSONSerialization.data(
    withJSONObject: result,
    options: [.prettyPrinted, .sortedKeys]
)
try data.write(to: URL(fileURLWithPath: "drill.json"))
print("\n\ndrill done, saved to drill.json:")
print(String(decoding: data, as: UTF8.self))

actor Chat {
    var heard_count = 0
    var tutor_replies: [String] = []

    func add_heard() {
        heard_count += 1
        tutor_replies.append("")
    }

    func append_tutor(_ delta: String) {
        if tutor_replies.isEmpty {
            tutor_replies.append("")
        }
        tutor_replies[tutor_replies.count - 1] += delta
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
