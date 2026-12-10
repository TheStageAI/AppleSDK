# tutor_semantic_search

The example behind the tutorial
[Search by meaning in a notes app](https://docs.thestage.ai/tutorials/source/on_device_semantic_search.html).
Twelve sample notes are embedded once with EmbeddingGemma 2 and stored
with their vectors (`index.json`). A query finds the closest notes even
when no word matches: "wifi password for the cabin" finds "Lake house:
Router key is on the fridge, network BlueFern".

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Model | EmbeddingGemma 2 (about 300 MB, first run) |

## Run

```bash
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_semantic_search
swift run -c release tutor_semantic_search
swift run -c release tutor_semantic_search "money owed" "who has my spare key"
```

The first run embeds all notes and writes `index.json`; later runs only
embed notes that are new or were stored in another embedding space
(Step 4). Each query prints the top three notes with their scores.
`FLOOR=0.4` raises the minimum score (default `0.3`).

Edit `Sources/tutor_semantic_search/notes.swift` to search your own
notes.
