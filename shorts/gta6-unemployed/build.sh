#!/usr/bin/env bash
# Builds the "GTA 6 → unemployed" Short (9:16, 1080x1920, 30fps).
# Needs: bash, curl, ffmpeg + ffprobe (with libx264 and drawtext/libfreetype).
# Usage:  bash build.sh            -> writes final.mp4 next to this script
# Optional: FONT=/path/to/Bold.ttf bash build.sh
set -euo pipefail

cd "$(dirname "$0")"
WORK=work; ASSETS=assets
mkdir -p "$WORK" "$ASSETS"

BASE="https://d8j0ntlcm91z4.cloudfront.net/user_30nPrMsTfgL50xJuaGt44Idk5ke"

# ---------- font (bold, for captions) ----------
if [[ -z "${FONT:-}" ]]; then
  for f in \
    "/System/Library/Fonts/Supplemental/Arial Black.ttf" \
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf" \
    "C:/Windows/Fonts/ariblk.ttf" "C:/Windows/Fonts/arialbd.ttf" \
    /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf \
    /usr/share/fonts/TTF/DejaVuSans-Bold.ttf; do
    [[ -f "$f" ]] && FONT="$f" && break
  done
fi
[[ -n "${FONT:-}" ]] || { echo "No bold font found. Run: FONT=/path/to/font.ttf bash build.sh"; exit 1; }
FONT_ESC=${FONT//:/\\:}

# ---------- assets ----------
CLIPS=(
  hf_20261219_171720_5f465fb2-5d02-4abe-87dd-5b10475c5e59.mp4
  hf_20261219_171720_ec98eda6-116b-4abd-90ed-96ed67c85bab.mp4
  hf_20261219_171720_80a7a5ad-69af-431c-b26b-42631cb29d76.mp4
  hf_20261219_171720_07e8c9f0-33ba-47e8-ba7b-ef36f85be66f.mp4
  hf_20261219_171720_947ec29a-dc6c-4eef-94ce-00db6d836e99.mp4
  hf_20261219_171720_092a74fd-3c5c-4835-b61a-81c5eefd3ea4.mp4
  hf_20261219_171722_e2169dad-4679-490a-afc2-82f2f5a1cc3b.mp4
  hf_20261219_171721_1701ca4f-58fb-48cb-b582-d1ccdd5209a7.mp4
)
VOS=(
  hf_20261219_172801_67a295f3-8ab3-4c18-a692-96bffd2d47ad.wav
  hf_20261219_172758_0e072869-a1f9-4eb6-bc97-63355349a171.wav
  hf_20261219_172758_060557ab-0001-4d56-bdc6-cf1cedd5012c.wav
  hf_20261219_172757_87bb13c3-8415-4858-9005-b42683156faa.wav
  hf_20261219_172757_1152ff5d-9abc-4d54-97d3-b9695e082845.wav
  hf_20261219_172757_64b44f63-2a4a-4167-ae12-8d88517bc4ea.wav
  hf_20261219_172853_796e3f38-0259-4c2a-b9f2-6cde536c8c5e.wav
  hf_20261219_172852_e50ac454-1562-4a28-b906-312b3910123c.wav
)
SFX_CASH=hf_20261219_173034_b69bc7b8-083f-4087-b5ef-3c6ac5d0e701.mp3
SFX_COIN=hf_20261219_173034_2f697f76-03eb-4581-9aa0-e89d28a6a874.mp3
SFX_NEON=hf_20261219_173034_3b449779-268b-4d31-98f5-d267f9604b4a.mp3
SFX_WHOOSH=hf_20261219_173034_a9e6c649-4fe5-4b65-aecd-425af57823c9.mp3
SFX_SLIDER=hf_20261219_173034_3c3fdcba-70c9-4c8f-a1e9-fa1584bc7b13.mp3
SFX_SCRATCH=hf_20261219_173034_a710af2d-b12d-4100-8a8a-8d0c414e35bb.mp3

# Per shot: sound effect file ("" = none) and when it starts (seconds into the shot)
SFX=(  ""  "$SFX_NEON" "$SFX_CASH" "$SFX_COIN" "$SFX_SLIDER" ""  "$SFX_SCRATCH" "$SFX_WHOOSH" )
SFXAT=( 0   0.0         0.6         0.8         0.3           0   0.0            0.0 )
# Whoosh at the cut from shot 3 to shot 4 too:
EXTRA_WHOOSH_SHOT=4

# Caption text per shot (shown one word at a time, timed across the voice line)
CAPS=(
  "If you play GTA 6 every day, you'll be unemployed for the rest of your life."
  "Not because you're lazy. It's because of something called reward inflation."
  "In the game, you finish one mission, and earn two million dollars. In ten minutes."
  "In real life, you work eight hours, and earn ninety-six dollars. Before taxes."
  "Your brain runs on dopamine. Every big reward raises the bar."
  "Then the interviewer asks: what are your career goals?"
  "You say: owning a helicopter in Vice City."
  "But honestly? At least in the game, you have a job."
)

VO_LEAD=0.05   # silence before each line
VO_TAIL=0.15   # breathing room after each line
# Per shot: cut the voice line at this time (after speed-up); "" = keep whole line
VO_CUT=( "" "" "" "" 3.46 "" "" "" )
VO_SPEED=1.3  # voice speed-up (1.0 = original)
SCRATCH_LEAD=0.35  # shot 7: let the record scratch land before the line

fetch() { [[ -s "$ASSETS/$1" ]] || { echo "Downloading $1"; curl -fsSL "$BASE/$1" -o "$ASSETS/$1"; }; }
for f in "${CLIPS[@]}" "${VOS[@]}" "$SFX_CASH" "$SFX_COIN" "$SFX_NEON" "$SFX_WHOOSH" "$SFX_SLIDER" "$SFX_SCRATCH"; do fetch "$f"; done

dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }

