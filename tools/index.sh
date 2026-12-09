#!/bin/sh
# SPDX-License-Identifier: MIT
# Join an image's platforms, each built, smoke-tested and pushed on its own
# runner as ghcr.io/heypcb/<name>:<version>-<arch> (tools/build.sh with
# ONLY_PLATFORM), into one index tagged <version> and <upstream commit>, with
# the annotations that link the package to this repository (the registry
# reads them from the INDEX, not the images' labels).
#
#   REVISION=<commit of this repository> tools/index.sh esp32s3-qemu
set -eu
NAME="$1"
cd "$(dirname "$0")/.."
[ -f "$NAME/image.env" ] || { echo "no $NAME/image.env"; exit 2; }
. "./$NAME/image.env"
REVISION="${REVISION:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}"
IMG="ghcr.io/heypcb/$NAME"
SOURCES=""
for p in $(echo "$PLATFORMS" | tr ',' ' '); do
  SOURCES="$SOURCES $IMG:$VERSION-${p#linux/}"
done
echo "== index $IMG:$VERSION from$SOURCES"
# shellcheck disable=SC2086 # SOURCES is one word per platform
docker buildx imagetools create \
  --annotation "index:org.opencontainers.image.source=https://github.com/HeyPCB/simulators" \
  --annotation "index:org.opencontainers.image.description=$DESCRIPTION" \
  --annotation "index:org.opencontainers.image.licenses=$LICENSES" \
  --annotation "index:org.opencontainers.image.version=$VERSION" \
  --annotation "index:org.opencontainers.image.revision=$REVISION" \
  -t "$IMG:$VERSION" -t "$IMG:$UPSTREAM_TAG" $SOURCES
docker buildx imagetools inspect "$IMG:$VERSION"
