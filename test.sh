#!/usr/bin/env bash
# Lance les tests (Swift Testing). Sans Xcode complet, il faut indiquer où les Command Line Tools rangent Testing.framework.
set -euo pipefail
cd "$(dirname "$0")"
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
if [[ -d "$F/Testing.framework" ]]; then
  swift test -Xswiftc -F"$F" -Xlinker -F"$F" -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
else
  swift test "$@"   # Xcode complet : rien à ajouter
fi