: > "$WORK/list.txt"
for i in "${!CLIPS[@]}"; do
  n=$((i+1))
  clip="$ASSETS/${CLIPS[$i]}"; vo="$WORK/vo_$n.wav"
  # tighten the voice: cut long pauses down to a short beat, speed up slightly
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$ASSETS/${VOS[$i]}" \
    -af "silenceremove=start_periods=1:start_threshold=-35dB:stop_periods=-1:stop_duration=0.12:stop_threshold=-35dB:stop_silence=0.1,atempo=${VO_SPEED}${VO_CUT[$i]:+,atrim=end=${VO_CUT[$i]}}" \
    -ar 48000 "$vo"
  lead=$VO_LEAD; [[ $n -eq 7 ]] && lead=$SCRATCH_LEAD
  vod=$(dur "$vo")
  D=$(awk -v a="$lead" -v b="$vod" -v c="$VO_TAIL" 'BEGIN{printf "%.3f", a+b+c}')

  # one-word captions, evenly spread over the voice line
  read -r -a words <<< "${CAPS[$i]}"
  nw=${#words[@]}
  draw=""
  for w in "${!words[@]}"; do
    word=$(printf '%s' "${words[$w]}" | sed 's/[.,?:!]$//')
    tf="$WORK/cap_${n}_${w}.txt"; printf '%s' "$word" > "$tf"
    t0=$(awk -v l="$lead" -v d="$vod" -v k="$w" -v n="$nw" 'BEGIN{printf "%.3f", l+d*k/n}')
    t1=$(awk -v l="$lead" -v d="$vod" -v k="$w" -v n="$nw" -v D="$D" 'BEGIN{e=l+d*(k+1)/n; if(k==n-1)e=D; printf "%.3f", e}')
    draw+=",drawtext=fontfile='$FONT_ESC':textfile='$tf':fontsize=86:fontcolor=white:borderw=8:bordercolor=black:x=(w-text_w)/2:y=h*0.58:enable='between(t,$t0,$t1)'"
  done

  # audio inputs: voice (+ optional sfx, + optional extra whoosh)
  inputs=(-i "$clip" -i "$vo")
  amix="[1:a]aformat=sample_rates=48000:channel_layouts=stereo,adelay=$(awk -v l="$lead" 'BEGIN{printf "%d", l*1000}'):all=1,apad[a0];"
  labels="[a0]"; k=2
  if [[ -n "${SFX[$i]}" ]]; then
    inputs+=(-i "$ASSETS/${SFX[$i]}")
    ms=$(awk -v s="${SFXAT[$i]}" 'BEGIN{printf "%d", s*1000}')
    amix+="[$k:a]aformat=sample_rates=48000:channel_layouts=stereo,volume=0.55,adelay=$ms:all=1[a$k];"
    labels+="[a$k]"; k=$((k+1))
  fi
  if [[ $n -eq $EXTRA_WHOOSH_SHOT ]]; then
    inputs+=(-i "$ASSETS/$SFX_WHOOSH")
    amix+="[$k:a]aformat=sample_rates=48000:channel_layouts=stereo,volume=0.45[a$k];"
    labels+="[a$k]"; k=$((k+1))
  fi
  nin=$((k-1))
  amix+="${labels}amix=inputs=$nin:duration=first:normalize=0,atrim=duration=$D,asetpts=PTS-STARTPTS[a]"

  vf="[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30,tpad=stop_mode=clone:stop_duration=30,trim=duration=$D,setpts=PTS-STARTPTS${draw}[v]"

  echo "Shot $n: ${D}s"
  ffmpeg -hide_banner -loglevel error -y "${inputs[@]}" \
    -filter_complex "$vf;$amix" -map "[v]" -map "[a]" \
    -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r 30 \
    -c:a aac -b:a 192k -ar 48000 -ac 2 "$WORK/seg_$n.mp4"
  echo "file 'seg_$n.mp4'" >> "$WORK/list.txt"
done

ffmpeg -hide_banner -loglevel error -y -f concat -safe 0 -i "$WORK/list.txt" \
  -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a aac -b:a 192k \
  -af "loudnorm=I=-14:TP=-1.5:LRA=11" -ar 48000 -movflags +faststart final.mp4

echo "Done: $(pwd)/final.mp4  ($(dur final.mp4)s)"
