#!/bin/sh
# SPDX-License-Identifier: MIT
# Security checks for one image, every platform it carries, before it is
# published (README.md, "Security"):
#   1. its build history (docker history --no-trunc), env and labels hold no secret
#      or internal name;
#   2. it runs as a non-root user;
#   3. its filesystem holds no secret-bearing file (.env, keys, .ssh, git or
#      docker credentials, .netrc, .npmrc, .pypirc), no compiler or build
#      tool, no package cache;
#   4. gitleaks and trufflehog find nothing in the files this repository's
#      layers add (/opt/heypcb-*), and neither do the deny patterns.
#
#   tools/scan.sh ghcr.io/heypcb/esp32-qemu:1.0.0 linux/amd64,linux/arm64
#   tools/scan.sh ghcr.io/heypcb/nrf54l15-bsim:1.0.0 linux/amd64 "$SCAN_ALLOW_TOOLS" nrf54l15-bsim/scan-known.txt
#
# The third argument names the build tools an image may carry because running
# it means building (nrf54l15-bsim compiles the app it simulates): its
# image.env sets SCAN_ALLOW_TOOLS. Every other tool still fails the scan.
#
# The fourth names the findings an image's third-party sources are known to
# carry, each read and none a secret (a test vector, an example path in a
# comment): one "<check> <path from the image's root>" a line, the check one
# of file, gitleaks, trufflehog, deny; # starts a comment. A finding passes
# only when its check and its file are listed; any other still fails.
#
# Needs gitleaks and trufflehog on PATH (or GITLEAKS / TRUFFLEHOG set).
# SCAN_DENY_FILE may name extra patterns (one extended regex per line) that
# are not written in this repository: internal host or project names.
set -eu
IMG="$1"; PLATFORMS="$2"; ALLOW=" ${3:-} "; KNOWN="${4:-/dev/null}"
[ -r "$KNOWN" ] || { echo "cannot read $KNOWN"; exit 2; }
case "$KNOWN" in /*) ;; *) KNOWN="$PWD/$KNOWN" ;; esac
GITLEAKS="${GITLEAKS:-gitleaks}"; TRUFFLEHOG="${TRUFFLEHOG:-trufflehog}"
# A scanner that is not there scans nothing: stop rather than report it clean.
for t in "$GITLEAKS" "$TRUFFLEHOG"; do command -v "$t" >/dev/null || { echo "$t is not installed: nothing scanned"; exit 2; }; done
DENY='BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]{20}|github_pat_|gho_[A-Za-z0-9]{20}|xox[abp]-|AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20}|eyJhbGciOi|\.ts\.net|tailscale|supabase\.co|onrender\.com|srv-[a-z0-9]{20}|/home/[a-z]|/Users/[A-Za-z]'
if [ -n "${SCAN_DENY_FILE:-}" ] && [ -s "$SCAN_DENY_FILE" ]; then
  DENY="$DENY|$(grep -v '^#' "$SCAN_DENY_FILE" | grep -v '^$' | paste -sd'|')"
fi
fail=0
say() { printf '%s\n' "$*"; }
bad() { printf 'FAIL %s\n' "$*"; fail=1; }
# known <check> <path>: the pair is listed in $KNOWN.
known() { awk -v c="$1" -v p="$2" '{ sub(/#.*/, "") } $1 == c && $2 == p { f = 1 } END { exit !f }' "$KNOWN"; }
# unknown <check>: read "<path> <detail>" lines, print those $KNOWN does not list.
unknown() { while read -r path detail; do known "$1" "$path" || printf '%s %s\n' "$path" "$detail"; done; }
# A report's findings as "<path from the image's root> <what>" lines.
findings() {
  python3 -c '
import json, os, sys
kind, report, root = sys.argv[1:]
rows = json.load(open(report)) if kind == "gitleaks" else [json.loads(l) for l in open(report) if l.strip()]
for r in rows:
    if kind == "gitleaks":
        print(os.path.relpath(r["File"], root), r["RuleID"] + ":" + str(r["StartLine"]))
    elif "DetectorName" in r:
        f = r["SourceMetadata"]["Data"]["Filesystem"]
        print(os.path.relpath(f["file"], root), r["DetectorName"] + ":" + str(f.get("line", "")))
' "$@"
}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for p in $(echo "$PLATFORMS" | tr ',' ' '); do
  say "== $IMG ($p)"
  docker image inspect --platform "$p" "$IMG" --format '{{json .Config}}' > "$work/config.json"
  docker history --platform "$p" --no-trunc --format '{{.CreatedBy}}' "$IMG" > "$work/history.txt"
  user=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("User",""))' "$work/config.json")
  case "$user" in ""|0|root|0:0|root:root) bad "runs as root (User=\"$user\")";; *) say "ok   user $user";; esac
  if grep -aiEq "$DENY" "$work/config.json" "$work/history.txt"; then
    bad "history/env/labels match a deny pattern:"; grep -aiEo "$DENY" "$work/config.json" "$work/history.txt" | sort -u | head
  else say "ok   history, env, labels: no deny pattern"; fi
  cid=$(docker create --platform "$p" "$IMG")
  rm -rf "$work/root"; mkdir -p "$work/root"
  docker export "$cid" | tar -x -C "$work/root" 2>/dev/null || true
  docker rm "$cid" >/dev/null
  found=$(cd "$work/root" && find . \( -name '.env' -o -name '*.env' -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name '*.pem' -o -name '*.key' \
      -o -name '.ssh' -o -name '.git-credentials' -o -name '.netrc' -o -name '.npmrc' -o -name '.pypirc' -o -name '.secrets*' \
      -o -path './root/.docker' -o -path '*/.docker/config.json' -o -name '.git' \) -not -path './etc/ssl/*' -not -path './usr/share/*' -not -path './proc/*' 2>/dev/null \
      | sed 's|^\./||' | unknown file | head -20)
  [ -n "$found" ] && bad "secret-bearing files: $found" || say "ok   no secret-bearing files"
  tools=""
  allowed=""
  for t in gcc cc g++ c++ make ninja meson cmake pkg-config git curl wget python3 perl pip; do
    [ -e "$work/root/usr/bin/$t" ] || continue
    case "$ALLOW" in *" $t "*) allowed="$allowed $t" ;; *) tools="$tools $t" ;; esac
  done
  # perl-base is part of Ubuntu's essential set; it is the only one allowed.
  tools=$(echo "$tools" | sed 's/ perl//')
  [ -n "$tools" ] && bad "build tools left in the image:$tools" || say "ok   no compiler, build tool, git, curl, wget, python or pip${allowed:+, apart from the build tools its image.env allows:$allowed}"
  lists=$(find "$work/root/var/lib/apt/lists" -type f 2>/dev/null | grep -v lock | wc -l)
  debs=$(find "$work/root/var/cache/apt" -name '*.deb' -o -name '*.bin' 2>/dev/null | wc -l)
  [ "$lists" -eq 0 ] && [ "$debs" -eq 0 ] && say "ok   no apt lists or package cache" || bad "apt lists $lists, cached packages $debs"
  for d in "$work"/root/opt/heypcb-*; do
    [ -d "$d" ] || continue
    name=$(basename "$d")
    rm -f "$work/gl.json"
    "$GITLEAKS" dir "$d" --no-banner --redact -l error -f json -r "$work/gl.json" >/dev/null 2>"$work/gl.txt" || true
    if [ ! -s "$work/gl.json" ]; then bad "gitleaks dir $name did not run:"; cat "$work/gl.txt"
    else
      all=$(findings gitleaks "$work/gl.json" "$work/root")
      left=$(printf '%s\n' "$all" | grep . | unknown gitleaks || true)
      n=$(printf '%s\n' "$all" | grep -c . || true)
      [ -z "$left" ] && say "ok   gitleaks dir $name: no leaks ($n known)" || { bad "gitleaks dir $name:"; printf '%s\n' "$left" | head -20; }
    fi
    "$TRUFFLEHOG" filesystem "$d" --no-update --json --no-verification 2>/dev/null > "$work/th.json" || true
    all=$(findings trufflehog "$work/th.json" "$work/root")
    left=$(printf '%s\n' "$all" | grep . | unknown trufflehog || true)
    n=$(printf '%s\n' "$all" | grep -c . || true)
    [ -z "$left" ] && say "ok   trufflehog filesystem $name: 0 findings ($n known)" || { bad "trufflehog filesystem $name:"; printf '%s\n' "$left" | head -20; }
    # grep -a reads every file whole, as strings -n 5 did (no pattern is shorter than 5).
    all=$(cd "$work/root" && grep -raiEl "$DENY" "opt/$name" 2>/dev/null | while IFS= read -r f; do
      printf '%s %s\n' "$f" "$(grep -aiEo "$DENY" "$f" | sort -u | head -3 | tr '\n' ' ')"; done)
    left=$(printf '%s\n' "$all" | grep . | unknown deny || true)
    n=$(printf '%s\n' "$all" | grep -c . || true)
    [ -z "$left" ] && say "ok   deny patterns: none in $name ($n known files)" || { bad "deny patterns in $name:"; printf '%s\n' "$left" | head -20; }
  done
done
exit "$fail"
