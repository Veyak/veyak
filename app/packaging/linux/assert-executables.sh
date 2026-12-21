#!/usr/bin/env bash
# Assert that a built Veyak package ships its entry point executable.
#
# The CI bundle round-trips through the artifact store, which historically
# dropped the executable bit and shipped usr/lib/veyak/veyak as 0644 —
# /usr/bin/veyak then failed with "permission denied". This script fails
# the build if that ever regresses.
#
# Usage: assert-executables.sh <package-file>
# Supports: .pkg.tar.zst, .tar.gz (raw bundle), .deb, .rpm
set -euo pipefail

PKG="${1:?usage: assert-executables.sh <package-file>}"
fail() { echo "ASSERTION FAILED: $*" >&2; exit 1; }

check_tar_listing() {
    local listing="$1" bin_re="$2" need_link="${3:-no}"

    local bin_line
    bin_line=$(grep -E "^-.*[[:space:]](\./)?${bin_re}\$" <<< "$listing") \
        || fail "entry point '$bin_re' not found in $PKG"
    [[ "$bin_line" == -rwxr-xr-x* ]] \
        || fail "entry point is not 0755 in $PKG: $bin_line"

    if [[ "$need_link" == yes ]]; then
        grep -qE "^lrwxrwxrwx.*(\./)?usr/bin/veyak -> \.\./lib/veyak/veyak\$" <<< "$listing" \
            || fail "usr/bin/veyak -> ../lib/veyak/veyak symlink missing/wrong in $PKG"
    fi
}

case "$PKG" in
    *.pkg.tar.zst)
        check_tar_listing "$(tar -tvf "$PKG")" 'usr/lib/veyak/veyak' yes
        ;;
    *.tar.gz)
        check_tar_listing "$(tar -tvf "$PKG")" 'bundle/veyak'
        ;;
    *.deb)
        check_tar_listing "$(dpkg-deb -c "$PKG")" 'usr/lib/veyak/veyak' yes
        ;;
    *.rpm)
        # rpm --dump: path size mtime digest mode owner group isconfig isdoc rdev symlink
        dump=$(rpm -qp --dump "$PKG")
        mode=$(awk '$1 == "/usr/lib/veyak/veyak" {print $5}' <<< "$dump")
        [[ -n "$mode" ]] || fail "/usr/lib/veyak/veyak not found in $PKG"
        # rpm prints the mode with a leading zero (0100755) — normalize.
        mode="${mode#0}"
        [[ "$mode" == "100755" ]] \
            || fail "/usr/lib/veyak/veyak mode is $mode, want 100755 in $PKG"
        grep -qE '^/usr/bin/veyak .*\.\./lib/veyak/veyak$' <<< "$dump" \
            || fail "usr/bin/veyak symlink missing/wrong in $PKG"
        ;;
    *)
        fail "unknown package type: $PKG"
        ;;
esac

echo "OK: $PKG ships an executable entry point (0755)"
