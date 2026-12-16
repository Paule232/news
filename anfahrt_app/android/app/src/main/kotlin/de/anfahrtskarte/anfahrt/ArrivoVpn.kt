package de.anfahrtskarte.anfahrt

import android.content.Context
import com.wireguard.android.backend.GoBackend
import com.wireguard.android.backend.Tunnel
import com.wireguard.config.Config
import com.wireguard.config.InetNetwork
import com.wireguard.config.Interface
import com.wireguard.config.Peer
import java.io.BufferedReader
import java.io.StringReader

object VpnKonfig {
    private val ipv4 = Regex("""^\d{1,3}(\.\d{1,3}){3}$""")

    /** Liest eine WireGuard-Konfiguration (z. B. aus dem QR-Code der FRITZ!Box). */
    fun lesen(text: String): Config = try {
        Config.parse(BufferedReader(StringReader(text)))
    } catch (e: Exception) {
        throw SmbFehler("vpn_konfig", "Das ist keine gültige WireGuard-Konfiguration")
    }

    /**
     * Baut aus der Konfiguration der FRITZ!Box einen Tunnel, den nur Arrivo benutzt
     * und der nur zum NAS führt. Alle anderen Apps bleiben unberührt.
     */
    fun fuerArrivo(text: String, nasHost: String, paket: String): Config {
        val c = lesen(text)
        val i = c.`interface`
        val schnittstelle = Interface.Builder()
            .addAddresses(i.addresses)
            .setKeyPair(i.keyPair)
            .includeApplication(paket)
        i.mtu.ifPresent { schnittstelle.setMtu(it) }
        val b = Config.Builder().setInterface(schnittstelle.build())
        for (p in c.peers) {
            val peer = Peer.Builder().setPublicKey(p.publicKey)
            p.preSharedKey.ifPresent { peer.setPreSharedKey(it) }
            p.endpoint.ifPresent { peer.setEndpoint(it) }
            peer.setPersistentKeepalive(25)
            if (ipv4.matches(nasHost)) {
                peer.addAllowedIp(InetNetwork.parse("$nasHost/32")) // nur das NAS
            } else {
                peer.addAllowedIps(p.allowedIps)
            }
            b.addPeer(peer.build())
        }
        return b.build()
    }
}

/** Tunnel nur für die Dauer eines Abgleichs. */
class ArrivoVpn(context: Context) {
    private val backend = GoBackend(context.applicationContext)
    private val paket = context.packageName
    private val tunnel = object : Tunnel {
        override fun getName() = "arrivo"
        override fun onStateChange(newState: Tunnel.State) {}
    }

    fun an(text: String, nasHost: String) {
        backend.setState(tunnel, Tunnel.State.UP, VpnKonfig.fuerArrivo(text, nasHost, paket))
    }

    fun aus() {
        runCatching { backend.setState(tunnel, Tunnel.State.DOWN, null) }
    }
}
