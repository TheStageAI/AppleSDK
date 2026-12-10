# tutor_voice_assistant

The example behind the tutorial
[Hands-free cooking mode for a recipe app](https://docs.thestage.ai/tutorials/source/on_device_voice_assistant.html).
Cooking mode for a recipe (lemon butter spaghetti, serves 4): you talk
with busy hands, it answers out loud, and you can talk over it to
interrupt. Three tools call the app's own code in `kitchen.swift`:
`go_to_step` (next, previous, repeat), `set_timer` and
`ingredient_amount` (scaled in code, never by the model). Everything
runs on the Mac after the first download.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo, LFM3-1.7B, NeuTTS nano multilingual (first run) |
| Permission | Microphone (macOS asks once for your terminal app) |

Use headphones: on laptop speakers the agent can hear itself.

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_voice_assistant
swift run -c release tutor_voice_assistant
```

The terminal shows what you said, the reply as it is written, the
agent's state (`listening`, `thinking`, `tool_calling`, `speaking`) and
each tool call. Return stops.

Try:

- "Next step" (step 2: cook the spaghetti for 8 minutes)
- "Set a timer for 8 minutes" (the terminal prints `[timer]` when done)
- "How much butter for 6?" (90 g, from `ingredient_amount`)
- "What can I use instead of parmesan?" (answered by the model)
- "Tell me the history of pasta", then talk over it: the voice stops
  and the reply is marked `(interrupted)`

`LLM=TheStageAI/Qwen3-0.6B` uses a smaller model, `VOICE=paul` another
voice.

For an iPhone app with the same agent, see `examples/voice_agent/`.
