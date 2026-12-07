# tutor_read_aloud

The example behind the tutorial
[Listen mode for a news app](https://docs.thestage.ai/tutorials/source/on_device_read_aloud.html).
Listen mode for a news article (a short local story about a
lighthouse). The article becomes a spoken script: title and author, the
body, and the attached links named at the end (captions, dates and read
times are left out). Each sentence is then prepared for the ear in two
passes: a small on-device LLM expands abbreviations and replaces web
addresses with a short mention, leaving numbers as written, and plain
code (`Numbers.swift`) reads every number, date, time, price, unit and
phone number the way a newsreader says it. A neural voice reads it one
sentence at a time, with the sentence highlighted in the original text.
The next sentence is prepared and synthesized while the current one
plays, so there is no silence between sentences. Return stops at once.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | NeuTTS nano multilingual (about 400 MB), LFM3-1.7B (first run downloads both) |

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_read_aloud
swift run -c release tutor_read_aloud              # a sample paragraph
swift run -c release tutor_read_aloud article.txt  # your own text
```

`VOICE=paul` and `LANGUAGE=german` pick another voice and language (see
the voices table in the TTS docs). `LLM=TheStageAI/Qwen3-0.6B` picks
another model for the speech preparation, `PREP=0` reads the text as it
is (to hear the difference), `NUMBERS=0` uses the LLM without the number
rules, and `SAVE=out/` also writes `out/listen.wav`
and the spoken script `out/script.txt`.

```bash
# prepare each line of a file for speech, print it, no audio
swift run -c release tutor_read_aloud --prep-only sentences.txt
```

## What it exercises

- `TSLLM.infer(prompt:system_prompt:config:)`: one sentence rewritten
  for speech, greedy with thinking off (any stray thinking is
  stripped); a check
  falls back to the original sentence when the answer is empty, chatty, far off in length, or has a
  number the sentence does not have
- `Numbers.swift`: plain rules for numbers, years, dates, times, money,
  percentages, units and phone numbers (English words), run after the
  LLM so the same digits are always read the same way
- `NeuTTSMultilingualPipeline`: loaded once with a voice and a language
- `infer(text:)` per sentence, `AudioStreamPlayer.drain()` /
  `enqueue(_:)`: the next sentence is made while this one plays
- `player.stop()`: drops the queue at once
