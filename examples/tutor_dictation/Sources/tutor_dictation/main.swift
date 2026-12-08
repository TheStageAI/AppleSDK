// Live dictation in the terminal: talk, and the words appear as you
// speak. Settled words are printed normally, the words still being
// decided in grey; after a pause the line is final. Press Return to stop.
// The code of the tutorial "Voice input for a field inspection report".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IONBF, 0)

// ---------------------------------------------------------------------
// Setup: token, language
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let language = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "en"

try await TheStageAI.shared.initialize(api_token: token)

// ---------------------------------------------------------------------
// Step 1: allow the microphone
// ---------------------------------------------------------------------
// macOS asks once for the app that runs this binary (Terminal, iTerm,
// Xcode). In an iOS app: NSMicrophoneUsageDescription in Info.plist and
// AVAudioApplication.requestRecordPermission() before start().

// ---------------------------------------------------------------------
// Step 2: start a live ASR session
// ---------------------------------------------------------------------

var config = TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo"
)
config.asr_generation = ASRGenerationConfig(language: language)
let engine = ASREngine(config: config)

// ---------------------------------------------------------------------
// Step 3: put the words in the "text field" (here: the terminal)
// ---------------------------------------------------------------------

let grey = "\u{1B}[90m"
let reset = "\u{1B}[0m"
let clear_line = "\r\u{1B}[2K"

// Subscribe before start(): nothing emitted earlier is replayed.
// `committed` is the whole session so far, earlier turns included, and
// is never rewritten: each line shows only what came after the last
// pause, so earlier lines are not printed again.
let listener = Task {
    var lines = 0
    var done = ""  // committed text already on finished lines
    for await turn in engine.turns.recv() {
        let fresh = turn.committed.dropFirst(done.count)
            .trimmingCharacters(in: .whitespaces)
        let live = turn.end_of_turn || turn.hypothesis.isEmpty
            ? "" : (fresh.isEmpty ? "" : " ") + turn.hypothesis
        print(clear_line + fresh + grey + live + reset, terminator: "")
        if turn.end_of_turn {
            print()
            done = turn.committed
            if !fresh.isEmpty { lines += 1 }
        }
    }
    return lines
}

print("loading models (the first run downloads about 600 MB)...")
// The SDK now owns the microphone
try await engine.start()
print("listening (\(language)); speak, then press Return to stop")
print("Unit 4B, kitchen. Findings:\n")

// ---------------------------------------------------------------------
// Step 4: stop and keep the text
// ---------------------------------------------------------------------

_ = await Task.detached { readLine() }.value
await engine.stop()
// stop() flushes the last turn through `turns`, then the stream ends
let lines = await listener.value
print("\nstopped, \(lines) line(s)")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
