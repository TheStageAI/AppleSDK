# tutor_dictation

The example behind the tutorial
[Voice input for a field inspection report](https://docs.thestage.ai/tutorials/source/on_device_dictation.html).
The Findings field of a building inspection report, in the terminal.
Say *"Water stain on the north wall of unit 4B, about 30 cm wide."*:
the words appear while you speak, settled words in normal
text, the words still being decided in grey. After a pause the line is
final. Everything runs offline after the first download.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo (about 600 MB, first run) |
| Permission | Microphone (macOS asks once for your terminal app) |

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_dictation
swift run -c release tutor_dictation en
```

Speak, pause, speak again; press Return to stop. The argument is the
language (`en`, `de`, `es`, ... or `auto`).

## What it exercises

- `ASREngine(config: TSAgentConfig(vad:stt:))`: the SDK owns the
  microphone, skips silence and ends turns
- `engine.turns.recv()`: `committed` (final), `hypothesis` (still
  changing), `end_of_turn`
- `engine.stop()`: flushes the last turn and releases the microphone

In an app, `committed` goes in the text field as normal text and
`hypothesis` after it in grey; see Step 3 of the tutorial.
