#!/bin/sh
# The 0.2.15 launch film: about 38 seconds, 1920x1080 at 30 fps, on pure
# black. A space black MacBook Pro out of the dark: a light gliding along its
# shut edge, the screen's glow spilling through the lid as it cracks open,
# then the reveal; its display plays the film tool's launch reel
# (src/film.zig) on the 14-inch's own 1512x982-point screen; then
# Nanosans, the app's new typeface, typed on the machine itself: its keys
# go down, the word appears on the display (the film tool's type reel), the
# camera pushes into the N's corner, which softens, and dissolves to the
# display's own corner; the laptop stands beside a comparison card, and the
# lid closes under the end card. macOS, with ffmpeg, Blender
# (/Applications/Blender.app, or $BLENDER) and Swift.
#
#     tools/launch.sh [out.mp4]          # zig-out/nanolight/nanolight-launch.mp4
#     PREVIEW=1 tools/launch.sh          # 640x360, 15 fps, fewer samples
#     STILLS=1 tools/launch.sh           # full-size stills, zig-out/launch/stills
#     ONLY=type tools/launch.sh          # the typeface's beat alone rendered again
#     ONLY=corner tools/launch.sh        # its last shot (the display's corner) alone
#
# ONLY=type keeps every 3D frame outside the typeface's beat (renumbering
# those after it if its length changed) and renders the beat's frames
# again, then draws and encodes the whole film. Geist Bold (the corner
# Nanosans softens) is fetched from justrach/nanofont into zig-out/launch.
#
# The model is a MacBook Pro 14-inch (M5) glTF, never kept in the
# repository: $MACBOOK, or the path below. Its own wallpaper is the
# desktop. Work goes in zig-out/launch; 3D frames already rendered for the
# same timeline and screen frames are kept (FORCE=1 renders them again).
#
# SCREEN_FRAMES=dir uses a folder of NNNN.png (2268x1473, any count, 30 fps)
# for the display instead of running the film tool; the end card's numbers
# then come from dir/stderr.txt (the film tool's) or $APPS and $SLOWEST_US.
# PLACEHOLDER=1 stands the motion reel in for the launch reel.
set -eu
cd "$(dirname "$0")/.."
out="${1:-zig-out/nanolight/nanolight-launch.mp4}"
dir=zig-out/launch
blender="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
model="${MACBOOK:-$HOME/Downloads/macbook-pro-14-inch-m5/source/macbook_pro_14_inch_M5.glb}"
version="${VERSION:-0.2.15}"
export NANO_DMG_BYTES="${NANO_DMG_BYTES:-1725790}"
preview="${PREVIEW:-0}"
force="${FORCE:-0}"
mkdir -p "$dir" "$(dirname "$out")"
[ -f "$model" ] || { echo "tools/launch.sh: no model at $model (set MACBOOK)" >&2; exit 1; }

# The desktop: the model's own wallpaper, at the display's shape (the
# film tool would crop the squeezed texture; this unsqueezes it, as the
# model's display shows it).
wall="$dir/wallpaper.jpg"
if [ ! -f "$wall" ]; then
    tex="$(dirname "$(dirname "$model")")/textures/BpRGnHiBWCtcdeB_10.png"
    # The texture is squeezed to 2:1; the display it covers is 1.538:1.
    ffmpeg -loglevel error -y -i "$tex" -vf "scale=2268:1473:flags=lanczos" -q:v 2 "$wall"
fi

# The screen: the film tool's launch reel on the 14-inch MacBook Pro's
# screen (1512x982 points, 2268x1473 pixels) at 30 fps, its
# measurements (the apps indexed, the slowest key) from its stderr.
if [ -n "${SCREEN_FRAMES:-}" ]; then
    screen="$SCREEN_FRAMES"
else
    screen="$dir/screen"
    zig build film -Doptimize=ReleaseFast
    bin=zig-out/bin/nanolight-film
    rm -rf "$screen"
    mkdir -p "$screen"
    if [ "${PLACEHOLDER:-0}" = 1 ]; then
        # The motion reel's 1440x936 stage, scaled to the launch reel's
        # size, its first 14 seconds (until the launch reel exists).
        "$bin" --reel=motion --wallpaper="$wall" 2>"$screen/stderr.txt" |
            ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra -s 1920x1080 -r 30 -i - -frames:v 420 \
                -vf "crop=1440:936:0:0,scale=2268:1473:flags=lanczos" -start_number 1 "$screen/%04d.png"
    else
        size=$("$bin" --stage=1512x982 --size)
        "$bin" --reel=launch --stage=1512x982 --version="$version" --wallpaper="$wall" 2>"$screen/stderr.txt" |
            ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra -s "$size" -r 30 -i - -start_number 1 "$screen/%04d.png"
    fi
