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
# architecture): ONLY_PLATFORM=linux/arm64 ARCH_TAG=arm64 builds and
# smoke-tests that platform as $IMG:$VERSION-$ARCH_TAG and, with --push,
# pushes that tag only; tools/index.sh then joins the platforms under the
# version and upstream tags.
set -eu
NAME="$1"; shift
PUSH=0
[ "${1:-}" = "--push" ] && PUSH=1
cd "$(dirname "$0")/.."
[ -f "$NAME/image.env" ] || { echo "no $NAME/image.env"; exit 2; }
. "./$NAME/image.env"
REVISION="${REVISION:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}"
IMG="ghcr.io/heypcb/$NAME"
TAGS="-t $IMG:$VERSION -t $IMG:$UPSTREAM_TAG"
if [ -n "${ONLY_PLATFORM:-}" ]; then
  case ",$PLATFORMS," in *",$ONLY_PLATFORM,"*) ;; *) echo "$ONLY_PLATFORM is not one of $PLATFORMS"; exit 2;; esac
  case "${ARCH_TAG:-}" in ""|*[!a-z0-9]*) echo "ONLY_PLATFORM needs ARCH_TAG (e.g. arm64)"; exit 2;; esac
  PLATFORMS="$ONLY_PLATFORM"
  TAGS="-t $IMG:$VERSION-$ARCH_TAG"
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
    # An emulator the image runs itself, inputs from a timed script.
    python3 tools/emu_smoke.py --image "$SMOKE_IMG" --platform "$p" \
      --dir "$SMOKE_DIR" --exe "$SMOKE_EXE" --flash "$SMOKE_FLASH" \
      --mcu "$SMOKE_MCU" --led "$SMOKE_LED" --button "$SMOKE_BUTTON"
  else
    python3 tools/sidecar_smoke.py --image "$SMOKE_IMG" --platform "$p" \
      --dir "$SMOKE_DIR" --exe "$SMOKE_EXE" --lib "$SMOKE_LIB" --flash "$SMOKE_FLASH" \
      --mcu "$SMOKE_MCU" --led "$SMOKE_LED" --button "$SMOKE_BUTTON"
  fi
done
if [ "$PUSH" = 1 ] && [ -n "${ONLY_PLATFORM:-}" ]; then
  docker push "$SMOKE_IMG"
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
