# tutor_support_assistant

The example behind the tutorial
[Build a support assistant for a delivery app](https://docs.thestage.ai/tutorials/source/on_device_support_assistant.html).
LFM3-1.7B runs on the device and answers a customer of a food delivery
app from their own orders, read through a small backend gateway, and
from help articles searched on the device with EmbeddingGemma 2. When
an item was missing, it drafts a refund request that the user confirms;
the model itself can't send one.

| | |
| --- | --- |
| Platform | Mac with Apple silicon, macOS 15+ |
| SDK | `1.6.0` (SwiftPM tag, see `Package.swift` and `VERSION`) |
| Models | LFM3-1.7B, EmbeddingGemma 2 (about 1.5 GB, first run) |
| Backend | `server/gateway.py`, Python 3.10+, standard library only |

## Run

```bash
# 1. the gateway (dev mode: fake attestation and sign-in)
cd examples/tutor_support_assistant/server
python3 gateway.py

# 2. the assistant, in another terminal
export TS_API_TOKEN=th_...     # app.thestage.ai, Profile, Access keys
cd examples/tutor_support_assistant
swift run -c release tutor_support_assistant
```

Try:

- `where is my pizza?` calls `list_my_orders` and answers with the
  Pizza Nonna order, about 12 minutes away.
- `the lemonade from yesterday was missing` reads order `A-1042` and
  drafts a 3.00 EUR refund; type `y` to send it, and the gateway answers
  `pending_review`.
- `how long do refunds take?` answers from the help articles.
- `show me order B-2001`: another user's order; the gateway returns 404.
- `I was charged twice for my pizza`: no refund draft. A draft needs the
  user to say an item was missing or wrong; anything else goes to a
  human agent.

`USER_SESSION=dev-ben` signs in as the other user. `GATEWAY_URL` points
at another gateway.

## Files

| File | What it is |
| --- | --- |
| `Sources/tutor_support_assistant/main.swift` | Steps 1 to 6 of the tutorial, in order |
| `Sources/tutor_support_assistant/help.swift` | The eight help articles |
| `server/gateway.py` | The reference gateway: session tokens, per-user order access, refund requests (Step 7) |

The gateway's dev mode is for trying the example only. Before real use,
replace `verify_attestation` and `verify_sign_in` in `gateway.py` with
App Attest / Play Integrity verification and your own sign-in, as the
tutorial's Step 7 describes.