fi
# The typeface's beat: the film tool's type reel (the word typed on black
# in Nanosans) for the display, when its keys go down (its cues), and the
# N's box on its frames (for the camera and the overlay's vector N).
typedir="$dir/type"
if [ -z "${SCREEN_FRAMES:-}" ] || [ ! -f "$typedir/0001.png" ]; then
    [ -x zig-out/bin/nanolight-film ] || zig build film -Doptimize=ReleaseFast
    rm -rf "$typedir"
    mkdir -p "$typedir"
    tsize=$(zig-out/bin/nanolight-film --stage=1512x982 --size)
    zig-out/bin/nanolight-film --reel=type --stage=1512x982 2>/dev/null |
        ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra -s "$tsize" -r 30 -i - -start_number 1 "$typedir/%04d.png"
    zig-out/bin/nanolight-film --reel=type --cues | sed -n 's/^click //p' >"$typedir/keys.txt"
fi
type_n=$(ls "$typedir" | grep -c '^[0-9][0-9]*\.png$')
# The display's corner, close, after the letter's: the bare desktop's top
# left (160 x 100 points) drawn at 16 pixels a point, so the macro is as
# sharp as a Retina screen that close (at 1.5 it was blown up 8 times).
# Its wallpaper is the same picture made 8192 wide and softened, so the
# texture's own pixels don't show as streaks that close.
corner="$dir/corner.png"
if [ ! -f "$corner" ] || [ "$wall" -nt "$corner" ]; then
    [ -x zig-out/bin/nanolight-film ] || zig build film -Doptimize=ReleaseFast
    tex="$(dirname "$(dirname "$model")")/textures/BpRGnHiBWCtcdeB_10.png"
    ffmpeg -loglevel error -y -i "$tex" -vf "scale=8192:5320:flags=bicubic,gblur=sigma=6" -q:v 2 "$dir/wallpaper-corner.jpg"
    zig-out/bin/nanolight-film --reel=launch --stage=1512x982 --version="$version" --wallpaper="$dir/wallpaper-corner.jpg" \
        --scale=16 --view=0,0,160,100 --still=13.9:"$corner" 2>/dev/null
fi
geist="$dir/fonts/Geist-Bold.ttf"
if [ ! -f "$geist" ]; then
    mkdir -p "$dir/fonts"
    gh api repos/justrach/nanofont/contents/sources/geist/Geist-Bold.ttf -H "Accept: application/vnd.github.raw" >"$geist.part" &&
        mv "$geist.part" "$geist" || { rm -f "$geist.part"; echo "tools/launch.sh: no Geist Bold; the corner shows no sharp corner" >&2; }
fi
count=$(ls "$screen" | grep -c '^[0-9][0-9]*\.png$')
[ "$count" -gt 0 ] || { echo "tools/launch.sh: no NNNN.png in $screen" >&2; exit 1; }
# "nanolight-film: 123 apps, the slowest key 6.8 µs"
stats=$(cat "$screen/stderr.txt" 2>/dev/null | sed -n 's/.*: \([0-9][0-9]*\) apps, the slowest key \([0-9.][0-9.]*\) .*/\1 \2/p' | tail -1)
apps="${APPS:-${stats%% *}}"
slowest="${SLOWEST_US:-${stats##* }}"
[ -n "$apps" ] && [ -n "$slowest" ] || { echo "tools/launch.sh: no measurements (set APPS and SLOWEST_US)" >&2; exit 1; }

