package de.anfahrtskarte.anfahrt

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class VpnKonfigTest {
    // So ähnlich sieht die Konfiguration aus, die die FRITZ!Box im QR-Code ausgibt (Schlüssel sind Testwerte).
    private val fritz = """
        [Interface]
        PrivateKey = YNqHwpcAmVj0lVzPSt3oUnL7cRPKB/geVxccs0C0kXQ=
        Address = 192.168.178.201/24
        DNS = 192.168.178.1
        DNS = fritz.box

        [Peer]
        PublicKey = Z1XXLsKYkYxuiYjJIkRvtIKFepCYHTgON+GwPq7SOV4=
        PresharedKey = Bq4G6Tn0MRDZnyQ6sD3Ty2xaZ0ys0j2T7xLdyQyfzH8=
        AllowedIPs = 192.168.178.0/24,0.0.0.0/0
        Endpoint = abcdefgh12345678.myfritz.net:51820
        PersistentKeepalive = 25
    """.trimIndent()

    @Test
    fun nurArrivoUndNurDasNas() {
        val c = VpnKonfig.fuerArrivo(fritz, "192.168.178.62", "de.anfahrtskarte.anfahrt")
        assertEquals(setOf("de.anfahrtskarte.anfahrt"), c.`interface`.includedApplications)
        assertTrue(c.`interface`.dnsServers.isEmpty())
        val p = c.peers.single()
        assertEquals("[192.168.178.62/32]", p.allowedIps.toString())
        assertEquals("abcdefgh12345678.myfritz.net:51820", p.endpoint.get().toString())
        assertTrue(p.preSharedKey.isPresent)
        assertEquals("192.168.178.201/24", c.`interface`.addresses.single().toString())
    }

    @Test
    fun unsinnWirdAbgelehnt() {
        try {
            VpnKonfig.fuerArrivo("hallo", "192.168.178.62", "x")
            fail()
        } catch (e: SmbFehler) {
            assertEquals("vpn_konfig", e.kennung)
        }
    }
}
