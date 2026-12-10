#!/usr/bin/env bash
# A short doctor's visit for a cough, two voices made with macOS `say`,
# as 16 kHz mono WAV. The patient asks about amoxicillin and the doctor
# says no: the trap a careless draft falls into.
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
i=0
doc() { i=$((i + 1)); say -v Daniel -o "$tmp/$(printf %03d $i).aiff" "$1"; }
pat() { i=$((i + 1)); say -v Samantha -o "$tmp/$(printf %03d $i).aiff" "$1"; }
doc "Good morning. What brings you in today?"
pat "I've had this cough for about five days now. It's worse at night."
doc "Any fever, chills or shortness of breath?"
pat "No fever. I feel a bit tired, but I can breathe fine."
doc "Let me check your temperature. It's thirty seven point two, that's normal."
doc "Your lungs sound clear. This looks like a viral upper respiratory infection."
pat "Do I need antibiotics, like amoxicillin?"
doc "No. It's a virus, so antibiotics won't help. Drink plenty of fluids and rest."
doc "If the fever goes above thirty eight point five, or the cough lasts more than two weeks, come back."
pat "Okay, thank you."
files=("$tmp"/*.aiff)
ffmpeg -loglevel error -y $(printf -- '-i %s ' "${files[@]}") \
    -filter_complex "concat=n=${#files[@]}:v=0:a=1" \
    -ar 16000 -ac 1 -c:a pcm_s16le sample_visit.wav
rm -rf "$tmp"
echo "wrote sample_visit.wav"
