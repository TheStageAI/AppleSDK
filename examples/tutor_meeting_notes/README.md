# tutor_meeting_notes

The example behind the tutorial
[Sales call recap for a CRM app](https://docs.thestage.ai/tutorials/source/on_device_meeting_notes.html).
A recording of a customer meeting goes in; `notes.md` comes out as the
recap a sales rep saves on the deal: a summary (problem, numbers,
budget, timeline), next steps with owners, and the transcript with who
said what.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo, Nemotron-3 Diarization, speaker-id-v2, Gemma 4 E2B (downloaded on the first run) |
| Input | Any WAV; it is resampled to 16 kHz mono |

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_meeting_notes
swift run -c release tutor_meeting_notes bluefern-intro.wav notes.md en
```

It prints the audio length, the number of turns and speakers, and how
long each stage took, then writes `notes.md`.

No recording at hand? `./make_sample.sh` writes `sample_meeting.wav`, a
short sales meeting with a fictional bakery chain (a rep and two
customer contacts), made with macOS `say`. Expect a recap with 12
stores, a March start under 2,000 a month, and a proposal by Friday.

- Third argument: the meeting's language (`en`, `de`, ... or `auto`).
- `LLM=TheStageAI/gemma-3-1b-it` runs another summary model.

## What it exercises

- `AudioIO.load_wav`: any WAV to 16 kHz mono `Float`
- `ASREngine` with `speakers: .conversation(...)`: one call returns
  `speaker_turns`, each transcribed on its own audio
- `TSVLM.infer` (Gemma 4 E2B, text only) with greedy decoding, map then reduce over long text

The code follows the tutorial's steps in order (`Step 1` ... `Step 5`
comments in `main.swift`).
