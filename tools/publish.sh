#!/bin/sh
# SPDX-License-Identifier: MIT
# Publish an image whose platforms were each built and smoke-tested apart
# (tools/build.sh with ONLY_PLATFORM and --save, .github/workflows/build.yml):
# load every saved platform, push each as ghcr.io/heypcb/<name>:<version>-<arch>,
# then join them into one index tagged <version> and <upstream commit>, with
# the annotations that link the package to this repository (the registry
# reads them from the INDEX, not the images' labels). It refuses unless every
# platform image.env lists is among the files: a platform that did not pass
# is never published beside one that did.
#
#   REVISION=<commit of this repository> tools/publish.sh esp32s3-qemu <saved.tar>...
set -eu
NAME="$1"; shift
cd "$(dirname "$0")/.."
[ -f "$NAME/image.env" ] || { echo "no $NAME/image.env"; exit 2; }
. "./$NAME/image.env"
REVISION="${REVISION:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}"
IMG="ghcr.io/heypcb/$NAME"
for f in "$@"; do docker load -i "$f"; done
SOURCES=""
for p in $(echo "$PLATFORMS" | tr ',' ' '); do
  tag="$IMG:$VERSION-${p##*/}"
  docker image inspect "$tag" >/dev/null 2>&1 || { echo "no tested $p image ($tag) among the files: nothing published"; exit 2; }
  SOURCES="$SOURCES $tag"
done
for tag in $SOURCES; do docker push "$tag"; done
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
