#!/usr/bin/env bash
# Records a whole race through the real GameFlow with its sound, frame-exact (Movie Maker): the title screen (the
# race itself is chosen through GameFlow's API, without its menus), every stage with countdown and autopilot, result
# screens, route choices, ferries, race result – the sound as it leaves the game (after the Master volume), at the
# volume settings of a fresh user folder.
#   tools/audio/record_race.sh <arcade|modern> <out dir> [race id] [vehicle] [dwell s]
#     defaults: kiel_nuernberg, gran_turismo, 6 s on every screen
# Output in <out dir>: race_<profile>.flac (48 kHz stereo), race_<profile>.mp3 (to listen to) and race_<profile>.log
# (the run, with lines "ZEIT <game s> <screen>" – the time axis of the recording).
# The sound is written by tools/audio/record_race.gd (run_race.gd plus a WAV writer). Movie Maker only gives the
# clock; its video (always 1280×720, about 5.6 MB per second of game time) is cut back to nothing every 20 s while it
# runs – Godot writes on at its offset, the gap stays a hole in the file and takes no disk space. The picture is the
# Arcade renderer (the sound does not read the renderer, contract Rule 4). Kiel – Nürnberg: about an hour of game
# time, several hours here (llvmpipe). Needs xvfb-run, ffmpeg and truncate. Environment: GODOT, XDG_DATA_HOME
# (absolute; otherwise a temporary user folder). Package AU-E (docs/audio-modern.md §17).
set -uo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
PROFILE=${1:-}
OUT=${2:-}
RACE=${3:-kiel_nuernberg}
VEHICLE=${4:-gran_turismo}
DWELL=${5:-6}
case "$PROFILE" in
arcade | modern) ;;
*)
	sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
	exit 2
	;;
esac
[ -n "$OUT" ] || { echo "Ausgabeordner fehlt"; exit 2; }
for tool in xvfb-run ffmpeg truncate; do
	command -v "$tool" >/dev/null || { echo "$tool fehlt"; exit 2; }
done
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
OWN_HOME=""
case "${XDG_DATA_HOME:-}" in
/*) ;;
*)
	OWN_HOME=$(mktemp -d "${TMPDIR:-/tmp}/ce_record_race.XXXXXX")
	export XDG_DATA_HOME="$OWN_HOME"
	;;
esac
AVI="$OUT/race_$PROFILE.avi"
WAV="$OUT/race_$PROFILE.wav"
# the WAV goes only once the FLAC is there: a failed conversion must not lose hours of recording
trap 'rm -f "$AVI"; [ -s "$OUT/race_$PROFILE.flac" ] && rm -f "$WAV"; [ -n "$OWN_HOME" ] && rm -rf "$OWN_HOME"' EXIT
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
nice -n 10 xvfb-run -a -s "-screen 0 640x360x24" "$GODOT" --path . --rendering-driver opengl3 --audio-driver Dummy \
	--fixed-fps 60 --write-movie "$AVI" -s res://tools/audio/record_race.gd -- \
	--race="$RACE" --vehicle="$VEHICLE" --autopilot --timescale=1 --dwell="$DWELL" --timeline --max-seconds=30000 \
	--graphics=arcade --sound="$PROFILE" --audio-sync --record-wav="$WAV" >"$OUT/race_$PROFILE.log" 2>&1 &
pid=$!
while kill -0 "$pid" 2>/dev/null; do
	sleep 20
	[ -f "$AVI" ] && truncate -s 0 "$AVI"
done
wait "$pid"
code=$?
grep -E "^(RENNEN|RACE-RUN|RENNERGEBNIS|RECORD-WAV|FEHLER)" "$OUT/race_$PROFILE.log"
if ! ffmpeg -v error -y -i "$WAV" -c:a flac "$OUT/race_$PROFILE.flac" ||
	! ffmpeg -v error -y -i "$OUT/race_$PROFILE.flac" -c:a libmp3lame -q:a 2 "$OUT/race_$PROFILE.mp3"; then
	rm -f "$OUT/race_$PROFILE.flac"
	echo "==> FEHLER: Umwandlung gescheitert, die Aufnahme bleibt in $WAV"
	exit 1
fi
echo "==> $OUT/race_$PROFILE.flac (Exit $code)"
exit $code
