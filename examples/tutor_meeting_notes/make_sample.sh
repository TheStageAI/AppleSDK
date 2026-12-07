#!/usr/bin/env bash
# A short sales meeting (a rep and two contacts at a fictional bakery
# chain) made with macOS `say`, as 16 kHz mono WAV.
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
i=0
line() {
    i=$((i + 1))
    say -v "$1" -o "$tmp/$(printf %03d $i).aiff" "$2"
}
line Daniel "Thanks for making time. Last time you said order tracking takes too long in your stores."
line Samantha "Right. We have twelve stores, and each one spends about an hour a day on it."
line Karen "We can start in March if it stays under two thousand a month."
line Daniel "That works. I'll send a proposal for twelve stores by Friday."
line Samantha "Please include a pilot plan. I'll pick the three pilot stores this week."
line Karen "And we need the security questionnaire before we sign."
line Daniel "I'll send it with the proposal. Shall we meet again on the twentieth?"
line Samantha "Yes, the twentieth works."
files=("$tmp"/*.aiff)
ffmpeg -loglevel error -y $(printf -- '-i %s ' "${files[@]}") \
    -filter_complex "concat=n=${#files[@]}:v=0:a=1" \
    -ar 16000 -ac 1 -c:a pcm_s16le sample_meeting.wav
rm -rf "$tmp"
echo "wrote sample_meeting.wav"
