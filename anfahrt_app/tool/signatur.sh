#!/bin/bash
# Richtet die Arrivo-Signatur ein: ./tool/signatur.sh /pfad/zur/arrivo-signatur.keystore
# Release-Builds werden mit dem Debug-Schlüssel signiert; er muss bei jedem Update
# derselbe sein, sonst lässt sich das Update nicht über die alte Version installieren.
set -e
SOLL="95:68:AD:DC:D8:68:BE:4C:74:17:97:71:73:83:36:AA:77:54:BA:B2:4F:92:B5:4B:EF:77:42:3B:7E:FD:DD:BA"
IST=$(keytool -list -v -keystore "$1" -storepass android -alias androiddebugkey 2>/dev/null | grep "SHA256:" | awk '{print $2}')
if [ "$IST" != "$SOLL" ]; then echo "FALSCHE Datei (SHA-256: ${IST:-unlesbar}). Nichts geändert."; exit 1; fi
mkdir -p ~/.android
cp "$1" ~/.android/debug.keystore
echo "Signatur eingerichtet (~/.android/debug.keystore)."
