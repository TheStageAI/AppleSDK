# tutor_smart_dictation

The example behind the tutorial
[Voice replies in a team chat app](https://docs.thestage.ai/tutorials/source/on_device_smart_dictation.html).
A voice reply in a team chat channel. You talk; each finished sentence is rewritten by a small on-device LLM:
fillers removed, spoken corrections applied ("two, no wait, three"
becomes "3"), numbers as digits. A rewrite that looks wrong (empty, far
longer or shorter) is dropped and the raw words are kept.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo, LFM3-1.7B (first run) |
| Permission | Microphone (macOS asks once for your terminal app) |

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_smart_dictation
swift run -c release tutor_smart_dictation en
```

Each sentence prints twice: `said:` (what the ASR heard) and `wrote:`
(what goes in the text, with the rewrite time). Return stops.

Try:

- "um so Priya the uh Atlas release moves to Tuesday at two, no wait,
  three" -> `Priya, the Atlas release moves to Tuesday at 3.`
- "can someone review my pull request" -> `Can someone review my pull
  request?` (not an answer)

The prompt spells the channel's names (Priya Nair, Tomasz Wolny,
Atlas) as written; in an app, build that line from the channel.

`LLM=TheStageAI/Qwen3-0.6B` uses a smaller model.
