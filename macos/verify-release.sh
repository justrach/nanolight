#!/bin/sh
# Checks a published release as someone who downloads it gets it: fetches
# the files from the release, and checks the update feed agrees with them,
# that Apple's ticket is stapled to each, that Gatekeeper takes them with the
# quarantine a browser leaves, and that the signed app runs and draws.
#
#   sh macos/verify-release.sh v0.2.7
#
# BASE overrides where the files come from (file:///..., to prove a bad
# release fails). Safe on a developer's Mac: files stay in a temporary
# directory, the app runs only headless (--nanoui-snapshot, never a window;
# it reads this Mac's settings, and writes none), and what's quarantined is
# assessed, never run.
# macos/verify-update.sh does what this can't: launches and updates for real.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)

tag=${1:?usage: sh macos/verify-release.sh vX.Y.Z}
version=${tag#v}
# The team every release is signed by; the updater refuses any other.
team=WWP9DLJ27P
base=${BASE:-https://github.com/justrach/nanolight/releases/download/$tag}
# The update's name changes at v0.2.16 (update-asset.sh).
. "$here/update-asset.sh"
macos_zip=$(archive_of "$tag")
dmg=nanolight-macos-arm64.dmg
pc="nanolight-windows-x86_64.zip nanolight-linux-x86_64.tar.gz nanolight-linux-aarch64.tar.gz"

work=$(mktemp -d /tmp/nanolight-verify.XXXXXX)
work=$(cd "$work" && pwd -P)
dl="$work/dl"
mnt="$work/mnt"
mkdir "$dl" "$mnt" "$work/home" "$work/zip" "$work/installed"
trap 'hdiutil detach "$mnt" -quiet -force 2>/dev/null; rm -rf "$work"' EXIT
cd /

fails=0
check() {
    name=$1
    shift
    if out=$("$@" 2>&1); then
        echo "ok    $name"
    else
        echo "FAIL  $name"
        printf '%s\n' "$out" | sed 's/^/      /'
        fails=$((fails + 1))
    fi
}

# ----- what each check asks -----

sum_of() { shasum -a 256 "$1" | cut -d' ' -f1; }

manifest() { # version | the sha256 of a file
    python3 -I -c '
import json, sys
m = json.load(open(sys.argv[1]))
print(m["version"] if sys.argv[2] == "version" else m["files"][sys.argv[2]]["sha256"])
' "$dl/manifest.json" "$1"
}

unlisted() { # a file the manifest must not name
    python3 -I -c '
import json, sys
sys.exit(1 if sys.argv[2] in json.load(open(sys.argv[1]))["files"] else 0)
' "$dl/manifest.json" "$1" || { echo "manifest.json lists $1"; return 1; }
}

unpublished() { # a file the release must not carry: asking for it is a 404
    case $base in
    file://*) [ ! -e "${base#file://}/$1" ] || { echo "the release carries $1"; return 1; } ;;
    *)
        code=$(curl -sL --retry 3 -r 0-0 -o /dev/null -w '%{http_code}' "$base/$1") || true
        [ "$code" = 404 ] || { echo "asking for $1 answered ${code:-nothing}, not 404"; return 1; }
        ;;
    esac
}

feed_version() { [ "$(manifest version)" = "$version" ] || { echo "manifest says $(manifest version)"; return 1; }; }

feed_sum() {
    want=$(manifest "$1") && got=$(sum_of "$dl/$1") && [ "$want" = "$got" ] || { echo "manifest $want, file $got"; return 1; }
}

side_sum() { # the .sha256 published beside a file
    want=$(cut -d' ' -f1 "$dl/$1.sha256") && got=$(sum_of "$dl/$1") && [ "$want" = "$got" ] || { echo ".sha256 $want, file $got"; return 1; }
}

# Asking for the ticket goes through Apple's CloudKit, which drops the
# connection now and then (error 68): a few tries, as package.sh.
stapled() {
    try=1
    until xcrun stapler validate "$1"; do
        [ "$try" -lt "${STAPLE_TRIES:-5}" ] || return 1
        sleep $((try * 10))
        try=$((try + 1))
    done
}

# "accepted" alone would pass on a Mac with Gatekeeper turned off.
notarized() { # spctl's arguments
    out=$(spctl -a -vvv "$@" 2>&1) || { echo "$out"; return 1; }
    echo "$out" | grep -q 'source=Notarized Developer ID' && echo "$out" | grep -q "($team)" || { echo "$out"; return 1; }
}

signed() { # strict signature, this team, hardened, timestamped
    codesign --verify --deep --strict "$1" || return 1
    info=$(codesign -dv --verbose=2 "$1" 2>&1)
    for want in "TeamIdentifier=$team" "flags=.*runtime" "Timestamp="; do
        echo "$info" | grep -q "$want" || { echo "no $want in:"; echo "$info"; return 1; }
    done
}

says_version() {
    got=$(plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist")
    [ "$got" = "$version" ] || { echo "Info.plist says $got"; return 1; }
}

same_build() { # the disk image's app and the update's are one signed build
    a=$(codesign -dvvv "$1" 2>&1 | grep '^CDHash=') && b=$(codesign -dvvv "$2" 2>&1 | grep '^CDHash=')
    [ -n "$a" ] && [ "$a" = "$b" ] || { echo "$a / $b"; return 1; }
}

# Built for the macOS it promises or one before (releases up to v0.2.14
# were for 14), never for the newer macOS it happened to be built on.
min_macos=26
built_for() {
    [ "$(lipo -archs "$1")" = arm64 ] || { lipo -archs "$1"; return 1; }
    minos=$(vtool -show-build "$1" | awk '$1 == "minos" {print $2}')
    [ -n "$minos" ] && [ "${minos%%.*}" -le "$min_macos" ] || { vtool -show-build "$1"; return 1; }
}

prints_version() {
    got=$("$1" --version)
    [ "$got" = "nanolight $version" ] || { echo "$got"; return 1; }
}

# Headless, with an alarm: a release that hangs fails instead of waiting.
draws() { # program, PNG
    env HOME="$work/home" CFFIXED_USER_HOME="$work/home" \
        perl -e 'alarm shift; exec @ARGV or die' 60 "$1" "--nanoui-snapshot=$2" || return 1
    w=$(sips -g pixelWidth "$2" | awk '/pixelWidth/ {print $2}')
    [ "${w:-0}" -gt 100 ] && [ "$(wc -c <"$2")" -gt 4096 ] || { echo "$w wide, $(wc -c <"$2") bytes"; return 1; }
}

holds() { # the program the portable updater looks for in its archive
    case $1 in
    *.zip) unzip -l "$dl/$1" | grep -q "nanolight-$version-windows-x86_64/nanolight.exe$" ;;
    *x86_64*) tar -tzf "$dl/$1" | grep -q "^nanolight-$version-linux-x86_64/nanolight$" ;;
    *) tar -tzf "$dl/$1" | grep -q "^nanolight-$version-linux-aarch64/nanolight$" ;;
    esac
}