# The timeline, in seconds. The opening (macbook.py's): the edge macro to
# 2.7 s, the gap (the screen's glow first spilling out at `glow`), then the
# lid rising as the camera pulls back, settling at 8 s as the reel's panel
# appears (PANEL_AT into the reel, its first frame held until then). The
# screen run ends (`pull`) as the reel's panel has gone; a dip to black and
# the typeface's beat: the keys typing from 0.4 s on (the type reel's own
# cues, the reel playing on the display from `pull`), up to the screen, the
# push in, the overlay's vector N (`hand`, 4.9 s on), the dissolve to the
# display's corner (`match`, 6.7 s on), a dip to the comparison (`comp`,
# 8.4 s on), which holds 5.4 s; the end card 4.4 s.
panel_at="${PANEL_AT:-1.0}"
glow=3.3
eval "$(awk -v n="$count" -v p="$panel_at" 'BEGIN {
    settle = 8.0; start = settle - p; pull = start + n / 30 - 0.8
    hand = pull + 4.9; dissolve = pull + 6.7; comp = pull + 8.4; shut = comp + 5.4
    printf "start=%.3f pull=%.3f hand=%.3f match=%.3f comp=%.3f close=%.3f total=%.3f\n", start, pull, hand, dissolve, comp, shut, shut + 4.4 }')"
keys=$(awk -v p="$pull" '{ printf "%s%.3f", (NR > 1 ? "," : ""), p + $1 }' "$typedir/keys.txt")
arc="900,560,240"
timeline="n=$count start=$start glow=$glow pull=$pull hand=$hand match=$match comp=$comp close=$close total=$total"
beat="keys=$keys type_frames=$PWD/$typedir type_n=$type_n arc=$arc corner_frame=$PWD/$corner corner_view=0,0,160,100"
echo "tools/launch.sh: $count screen frames; $timeline"

# The type: compiled once, drawn over every frame.
overlay="$dir/overlay"
if [ ! -x "$overlay" ] || [ tools/launch/overlay.swift -nt "$overlay" ]; then
    swiftc -O -o "$overlay" tools/launch/overlay.swift
fi
n_box=$("$overlay" measure "$typedir/$(printf %04d "$type_n").png")
beat="$beat n_box=$n_box handover=$PWD/$dir/handover.txt"
type="start=$start pull=$pull hand=$hand match=$match comp=$comp close=$close total=$total version=$version apps=$apps slowest=$slowest icon=src/icon-256.png handover=$dir/handover.txt n_box=$n_box arc=$arc geist=$geist"

# Blender's frames, kept between runs for the same model, script,
# timeline and screen frames.
render() {   # out dir, extra keys, frame step
    stamp=$( (echo "$model $timeline $beat $2"; cat tools/launch/macbook.py; cat "$screen"/[0-9]*.png "$typedir"/[0-9]*.png) | md5 -q)
    if [ "${ONLY:-}" = corner ] && [ -d "$1" ] && [ "$force" != 1 ]; then
        only_corner "$1"
        echo "$stamp" >"$1/stamp"
    elif [ "${ONLY:-}" = type ] && [ -d "$1" ] && [ "$force" != 1 ]; then
        only_type "$1" "$3"
        echo "$stamp" >"$1/stamp"
    elif [ "$force" = 1 ] || [ "$(cat "$1/stamp" 2>/dev/null)" != "$stamp" ]; then
        rm -rf "$1"
        mkdir -p "$1"
        echo "$stamp" >"$1/stamp"
    fi
    echo "$pull $comp" >"$1/beat"
    "$blender" -b --factory-startup --python tools/launch/macbook.py -- \
        "$model" "$PWD/$screen" "$PWD/$1" $timeline $beat $2 | grep --line-buffered 'macbook.py:' || true
    last=$(awk -v t="$total" -v s="$3" 'BEGIN { l = int(t * 30 + 0.5); print l - (l - 1) % s }')
    [ -f "$1/$(printf %04d "$last").png" ] || { echo "tools/launch.sh: Blender stopped before frame $last" >&2; exit 1; }
}

