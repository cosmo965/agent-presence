#!/bin/sh
# Runs the tests. The Command Line Tools keep Swift Testing outside the default search path.
set -eu
cd "$(dirname "$0")/.."
tools="$(xcode-select -p)/Library/Developer"
if [ -d "$tools/Frameworks/Testing.framework" ]; then
  exec swift test -Xswiftc -F -Xswiftc "$tools/Frameworks" -Xlinker -F -Xlinker "$tools/Frameworks" \
    -Xlinker -rpath -Xlinker "$tools/Frameworks" -Xlinker -rpath -Xlinker "$tools/usr/lib" "$@"
fi
exec swift test "$@"
