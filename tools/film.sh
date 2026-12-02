#!/bin/sh
# The Nanolight walkthrough (src/film.zig), 26 seconds at
# 1080p: frames rendered offscreen (no window shows), the system's Sonoma
# wallpaper behind the panel, and a soft tick for each key pressed and a
# breath of air as the panel opens. macOS (the wallpaper and the film are).
#
#     tools/film.sh [out.mp4] [--light]
#     REEL=motion tools/film.sh [out.mp4]   # the motion reel instead
#     REEL=launch STAGE=1512x982 WALLPAPER=wall.png tools/film.sh [out.mp4]
#         # the release film's cut, for a 14-inch MacBook Pro's screen
#
# STAGE is the desktop's size in points, 1280x720 unless set; the frames
# are 1.5 pixels a point (`nanolight-film --stage=WxH --size` prints them).
# WALLPAPER is any picture, cut to fill the stage; Sonoma unless set.
set -eu
cd "$(dirname "$0")/.."
reel="${REEL:-}"
reel_flag=""
default_out=zig-out/nanolight/nanolight.mp4
if [ -n "$reel" ]; then
    reel_flag="--reel=$reel"
    default_out="zig-out/nanolight/nanolight-$reel.mp4"
fi
stage_flag=""
if [ -n "${STAGE:-}" ]; then stage_flag="--stage=$STAGE"; fi
out="${1:-$default_out}"
flag="${2:-}"
dir=zig-out/nanolight
mkdir -p "$dir" "$(dirname "$out")"
wall="${WALLPAPER:-$dir/wallpaper.jpg}"
if [ -z "${WALLPAPER:-}" ] && [ ! -f "$wall" ]; then
    src="/System/Library/Desktop Pictures/Sonoma.heic"
    sips -s format jpeg -s formatOptions 90 -Z 2560 "$src" --out "$dir/wallpaper-square.jpg" >/dev/null
    sips -c 1440 2560 "$dir/wallpaper-square.jpg" --out "$wall" >/dev/null
fi
zig build film -Doptimize=ReleaseFast
bin=zig-out/bin/nanolight-film
silent="$dir/silent.mp4"
# How long the chosen script runs (26.5 for the walkthrough), and its
# frames in pixels (1920x1080 unless STAGE says otherwise).
length=$("$bin" $reel_flag --length)
size=$("$bin" $stage_flag --size)
# The cover (the video's thumbnail, the README's picture): the real panel
# over src/backdrop.jpg, art made with OpenAI's image model.
"$bin" --wallpaper=src/backdrop.jpg --cover="$dir/cover.png"
sips -s format jpeg -s formatOptions 90 "$dir/cover.png" --out "$dir/cover.jpg" >/dev/null
"$bin" --wallpaper="$wall" $reel_flag $stage_flag $flag | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra -s "$size" -r 30 -i - \
    -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p "$silent"

tick="0.22*sin(2*PI*2600*t)*exp(-110*t)+0.16*sin(2*PI*1300*t)*exp(-70*t)"
graph="anullsrc=r=44100:cl=stereo,atrim=0:$length[m]"
mix="[m]"
n=1
ms() { awk -v s="$1" -v d="$2" 'BEGIN { v = (s + d) * 1000; if (v < 0) v = 0; printf "%d", v }'; }
while read -r kind at; do
    n=$((n + 1))
    case "$kind" in
    click) src="aevalsrc=exprs='$tick':d=0.08:s=44100"; at=$(ms "$at" 0) ;;
    cut) src="anoisesrc=d=0.6:c=pink:a=0.12:s=44100,highpass=f=600,lowpass=f=4500,afade=t=in:d=0.25,afade=t=out:st=0.25:d=0.35"; at=$(ms "$at" -0.2) ;;
    *) continue ;;
    esac
    graph="$graph;$src,aformat=channel_layouts=stereo,adelay=$at|$at[s$n]"
    mix="$mix[s$n]"
done <<CUES
$("$bin" $reel_flag --cues)
CUES
graph="$graph;${mix}amix=inputs=$n:normalize=0,alimiter=limit=0.9[a]"
ffmpeg -loglevel error -y -i "$silent" -i "$dir/cover.jpg" -filter_complex "$graph" \
    -map 0:v -map "[a]" -map 1:v -c:v copy -disposition:v:1 attached_pic -c:a aac -b:a 160k -movflags +faststart "$out"
rm -f "$silent"
echo "$out"