# ONLY=type: the frames of the typeface's beat (from `pull` to `comp`) go,
# to be rendered again; those after it move by the beat's change in length
# (the old beat's ends from dir/beat; else round three's, 6.4 s long).
only_type() {   # render dir, frame step
    old=$(cat "$1/beat" 2>/dev/null || awk -v p="$pull" 'BEGIN { printf "%.3f %.3f", p, p + 6.4 }')
    eval "$(echo "$old" | awk -v c="$comp" -v s="$2" '{
        from = int($1 * 30 + 0.5) + 1; old_end = int($2 * 30 + 0.5) + 1; new_end = int(c * 30 + 0.5) + 1
        printf "from=%d old_end=%d new_end=%d d=%d\n", from, old_end, new_end, new_end - old_end }')"
    last_old=$(ls "$1" | grep '^[0-9][0-9]*\.png$' | sort | tail -1 | sed 's/\.png$//; s/^0*//')
    # A step of 2 and an odd shift: the frames after can't keep their
    # numbers' parity, so they go too.
    if [ $(( d % ${2:-1} )) -ne 0 ]; then
        f="$from"
        while [ "$f" -le "${last_old:-0}" ]; do rm -f "$1/$(printf %04d "$f").png"; f=$((f + 1)); done
        return
    fi
    f="$from"
    while [ "$f" -lt "$old_end" ]; do rm -f "$1/$(printf %04d "$f").png"; f=$((f + 1)); done
    if [ "$d" -gt 0 ]; then
        f="${last_old:-0}"
        while [ "$f" -ge "$old_end" ]; do
            [ -f "$1/$(printf %04d "$f").png" ] && mv "$1/$(printf %04d "$f").png" "$1/$(printf %04d $((f + d))).png"
            f=$((f - 1))
        done
    elif [ "$d" -lt 0 ]; then
        f="$old_end"
        while [ "$f" -le "${last_old:-0}" ]; do
            [ -f "$1/$(printf %04d "$f").png" ] && mv "$1/$(printf %04d "$f").png" "$1/$(printf %04d $((f + d))).png"
            f=$((f + 1))
        done
    fi
    echo "tools/launch.sh: kept the frames outside $from..$((new_end - 1)) (those after moved by $d)"
}

# ONLY=corner: the frames of the beat's last shot (from just before
# `match` to `comp`) go, to be rendered again; the beat's length is as it was.
only_corner() {   # render dir
    eval "$(awk -v m="$match" -v c="$comp" 'BEGIN { printf "from=%d to=%d\n", int((m - 0.05) * 30) + 1, int(c * 30 + 0.5) + 1 }')"
    f="$from"
    while [ "$f" -lt "$to" ]; do rm -f "$1/$(printf %04d "$f").png"; f=$((f + 1)); done
    echo "tools/launch.sh: kept the frames outside $from..$((to - 1))"
}

if [ "${STILLS:-0}" = 1 ]; then
    # The moments: the edge macro, the gap's glow on the keys, the keyboard
    # backlit as the camera rises past it, the hero under the title as the
    # panel appears; the screen close on the search ("fb") and on Settings;
    # the typeface's beat: the keys mid-typing, the rise to the screen, the
    # word and its line, the push in, the sharp corner, the softened one,
    # the display's corner; the comparison; the end.
    at=$(awk -v s="$start" -v p="$pull" -v h="$hand" -v m="$match" -v k="$comp" -v c="$close" -v t="$total" 'BEGIN {
        printf "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", 1.5, 5.0, 6.3, s + 1.4,
            s + 3.9, s + 7.0, p + 1.1, p + 2.2, p + 3.4, p + 4.4, h + 1.15, h + 1.75, m + 0.4, c - 0.6, t - 0.9 }')
    mkdir -p "$dir/stills"
    "$blender" -b --factory-startup --python tools/launch/macbook.py -- \
        "$model" "$PWD/$screen" "$PWD/$dir/stills" $timeline $beat "stills=$at" | grep 'macbook.py:' || true
    for s in $(echo "$at" | tr , ' '); do
        f=$(printf %05.2f "$s")
        "$overlay" "$dir/stills" 1 $type "still=$s" "frame=$dir/stills/still-$f.png" "out=$dir/stills/deep-$f.png"
        # 8 bits for looking at (some viewers band 16-bit PNGs' gradients).
        ffmpeg -loglevel error -y -i "$dir/stills/deep-$f.png" -vf format=rgb24 "$dir/stills/launch-$f.png"
        rm -f "$dir/stills/deep-$f.png"
        echo "$dir/stills/launch-$f.png"
    done
    exit 0
fi

if [ "$preview" = 1 ]; then
    frames="$dir/render-preview"
    render "$frames" preview=1 2
    step=2
    rate=15
    crf=20
    size=640x360
else
    frames="$dir/render"
    render "$frames" "" 1
    step=1
    rate=30
    crf=16
    size=1920x1080
fi
# 16 bits a channel all the way here, so the one step down to 8 bits
# dithers (error diffusion): the soft falloffs into black don't band, and
# black stays black. x264's aq-mode 3 spends its bits on the dark parts.
"$overlay" "$frames" "$step" $type |
    ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba64le -s "$size" -r "$rate" -i - \
        -vf "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int:sws_dither=ed,format=yuv420p" \
        -c:v libx264 -preset slow -crf "$crf" -tune film -x264-params aq-mode=3 \
        -color_primaries bt709 -color_trc bt709 -colorspace bt709 -r "$rate" "$dir/silent.mp4"

