# Examples (Apple SDK 1.6.3)

All examples in this folder target **TheStage Apple SDK 1.6.3**.

| Example | Platform | Notes |
| --- | --- | --- |
| [`macos_swift_tts/`](./macos_swift_tts/) | macOS 15+ | Fastest path — `swift run`, HF NeuTTS |
| [`tutor_small_llms/`](./tutor_small_llms/) | macOS 15+ | Five small-LLM tutorial guides — `swift run` |
| [`tutor_meeting_notes/`](./tutor_meeting_notes/) | macOS 15+ | Sales call recap for a CRM: who said what, summary and next steps, `swift run` |
| [`tutor_visit_note/`](./tutor_visit_note/) | macOS 15+ | Clinic app: visit recording to a draft note that flags lines nobody said, `swift run` |
| [`tutor_dictation/`](./tutor_dictation/) | macOS 15+ | Inspection report: live dictation into a Findings field, `swift run` |
| [`tutor_smart_dictation/`](./tutor_smart_dictation/) | macOS 15+ | Team chat: voice reply cleaned up by an LLM, names spelled right, `swift run` |
| [`tutor_semantic_search/`](./tutor_semantic_search/) | macOS 15+ | Search by meaning in a notes app with EmbeddingGemma 2, `swift run` |
| [`tutor_support_assistant/`](./tutor_support_assistant/) | macOS 15+ | Delivery-app support chat: LFM3 tools over a secure gateway, help search, confirmed refunds, `swift run` + `python3 server/gateway.py` |
| [`tutor_read_aloud/`](./tutor_read_aloud/) | macOS 15+ | News app listen mode: sentence by sentence, no gaps, `swift run` |
| [`tutor_voice_assistant/`](./tutor_voice_assistant/) | macOS 15+ | Recipe app cooking mode: voice agent with barge-in and three tools, `swift run` |
| [`tutor_language_tutor/`](./tutor_language_tutor/) | macOS 15+ | Language app daily drill: one correction per turn, progress saved, `swift run` |
| [`engine_bench/`](./engine_bench/) | iPhone iOS 18+ | LLM / TTS / ASR / VLM benches from Hugging Face |
| [`tutor_tts/`](./tutor_tts/) | iPhone iOS 18+ | Mixed-language Qwen3-TTS (`set_voice` per `<en>`/`<es>` span) |
| [`voice_agent/`](./voice_agent/) | iPhone (Flutter) | Full mic → VAD → STT → LLM → TTS agent |
| [`voice_agent_custom_nodes/`](./voice_agent_custom_nodes/) | iPhone (Flutter) | Custom nodes, VLM captions, ModelRoster |

The `tutor_*` examples are the complete code of the tutorials at
[docs.thestage.ai](https://docs.thestage.ai/tutorials/index.html); each
README links its tutorial.

Each example has its own `VERSION` file matching this SDK line. Pin the
SDK to tag `1.6.3` (see each README).
