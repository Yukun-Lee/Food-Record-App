#!/bin/sh
set -eu
TASK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PUB_CACHE="$TASK_ROOT/.tools/pub-cache"
export DASH__SUPPRESS_ANALYTICS=true
export GRADLE_USER_HOME="$TASK_ROOT/.tools/gradle-cache"
export ANDROID_USER_HOME="$TASK_ROOT/.tools/android-user"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export ANDROID_HOME="$TASK_ROOT/.tools/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
exec "$TASK_ROOT/.tools/flutter/bin/flutter" "$@"