# The sound, all synthesised and quiet: a low pad that swells out of
# silence through the opening and runs under everything (Fmaj9; Csus2 for
# the typeface; Dm9 for the comparison; Bbmaj7 under the end card), room
# tone, a soft chime as the screen's glow first spills through the gap, a
# struck-metal ting on the match cut and a breath of air as the word is
# revealed, and a bell for the name.
chord() {   # the pad's frequencies at time t: a chord a section
    echo "if(lt(t,$pull),$1,if(lt(t,$comp),$2,if(lt(t,$close),$3,$4)))"
}
voices=""
for v in "87.31 65.41 73.42 58.27" "174.61 130.81 146.83 116.54" "220 196 174.61 146.83" "261.63 293.66 220 174.61" "392 392 329.63 293.66"; do
    set -- $v
    f=$(chord "$1" "$2" "$3" "$4")
    voices="$voices+0.045*(sin(2*PI*$f*t)+0.5*sin(2*PI*$f*1.003*t))"
done
pad="0$voices"
fadeout=$(awk -v t="$total" 'BEGIN { print t - 1.6 }')
graph="aevalsrc=exprs='$pad|$pad':s=48000:d=$total,lowpass=f=1100,aecho=0.8:0.85:140|310:0.3|0.18,afade=t=in:st=0.3:d=4.5,afade=t=out:st=$fadeout:d=1.6[pad];anoisesrc=d=$total:c=pink:a=0.004:s=48000,lowpass=f=450,aformat=channel_layouts=stereo[room]"
ms() { awk -v s="$1" 'BEGIN { printf "%d", s * 1000 }'; }
on=$(ms "$glow")
name=$(ms "$(awk -v c="$close" 'BEGIN { print c + 1.25 }')")
graph="$graph;aevalsrc=exprs='0.10*sin(2*PI*1760*t)*exp(-6*t)+0.06*sin(2*PI*2637*t)*exp(-9*t)':d=1.2:s=48000,aformat=channel_layouts=stereo,adelay=$on|$on[on]"
graph="$graph;aevalsrc=exprs='0.11*sin(2*PI*880*t)*exp(-2.6*t)+0.06*sin(2*PI*1318.5*t)*exp(-3.4*t)+0.035*sin(2*PI*1760*t)*exp(-4.5*t)':d=2.5:s=48000,aformat=channel_layouts=stereo,adelay=$name|$name[name]"
ting=$(ms "$match")
air=$(ms "$(awk -v p="$pull" 'BEGIN { print p + 3.4 }')")
graph="$graph;aevalsrc=exprs='0.07*sin(2*PI*1046.5*t)*exp(-3.2*t)+0.04*sin(2*PI*2888*t)*exp(-6*t)+0.02*sin(2*PI*5650*t)*exp(-11*t)':d=2:s=48000,aformat=channel_layouts=stereo,adelay=$ting|$ting[ting]"
graph="$graph;anoisesrc=d=2.6:c=pink:a=0.05:s=48000,highpass=f=400,lowpass=f=3000,afade=t=in:d=1.6,afade=t=out:st=1.6:d=1.0,aformat=channel_layouts=stereo,adelay=$air|$air[air]"
# The eight keys, a soft tick each (the film tool's tick, quieter).
mix="[pad][room][on][name][ting][air]"
inputs=6
i=0
for k in $(echo "$keys" | tr , ' '); do
    i=$((i + 1))
    at=$(ms "$k")
    f=$((2500 + (i % 3) * 170))
    graph="$graph;aevalsrc=exprs='0.13*sin(2*PI*$f*t)*exp(-110*t)+0.09*sin(2*PI*$((f / 2))*t)*exp(-70*t)':d=0.08:s=48000,aformat=channel_layouts=stereo,adelay=$at|$at[k$i]"
    mix="$mix[k$i]"
    inputs=$((inputs + 1))
done
graph="$graph;${mix}amix=inputs=$inputs:normalize=0,alimiter=limit=0.89,loudnorm=I=-18:TP=-1.5:LRA=11[a]"
ffmpeg -loglevel error -y -i "$dir/silent.mp4" -filter_complex "$graph" -map 0:v -map "[a]" \
    -c:v copy -c:a aac -b:a 192k -ar 48000 -movflags +faststart -t "$total" "$out"
echo "$out"
