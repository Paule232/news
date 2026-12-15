package de.anfahrtskarte.anfahrt

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterFragmentActivity() {
    private val arbeiter = Executors.newSingleThreadExecutor()
    private val haupt = Handler(Looper.getMainLooper())
    private val offen = ConcurrentHashMap<Int, SmbAblage>()
    private val naechste = AtomicInteger(1)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "arrivo/smb").setMethodCallHandler { call, ergebnis ->
            // Netzwerk nie auf dem Hauptthread
            arbeiter.execute {
                try {
                    val wert: Any? = when (call.method) {
                        "oeffnen" -> {
                            val a = SmbAblage.oeffnen(
                                call.argument<String>("host")!!,
                                call.argument<Int>("port") ?: 445,
                                call.argument<String>("benutzer")!!,
                                call.argument<String>("passwort")!!,
                                call.argument<String>("freigabe")!!,
                            )
                            val id = naechste.getAndIncrement()
                            offen[id] = a
                            id
                        }
                        else -> {
                            val id = call.argument<Int>("id")!!
                            val a = offen[id] ?: throw SmbFehler("fehler", "Verbindung schon geschlossen")
                            val pfad = call.argument<String>("pfad") ?: ""
                            when (call.method) {
                                "ordnerAnlegen" -> a.ordnerAnlegen(pfad).let { null }
                                "liste" -> a.liste(pfad)
                                "holen" -> a.holen(pfad)
                                "ablegen" -> a.ablegen(pfad, call.argument<ByteArray>("daten")!!).let { null }
                                "loeschen" -> a.loeschen(pfad).let { null }
                                "schliessen" -> {
                                    offen.remove(id)?.schliessen()
                                    null
                                }
                                else -> throw NotImplementedError(call.method)
                            }
                        }
                    }
                    haupt.post { ergebnis.success(wert) }
                } catch (e: SmbFehler) {
                    haupt.post { ergebnis.error(e.kennung, e.message, null) }
                } catch (e: NotImplementedError) {
                    haupt.post { ergebnis.notImplemented() }
                } catch (e: Throwable) {
                    haupt.post { ergebnis.error("fehler", e.message ?: e.toString(), null) }
                }
            }
        }
    }
}
