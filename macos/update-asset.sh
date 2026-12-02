# The Mac's update in each release, for the checks that fetch and serve it
# (sourced by verify-release.sh and verify-update.sh).
#
# Releases up to v0.2.15, for macOS 14 and later, carry
# nanolight-macos-arm64.zip; from v0.2.16, for macOS 26 only, they carry
# nanolight-macos26-arm64.zip (src/main.zig) and never the old name, which
# copies on macOS 14 and 15 ask for: they would take a build they can't open.
# 0.2.15, the bridge, asks for the new name on macOS 26, the old one before.
old_asset=nanolight-macos-arm64.zip
new_asset=nanolight-macos26-arm64.zip
first_for_26=0.2.16

at_least() { # version, version: whether the first is the second or later
    _v1=${1#v}. _v2=${2#v}.
    while [ -n "$_v1$_v2" ]; do
        _x=${_v1%%.*} _y=${_v2%%.*}
        _x=${_x%%-*} _y=${_y%%-*}
        [ "${_x:-0}" -eq "${_y:-0}" ] || { [ "${_x:-0}" -gt "${_y:-0}" ]; return; }
        _v1=${_v1#*.} _v2=${_v2#*.}
    done
}

archive_of() { # tag: the update that release carries
    if at_least "$1" "$first_for_26"; then echo "$new_asset"; else echo "$old_asset"; fi
}

asks_for() { # tag: the update that release's copy asks for, on this Mac
    if at_least "$1" "$first_for_26" || { at_least "$1" 0.2.15 && at_least "$(sw_vers -productVersion)" 26; }; then
        echo "$new_asset"
    else
        echo "$old_asset"
    fi
}
