#!/bin/sh
# Resolve the code-signing identity for XYZLCU builds.
#
# Usage: scripts/signing-identity.sh [REQUESTED]
#   REQUESTED (optional): an explicit identity name, SHA-1, or "-" (ad-hoc).
#
# Prints two lines:
#   <identity>            "-" means ad-hoc
#   <kind>                developer-id | adhoc | other
#
# Without REQUESTED, the first valid "Developer ID Application" certificate in
# the keychain search list is used, so release builds on a maintainer Mac are
# signed with the official Apple Developer ID automatically. Contributors
# without such a certificate fall back to ad-hoc signing ("-").
set -eu

requested="${1:-}"

kind_of() {
  case "$1" in
    -) echo adhoc ;;
    "Developer ID Application:"*) echo developer-id ;;
    *)
      if security find-identity -v -p codesigning 2>/dev/null \
          | grep -F "$1" | grep -q '"Developer ID Application:'; then
        echo developer-id
      else
        echo other
      fi ;;
  esac
}

if [ -n "$requested" ]; then
  echo "$requested"
  kind_of "$requested"
  exit 0
fi

auto="$(security find-identity -v -p codesigning 2>/dev/null \
  | sed -n 's/^ *[0-9][0-9]*) \([0-9A-F]*\) "\(Developer ID Application:.*\)"$/\1/p' | head -n 1)"
if [ -n "$auto" ]; then
  echo "$auto"
  echo developer-id
else
  echo -
  echo adhoc
fi
