# image: ubuntu:24.04
# The Firefly ESC release build, in one place: CI runs this, and so does
# swarm_compute_hub for an untagged checkout. Run as root from the repo root
# inside the image above (arm64 or amd64), with the repo mounted:
#   docker run --rm -v "$PWD":/src -w /src ubuntu:24.04 bash ci/build.sh dist
# Builds the Kiwi's ESC target (FIREFLY_G20_F051, PWM) with the same compiler `make arm_sdk_install`
# provides (xPack arm-none-eabi-gcc 10.3.1-2.3), fetched for this machine's
# architecture, and leaves AM32_FIREFLY_G20_F051_<version>.bin and .hex in
# <outdir>. The version is
# VERSION_MAJOR.VERSION_MINOR in Inc/version.h as X.Y.0 when HEAD is the tag
# vX.Y.0; otherwise X.Y.0+g<sha> (".dirty" with local changes).
set -euo pipefail
OUT="${1:?usage: ci/build.sh <outdir>}"
cd "$(dirname "$0")/.."
# Spin-test branch: builds the bench spin test, NOT flight firmware.
TARGETS="FIREFLY_G20_F051_SPIN_TEST"
XPACK=10.3.1-2.3

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl git make python3 >/dev/null
git config --global --add safe.directory '*'

case "$(uname -m)" in
    aarch64) arch=linux-arm64 sha=6e3ee605079ba084836cd057022e16c28605f4068042cd14397976b836ea1a21 ;;
    x86_64)  arch=linux-x64   sha=559dcf1c2dfddac513110fe23da0ef254032c09967eaa901f075515d51818719 ;;
    *) echo "no xPack toolchain for $(uname -m)" >&2; exit 1 ;;
esac
tgz="/tmp/xpack-arm-none-eabi-gcc-$XPACK-$arch.tar.gz"
curl -fsSL -o "$tgz" "https://github.com/xpack-dev-tools/arm-none-eabi-gcc-xpack/releases/download/v$XPACK/$(basename "$tgz")"
echo "$sha  $tgz" | sha256sum -c --quiet -
tar -C /opt -xzf "$tgz"
PREFIX="/opt/xpack-arm-none-eabi-gcc-$XPACK/bin/arm-none-eabi-"

major=$(sed -nE 's/^#define VERSION_MAJOR[[:space:]]+([0-9]+).*/\1/p' Inc/version.h)
minor=$(sed -nE 's/^#define VERSION_MINOR[[:space:]]+([0-9]+).*/\1/p' Inc/version.h)
version="$major.$minor.0"
dirty=$(git status --porcelain --untracked-files=no --ignore-submodules=untracked | grep -q . && echo .dirty || true)
if [ "$(git tag --points-at HEAD | grep -cxF "v$version")" -eq 0 ] || [ -n "$dirty" ]; then
    version="$version+g$(git rev-parse --short=8 HEAD)$dirty"
fi
echo "AM32 Firefly $version"

rm -rf obj
# shellcheck disable=SC2086  # TARGETS is a word list
make -j"$(nproc)" ARM_SDK_PREFIX="$PREFIX" $TARGETS

mkdir -p "$OUT"
rm -f "$OUT"/AM32_*
for t in $TARGETS; do
    for ext in bin hex; do
        cp "obj/AM32_${t}_$major.$minor.$ext" "$OUT/AM32_${t}_$version.$ext"
    done
done
ls -l "$OUT"
