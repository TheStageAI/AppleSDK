# tutor_language_tutor

The example behind the tutorial
[A daily speaking drill for a language app](https://docs.thestage.ai/tutorials/source/on_device_language_tutor.html).
A 5-minute daily speaking drill: today's scenario is ordering at a
café in Madrid, and the on-device tutor plays the waiter. It
answers in one or two simple sentences, corrects your most important
mistake ("Decimos «un café»"), and asks a question to keep you
talking. The terminal shows what the recognizer heard, which is the
cheapest pronunciation feedback there is.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo, LFM3-1.7B, NeuTTS nano multilingual (first run) |
| Permission | Microphone (macOS asks once for your terminal app) |

Use headphones: on laptop speakers the tutor can hear itself.

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_language_tutor
swift run -c release tutor_language_tutor
PRACTICE=french swift run -c release tutor_language_tutor
```

`PRACTICE` is `spanish` (default), `french`, `german`, `italian` or
`portuguese`. The tutor waits 1.5 s of silence before answering, so you
can stop to find a word.

Try "Quiero una café con leche" (expect a correction to "un café" and a
question) and "el pero es grande" (see what was heard).

After 5 minutes (or when you stop) the drill ends with today's result:
the number of turns and the corrections, picked from the tutor's
"Decimos «...»" phrases and saved to `drill.json`.
