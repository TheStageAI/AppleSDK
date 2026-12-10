// Cooking mode for a recipe app: you talk with busy hands, it answers
// out loud, you can interrupt it, and three tools move through the
// recipe, start timers and scale amounts (kitchen.swift). Use
// headphones. Press Return to stop.
// The code of the tutorial "Hands-free cooking mode for a recipe app".
import Foundation
import TheStageSDK

setvbuf(stdout, nil, _IOLBF, 0)

// ---------------------------------------------------------------------
// Setup: token
// ---------------------------------------------------------------------

let env = ProcessInfo.processInfo.environment
guard let token = env["TS_API_TOKEN"], !token.isEmpty else {
    fail("Set TS_API_TOKEN first (app.thestage.ai, Profile, Access keys).")
}
let llm_repo = env["LLM"] ?? "TheStageAI/LFM3-1.7B"
let voice = env["VOICE"] ?? "dave"

try await TheStageAI.shared.initialize(api_token: token)

// ---------------------------------------------------------------------
// Step 1: load the language model under a handle
// ---------------------------------------------------------------------

print("loading \(llm_repo)...")
try await TheStageAI.shared.start_model(
    model_name: "llm",
    engines_path: llm_repo
)

// ---------------------------------------------------------------------
// Step 5: steps, timers and amounts as tools
// ---------------------------------------------------------------------

let cook = Cooking(recipe: lemon_spaghetti)

let go_to_step = Tool(
    name: "go_to_step",
    description: "Move through the recipe and return the step "
        + "to read out. which: next, previous or repeat.",
    parameters: [
        "type": "object",
        "properties": ["which": [
            "type": "string",
            "enum": ["next", "previous", "repeat"],
        ]],
        "required": ["which"],
    ],
    execute: { call in
        let which = call.arguments["which"] as? String
        print("  [tool] go_to_step(\(which ?? ""))")
        return await cook.go(which ?? "repeat")
    }
)

let set_timer = Tool(
    name: "set_timer",
    description: "Start a kitchen timer for some minutes.",
    parameters: [
        "type": "object",
        "properties": ["minutes": ["type": "integer"]],
        "required": ["minutes"],
    ],
    execute: { call in
        let minutes = call.arguments["minutes"] as? Int ?? 0
        print("  [tool] set_timer(\(minutes))")
        return await cook.start_timer(minutes: minutes)
    }
)

let ingredient_amount = Tool(
    name: "ingredient_amount",
    description: "Amount of one ingredient of this recipe "
        + "for a number of servings.",
    parameters: [
        "type": "object",
        "properties": [
            "ingredient": ["type": "string"],
            "servings": ["type": "integer"],
        ],
        "required": ["ingredient", "servings"],
    ],
    execute: { call in
        let name = call.arguments["ingredient"] as? String
        let servings = call.arguments["servings"] as? Int
        print("  [tool] ingredient_amount(\(name ?? ""), \(servings ?? 0))")
        return await cook.amount(
            of: name ?? "",
            servings: servings ?? 4
        )
    }
)

let kitchen = """

    You are the cooking mode of a recipe app. The cook's hands are busy.
    Answer in one short sentence.
    For steps, timers and amounts, always call a tool; never compute
    amounts yourself.
    The open recipe is \(lemon_spaghetti.title), serves \
    \(lemon_spaghetti.serves). The cook is on step 1.
    """

// ---------------------------------------------------------------------
// Step 2: start the agent (VAD + ASR + LLM + TTS as one)
// ---------------------------------------------------------------------

let llm = TSLocalLLMProvider(
    // the handle from Step 1
    model_path: "llm",
    tools: [go_to_step, set_timer, ingredient_amount],
    system_prompt: DefaultTools.voice_system_prompt + kitchen
)
var config = TSAgentConfig(
    vad: "TheStageAI/silero-vad",
    stt: "TheStageAI/thewhisper-large-v3-turbo",
    tts: "TheStageAI/neutts-nano-multilingual",
    llm: llm
)
config.tts_voice = voice
// Step 4: barge-in after 600 ms of user speech
config.interrupt_mode = .vad
config.interrupt_min_speech_ms = 600
let agent = TSVoiceAgent(config: config)

// ---------------------------------------------------------------------
// Step 3: show the conversation (subscribe before start)
// ---------------------------------------------------------------------

Task {
    for await text in agent.transcripts.recv() {
        print("\nyou:   \(text)")
        print("agent: ", terminator: "")
    }
}
Task {
    for await delta in agent.llm_deltas.recv() {
        print(delta, terminator: "")
        fflush(stdout)
    }
}
Task {
    for await e in agent.events {
        switch e.kind {
        case .state_changed:
            let state = e.data["state"] as? String ?? ""
            print("\n  [\(state)]", terminator: "")
        case .response_done:
            // Step 4: show that the reply was cut
            if e.data["interrupted"] as? Bool == true {
                print(" (interrupted)", terminator: "")
            }
        case .error:
            print("\n  [error] \(e.data["message"] as? String ?? "")")
        default:
            break
        }
    }
}

try await agent.start()
print("\ncooking mode: \(lemon_spaghetti.title), step 1 of"
    + " \(lemon_spaghetti.steps.count). Try \"next step\", \"set a timer"
    + " for 8 minutes\", \"how much butter for 6?\", or talk over a long"
    + " answer. Return stops.")

_ = await Task.detached { readLine() }.value
await agent.stop()
print("\nstopped")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