quarantine() {
    xattr -r -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$1"
}

# ----- the checks -----

echo "== $tag from $base"
for f in manifest.json "$dmg" "$dmg.sha256" "$macos_zip" $pc; do
    curl -fsSL --retry 3 -o "$dl/$f" "$base/$f"
done
for f in $pc; do curl -fsSL --retry 3 -o "$dl/$f.sha256" "$base/$f.sha256"; done

check "manifest names $version" feed_version
for f in "$macos_zip" $pc; do check "manifest's sha256 of $f" feed_sum "$f"; done
# Copies on macOS 14 and 15 ask for the old name and never ask what a build
# runs on: given it, they would update to one for 26 that can't open.
if at_least "$tag" "$first_for_26"; then
    why="copies on macOS 14 and 15 would take a build for 26 they can't open"
    check "manifest doesn't list $old_asset ($why)" unlisted "$old_asset"
    check "release doesn't carry $old_asset ($why)" unpublished "$old_asset"
fi
for f in "$dmg" $pc; do check ".sha256 of $f" side_sum "$f"; done
for f in $pc; do check "$f holds the program" holds "$f"; done

quarantine "$dl/$dmg"
check "disk image is whole" hdiutil verify -quiet "$dl/$dmg"
check "disk image: signature holds" codesign --verify --strict "$dl/$dmg"
check "disk image: ticket stapled" stapled "$dl/$dmg"
check "disk image: Gatekeeper, quarantined" notarized -t open --context context:primary-signature "$dl/$dmg"

hdiutil attach "$dl/$dmg" -nobrowse -readonly -noautoopen -quiet -mountpoint "$mnt"
mounted="$mnt/Nanolight.app"
check "disk image offers Applications" test "$(readlink "$mnt/Applications")" = /Applications
check "disk image's app: signed, hardened" signed "$mounted"
check "disk image's app: ticket stapled" stapled "$mounted"
check "disk image's app: Gatekeeper" notarized -t exec "$mounted"
check "disk image's app: says $version" says_version "$mounted"

# Dragged to Applications, as a browser's download comes: assessed only. Run,
# macOS could ask about it on this screen.
installed="$work/installed/Nanolight.app"
ditto "$mounted" "$installed"
quarantine "$installed"
check "installed copy: Gatekeeper, quarantined" notarized -t exec "$installed"
check "installed copy: syspolicy_check" syspolicy_check distribution "$installed"
xattr -r -d com.apple.quarantine "$installed"
bin="$installed/Contents/MacOS/nanolight"
check "installed copy: arm64, for macOS $min_macos or before" built_for "$bin"
check "installed copy: runs, says $version" prints_version "$bin"
check "installed copy: runs hardened, draws" draws "$bin" "$work/panel.png"
[ -z "${KEEP_SNAPSHOT:-}" ] || cp "$work/panel.png" "$KEEP_SNAPSHOT" 2>/dev/null || true

ditto -x -k "$dl/$macos_zip" "$work/zip"
update="$work/zip/Nanolight.app"
check "update: signed, hardened" signed "$update"
check "update: ticket stapled" stapled "$update"
check "update: Gatekeeper" notarized -t exec "$update"
check "update: says $version" says_version "$update"
check "update is the disk image's build" same_build "$update" "$mounted"

echo
if [ "$fails" -gt 0 ]; then
    echo "$tag: $fails check(s) FAILED"
    exit 1
fi
echo "$tag: all checks passed"
