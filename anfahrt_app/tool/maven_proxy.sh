#!/bin/bash
# Startet den Maven-Zwischenspeicher (Maven Central antwortet hier oft mit 429)
# und leitet Gradle per Init-Skript darauf um. Mehrfach aufrufen schadet nicht.
DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p ~/.gradle/init.d /opt/dev/mvncache
cp "$DIR/mirror.gradle" ~/.gradle/init.d/mirror.gradle
laeuft() { (exec 3<>/dev/tcp/127.0.0.1/8765) 2>/dev/null; }
if ! laeuft; then
  (setsid nohup python3 "$DIR/mvnproxy.py" >/opt/dev/mvnproxy.log 2>&1 < /dev/null &)
  sleep 1
fi
if laeuft; then echo "Maven-Proxy läuft (127.0.0.1:8765)"; else echo "Maven-Proxy läuft NICHT – siehe /opt/dev/mvnproxy.log"; fi
