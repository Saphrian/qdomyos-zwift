#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
javac -d "$workdir" \
  src/android/java/org/cagnulen/qdomyoszwift/EllipticalRevolutionCounter.java \
  src/android/java/org/cagnulen/qdomyoszwift/EllipticalHealthPolicy.java \
  tests/healthconnect/StandaloneHealthCheck.java
java -cp "$workdir" StandaloneHealthCheck

javac -d "$workdir" \
  tests/healthconnect/stubs/android/os/SystemClock.java \
  src/android/java/org/cagnulen/qdomyoszwift/EllipticalRevolutionCounter.java \
  src/android/java/org/cagnulen/qdomyoszwift/EllipticalHealthPolicy.java \
  src/android/java/org/cagnulen/qdomyoszwift/EllipticalWorkoutBridge.java \
  tests/healthconnect/StandaloneBridgeCheck.java
java -cp "$workdir" StandaloneBridgeCheck
