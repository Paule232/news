package de.anfahrtskarte.anfahrt

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import com.wireguard.android.backend.BackendException
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterFragmentActivity() {
    private val arbeiter = Executors.newSingleThreadExecutor()
    private val haupt = Handler(Looper.getMainLooper())
    private val offen = ConcurrentHashMap<Int, SmbAblage>()
    private val naechste = AtomicInteger(1)
    private val vpn by lazy { ArrivoVpn(this) }

    private var vpnAntwort: MethodChannel.Result? = null
    private val vpnAnfrage = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        vpnAntwort?.success(r.resultCode == Activity.RESULT_OK)
        vpnAntwort = null
    }

    /** Arbeit im Hintergrund, Antwort auf dem Hauptthread. */
    /** Technische Fehler (z. B. Zeitüberschreitung im SMB-Protokoll) in Klartext übersetzen. */
    private fun verstaendlich(e: Throwable): Pair<String, String> {
        var u: Throwable? = e
        while (u != null) {
            if (u is java.util.concurrent.TimeoutException || u is java.net.SocketTimeoutException) {
                return "zeit" to "Das NAS hat nicht rechtzeitig geantwortet."
            }
            if (u is java.net.SocketException || u is java.io.EOFException ||
                u is com.hierynomus.protocol.transport.TransportException) {
                return "zeit" to "Die Verbindung zum NAS ist abgebrochen."
            }
            u = u.cause
        }
        return "fehler" to (e.message ?: e.toString())
    }

    private fun imHintergrund(ergebnis: MethodChannel.Result, block: () -> Any?) {
        arbeiter.execute {
            try {
                val wert = block()
                haupt.post { ergebnis.success(wert) }
            } catch (e: SmbFehler) {
                haupt.post { ergebnis.error(e.kennung, e.message, null) }
            } catch (e: BackendException) {
                val k = if (e.reason == BackendException.Reason.VPN_NOT_AUTHORIZED) "vpn_erlaubnis" else "vpn"
                haupt.post { ergebnis.error(k, "VPN: ${e.reason}", null) }
            } catch (e: NotImplementedError) {
                haupt.post { ergebnis.notImplemented() }
            } catch (e: Throwable) {
                val (k, text) = verstaendlich(e)
                haupt.post { ergebnis.error(k, text, null) }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bote = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(bote, "arrivo/smb").setMethodCallHandler { call, ergebnis ->
            imHintergrund(ergebnis) {
                when (call.method) {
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
            }
        }

        MethodChannel(bote, "arrivo/system").setMethodCallHandler { call, ergebnis ->
            when (call.method) {
                "version" -> ergebnis.success(packageManager.getPackageInfo(packageName, 0).versionName)

                // VPN: Darf Arrivo einen Tunnel öffnen? (ohne Nachfrage)
                "vpnErlaubt" -> ergebnis.success(VpnService.prepare(this) == null)

                // VPN: Android fragt einmal nach, ob Arrivo ein VPN einrichten darf
                "vpnErlauben" -> {
                    val i = VpnService.prepare(this)
                    if (i == null) {
                        ergebnis.success(true)
                    } else {
                        vpnAntwort?.success(false)
                        vpnAntwort = ergebnis
                        vpnAnfrage.launch(i)
                    }
                }

                "vpnPruefen" -> imHintergrund(ergebnis) {
                    VpnKonfig.fuerArrivo(call.argument<String>("konfig")!!, call.argument<String>("host")!!, packageName)
                    true
                }
                "vpnAn" -> imHintergrund(ergebnis) {
                    vpn.an(call.argument<String>("konfig")!!, call.argument<String>("host")!!)
                    true
                }
                "vpnAus" -> imHintergrund(ergebnis) { vpn.aus(); true }

                // Update installieren: Android zeigt sein Installationsfenster
                "apkInstallieren" -> {
                    if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        ergebnis.success("erlaubnis")
                    } else {
                        val uri = FileProvider.getUriForFile(this, "$packageName.dateien", File(call.argument<String>("pfad")!!))
                        startActivity(
                            Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        ergebnis.success("ok")
                    }
                }
                else -> ergebnis.notImplemented()
            }
        }
    }
}
