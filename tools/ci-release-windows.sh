#!/bin/sh
# Beige ISP: the Windows x64 release build, run by release.yml on the owner's
# PC (a self-hosted GitHub Actions runner, label beige-builder) from the
# workflow's checkout -- or by hand from a clean checkout.
#
#   SLUG=Release-<N> tools/ci-release-windows.sh [jobs]
#
# Git Bash, with MSYS2 UCRT64 (cmake, ninja, libslirp, glib, zlib) in
# C:\msys64.  Builds a static beigeisp.exe, runs the tests, and writes
# beigeisp-Windows-64-$SLUG.zip (beigeisp.exe, COPYING) in the checkout.
set -eu
JOBS=${1:-3}
: "${SLUG:?SLUG is not set}"
UCRT=/c/msys64/ucrt64
[ -x "$UCRT/bin/cmake.exe" ] || { echo "no MSYS2 UCRT64 at $UCRT" >&2; exit 1; }
export PATH="$UCRT/bin:$PATH"

rm -rf build-release
cmake -S . -B build-release -G Ninja -DCMAKE_BUILD_TYPE=Release -DSTATIC_BUILD=ON -DBUILD_TESTING=ON
cmake --build build-release -j "$JOBS"
ctest --test-dir build-release --output-on-failure

d=beigeisp-Windows-64-$SLUG
rm -rf dist "$d.zip"
mkdir -p "dist/beigeisp"
strip -o dist/beigeisp/beigeisp.exe build-release/beigeisp.exe
cp COPYING dist/beigeisp/
(cd dist && cmake -E tar cf "../$d.zip" --format=zip beigeisp)
echo "Packaged $d.zip"
