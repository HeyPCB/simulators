#!/bin/sh
# SPDX-License-Identifier: MIT
# Build one image for every platform it lists, smoke-test each platform with
# the starter firmware, and (with --push) push it as
# ghcr.io/heypcb/<name>:<version> and :<upstream commit>.
#
#   REVISION=<commit of this repository> tools/build.sh esp32c3-qemu [--push]
#
# Needs Docker with the containerd image store (multi-platform images) and,
# on an amd64 host, arm64 emulation (binfmt) to build and run arm64.
#
# One platform alone (.github/workflows/build.yml, each on a runner of its own
# architecture): ONLY_PLATFORM=linux/arm64 builds and smoke-tests that
# platform as $IMG:$VERSION-arm64 (the platform's last part names the tag),
# and with `--save <file>` writes it to that file (docker save). Nothing is
# pushed from there: tools/publish.sh pushes the saved platforms only after
# every one of them passed, and joins them under the version and upstream tags.
set -eu
NAME="$1"; shift
PUSH=0
SAVE=""
case "${1:-}" in
  --push) PUSH=1 ;;
  --save) SAVE="${2:?--save needs a file}" ;;
esac
cd "$(dirname "$0")/.."
[ -f "$NAME/image.env" ] || { echo "no $NAME/image.env"; exit 2; }
. "./$NAME/image.env"
REVISION="${REVISION:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}"
IMG="ghcr.io/heypcb/$NAME"
TAGS="-t $IMG:$VERSION -t $IMG:$UPSTREAM_TAG"
if [ -n "${ONLY_PLATFORM:-}" ]; then
  case ",$PLATFORMS," in *",$ONLY_PLATFORM,"*) ;; *) echo "$ONLY_PLATFORM is not one of $PLATFORMS"; exit 2;; esac
  [ "$PUSH" = 0 ] || { echo "ONLY_PLATFORM builds one platform and pushes nothing: --save it, then tools/publish.sh"; exit 2; }
  # The tag's suffix is the platform's last part, as tools/publish.sh reads it.
  ARCH_TAG="${ONLY_PLATFORM##*/}"
  case "$ARCH_TAG" in ""|*[!a-z0-9]*) echo "cannot name a tag after $ONLY_PLATFORM"; exit 2;; esac
  PLATFORMS="$ONLY_PLATFORM"
  TAGS="-t $IMG:$VERSION-$ARCH_TAG"
elif [ -n "$SAVE" ]; then
  echo "--save takes one platform: set ONLY_PLATFORM"; exit 2
fi
echo "== build $IMG:$VERSION ($PLATFORMS) revision $REVISION"
# shellcheck disable=SC2086 # TAGS is two or four words
docker build --platform "$PLATFORMS" --build-arg VERSION="$VERSION" --build-arg REVISION="$REVISION" \
  --build-arg JOBS="${JOBS:-4}" $TAGS "$NAME"
SMOKE_IMG="$IMG:$VERSION"
[ -n "${ONLY_PLATFORM:-}" ] && SMOKE_IMG="$IMG:$VERSION-$ARCH_TAG"
for p in $(echo "$PLATFORMS" | tr ',' ' '); do
  echo "== smoke $SMOKE_IMG on $p"
  if [ "${SMOKE_KIND:-sidecar}" = emu ]; then
    # An emulator the image runs itself, inputs from a timed script. An image
    # that builds the firmware from source (SMOKE_APP: nrf54l15-bsim) gets the
    # probe's source, room in /tmp to build it, and names the UART it prints on.
    if [ -n "${SMOKE_APP:-}" ]; then fw="--app $SMOKE_APP"; else fw="--flash $SMOKE_FLASH"; fi
    # shellcheck disable=SC2086 # fw is two words
    python3 tools/emu_smoke.py --image "$SMOKE_IMG" --platform "$p" \
      --dir "$SMOKE_DIR" --exe "$SMOKE_EXE" $fw \
      --mcu "$SMOKE_MCU" --led "$SMOKE_LED" --button "$SMOKE_BUTTON" \
      --uart "${SMOKE_UART:-0}" --tmpfs-mb "${SMOKE_TMPFS_MB:-16}"
  else
    python3 tools/sidecar_smoke.py --image "$SMOKE_IMG" --platform "$p" \
      --dir "$SMOKE_DIR" --exe "$SMOKE_EXE" --lib "$SMOKE_LIB" --flash "$SMOKE_FLASH" \
      --mcu "$SMOKE_MCU" --led "$SMOKE_LED" --button "$SMOKE_BUTTON"
    # A second build of the same probe, when the image lists one (esp32s3-qemu:
    # QIO flash with octal PSRAM, an N8R8 module's build), with the words the
    # sidecar takes after its flash.
    if [ -n "${SMOKE2_FLASH:-}" ]; then
      echo "== smoke $SMOKE_IMG on $p: $SMOKE2_FLASH ${SMOKE2_EXTRA:-}"
      # shellcheck disable=SC2046 # one --extra per word
      python3 tools/sidecar_smoke.py --image "$SMOKE_IMG" --platform "$p" \
        --dir "$SMOKE_DIR" --exe "$SMOKE_EXE" --lib "$SMOKE_LIB" --flash "$SMOKE2_FLASH" \
        --mcu "$SMOKE_MCU" --led "$SMOKE_LED" --button "$SMOKE_BUTTON" \
        $(for w in ${SMOKE2_EXTRA:-}; do printf -- '--extra %s ' "$w"; done)
    fi
  fi
done
if [ -n "$SAVE" ]; then
  docker save --platform "$ONLY_PLATFORM" -o "$SAVE" "$SMOKE_IMG"
  ls -la "$SAVE"
  exit 0
fi
if [ "$PUSH" = 1 ]; then
  docker push "$IMG:$VERSION"
  docker push "$IMG:$UPSTREAM_TAG"
  # The registry links a multi-platform package to its repository from the
  # INDEX's annotations, not the images' labels: write the index again with
  # them, over exactly the platform images just tested and pushed.
  docker buildx imagetools create \
    --annotation "index:org.opencontainers.image.source=https://github.com/HeyPCB/simulators" \
    --annotation "index:org.opencontainers.image.description=$DESCRIPTION" \
    --annotation "index:org.opencontainers.image.licenses=$LICENSES" \
    --annotation "index:org.opencontainers.image.version=$VERSION" \
    --annotation "index:org.opencontainers.image.revision=$REVISION" \
    -t "$IMG:$VERSION" -t "$IMG:$UPSTREAM_TAG" "$IMG:$VERSION"
  docker buildx imagetools inspect "$IMG:$VERSION"
fi
