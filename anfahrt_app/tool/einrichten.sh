#!/bin/bash
# Werkzeuge für Arrivo (Flutter-Android-App): Flutter 3.50.3, Android-SDK, JDK 21.
set -e
D=${ARRIVO_DEV:-/opt/dev}
mkdir -p "$D"
if ! dpkg -s openjdk-21-jdk-headless >/dev/null 2>&1; then
  apt-get update -qq && apt-get install -y -qq openjdk-21-jdk-headless unzip
fi
if [ ! -x "$D/flutter/bin/flutter" ]; then
  git clone -q --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git "$D/flutter"
fi
if [ ! -x "$D/android/cmdline-tools/latest/bin/sdkmanager" ]; then
  mkdir -p "$D/android/cmdline-tools"
  curl -fsSL -o /tmp/clt.zip https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip
  unzip -q -o /tmp/clt.zip -d "$D/android/cmdline-tools"
  mv "$D/android/cmdline-tools/cmdline-tools" "$D/android/cmdline-tools/latest"
  rm -f /tmp/clt.zip
fi
export ANDROID_HOME="$D/android" PATH="$D/android/cmdline-tools/latest/bin:$D/flutter/bin:$PATH"
yes | sdkmanager --sdk_root="$ANDROID_HOME" --licenses >/dev/null
sdkmanager --sdk_root="$ANDROID_HOME" "platform-tools" "platforms;android-36" "platforms;android-35" \
  "build-tools;36.0.0" "ndk;28.2.13676358" "cmake;3.22.1" >/dev/null
flutter config --no-analytics --android-sdk "$ANDROID_HOME" >/dev/null
flutter precache --android >/dev/null
