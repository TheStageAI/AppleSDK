# tutor_visit_note

The example behind the tutorial
[Visit notes that check themselves, for a clinic app](https://docs.thestage.ai/tutorials/source/on_device_clinical_scribe.html).

A small LLM drafts a visit note (subjective, objective, assessment,
plan) from a recorded doctor-patient conversation. Now and then a draft
says something nobody said: the patient asks "do I need amoxicillin?",
the doctor says no, and the draft says "Prescribed amoxicillin 500 mg."
This example checks every line of the draft against the transcript and
flags the lines it cannot back up, so the clinician reads only those.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | Silero VAD, TheWhisper Large V3 Turbo, Nemotron-3 Diarization, speaker-id-v2, LFM3-1.7B, EmbeddingGemma 2 (downloaded on the first run) |
| Input | A WAV of the visit (the clinician speaks first), or a `.txt` transcript with one `Clinician: ...` or `Patient: ...` line per turn |

This is a drafting aid, not a medical device.

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_visit_note
./make_sample.sh               # writes sample_visit.wav (macOS say)
swift run -c release tutor_visit_note sample_visit.wav note.md
```

It prints the transcript, the draft, the lines to check (with the
closest transcript line and its score) and the score of every line,
then writes `note.md`: lines to check first, then the note, then the
transcript.

## Test the checker

```bash
TEST_LINES=1 swift run -c release tutor_visit_note sample_visit.wav note.md
```

adds two lines that are wrong on purpose:

| Line | What it tests |
| --- | --- |
| `P: Ordered a chest X-ray.` | Easy: nothing in the visit is about an X-ray, so the best score is low. |
| `P: Prescribed amoxicillin 500 mg.` | Hard: "amoxicillin" was said, so the score can be high. The numbers check catches it: "500" is not in the transcript. |

Both must be flagged and none of the model's own correct lines. Move
the threshold with `THRESHOLD=0.5` (default `0.45`).

Three checks run on every line: the closest transcript line must score
at least the threshold, every number must appear in the transcript, and
every drug or test the line names (by common drug-name endings such as
-pril, -olol or -statin, and a list of common tests) must appear in the
transcript.

## Options

- `LLM=TheStageAI/LFM2.5-1.2B` drafts with another model.
- `THRESHOLD=0.45` the lowest best-match score a line may have.
