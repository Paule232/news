# smbj und mbassador arbeiten mit Reflexion (Ereignisse, Nachrichtentypen)
-keep class com.hierynomus.** { *; }
-keep class net.engio.mbassy.** { *; }
-dontwarn javax.el.**
-dontwarn org.slf4j.**
-dontwarn org.bouncycastle.**
-dontwarn java.beans.**
-dontwarn javax.naming.**
-dontwarn org.ietf.jgss.**
# WireGuard: native Bibliothek ruft Java-Methoden auf
-keep class com.wireguard.** { *; }
