#!/usr/bin/env bash
# Build the APK with a local engine Maven repo sourced from the installed
# Flutter SDK. Useful when storage.flutter-io.cn/download.flutter.io is slow.
#
# Usage:
#   tool/build_apk.sh [--release|--profile|--debug] [--arm64|--armv8] [--both]
#                     [other flutter build apk args...]
#
#   default     universal APK (arm64-v8a + armeabi-v7a + x86_64)
#   --arm64     arm64-v8a only
#   --both      universal + arm64-v8a, both kept
#
# Outputs (release):
#   app-release.apk            universal (canonical)
#   app-release-universal.apk  universal copy
#   app-release-arm64.apk      arm64-v8a only
set -euo pipefail
cd "$(dirname "$0")/.."

export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
PORT="${DSH_FLUTTER_MAVEN_PORT:-8099}"
REPO="${DSH_FLUTTER_MAVEN_DIR:-/tmp/dsh-flutter-maven}"

python3 tool/flutter_engine_repo.py --out "$REPO" >/dev/null
touch "$REPO/health"
if ! curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
  python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$REPO" >/tmp/dsh-flutter-maven.log 2>&1 &
  SERVER=$!
  trap 'kill "$SERVER" 2>/dev/null || true' EXIT
  for _ in $(seq 1 30); do
    curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
    sleep 0.2
  done
fi

export FLUTTER_STORAGE_BASE_URL="http://127.0.0.1:$PORT"
FLUTTER_BIN="$(command -v flutter || true)"
if [[ -z "$FLUTTER_BIN" ]]; then
  FLUTTER_BIN="$HOME/dev/flutter/bin/flutter"
fi

MODE="${DSH_BUILD_MODE:-debug}"
ARM64=0
BOTH=0
ARGS=()
for arg in "$@"; do
  case "$arg" in
    --release|--profile|--debug)
      MODE="${arg#--}"
      ;;
    --arm64|--armv8)
      ARM64=1
      ;;
    --both)
      BOTH=1
      ;;
    *)
      ARGS+=("$arg")
      ;;
  esac
done

OUT_DIR="build/app/outputs/flutter-apk"
OUT="$OUT_DIR/app-$MODE.apk"
build() {
  "$FLUTTER_BIN" build apk "--$MODE" "${ARGS[@]}" "$@"
}

report() {
  local path="$1"
  if [[ -f "$path" ]]; then
    printf '%s  %s\n' "$(du -h "$path" | cut -f1)" "$path"
  fi
}

if [[ "$BOTH" == "1" || "$ARM64" == "0" ]]; then
  # Universal: every ABI Flutter ships for Android release.
  build
  cp -f "$OUT" "$OUT_DIR/app-$MODE-universal.apk"
  if [[ "$BOTH" == "0" && "$ARM64" == "0" ]]; then
    report "$OUT"
  fi
fi

if [[ "$BOTH" == "1" || "$ARM64" == "1" ]]; then
  build --target-platform android-arm64
  cp -f "$OUT" "$OUT_DIR/app-$MODE-arm64.apk"
  if [[ "$BOTH" == "1" ]]; then
    # Keep the canonical name on the universal build for existing scripts/docs.
    cp -f "$OUT_DIR/app-$MODE-universal.apk" "$OUT"
  fi
  report "$OUT_DIR/app-$MODE-arm64.apk"
fi

if [[ "$BOTH" == "1" ]]; then
  report "$OUT_DIR/app-$MODE-universal.apk"
  report "$OUT"
fi
