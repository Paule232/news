package de.anfahrtskarte.anfahrt

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import java.net.Socket

/** Braucht einen Samba-Testserver auf 127.0.0.1:4450 (Benutzer arrivo / geheim, Freigaben „arrivo“ und „privat“). */
class SmbAblageTest {
    @Before
    fun serverDa() {
        assumeTrue(runCatching { Socket("127.0.0.1", 4450).close() }.isSuccess)
    }

    private fun oeffnen(pw: String = "geheim", freigabe: String = "arrivo") = SmbAblage.oeffnen("127.0.0.1", 4450, "arrivo", pw, freigabe)

    @Test
    fun ablegenHolenListeLoeschen() {
        val a = oeffnen()
        try {
            a.ordnerAnlegen("arrivo/k")
            a.ordnerAnlegen("arrivo/k") // zweimal ist kein Fehler
            val daten = ByteArray(300_000) { (it % 251).toByte() }
            a.ablegen("arrivo/k/test~1.bin", daten)
            a.ablegen("arrivo/k/test~1.bin", daten) // überschreiben geht
            assertEquals(listOf("test~1.bin"), a.liste("arrivo/k"))
            assertArrayEquals(daten, a.holen("arrivo/k/test~1.bin"))
            a.loeschen("arrivo/k/test~1.bin")
            a.loeschen("arrivo/k/test~1.bin") // schon weg ist kein Fehler
            assertEquals(emptyList<String>(), a.liste("arrivo/k"))
            assertEquals(emptyList<String>(), a.liste("gibtsnicht"))
        } finally {
            a.schliessen()
        }
    }

    @Test
    fun fehlerWerdenErkannt() {
        fun kennung(block: () -> Unit) = try {
            block(); "kein Fehler"
        } catch (e: SmbFehler) {
            e.kennung
        }
        assertEquals("anmeldung", kennung { oeffnen(pw = "falsch") })
        assertEquals("freigabe", kennung { oeffnen(freigabe = "Arrivo2") })
        val k = kennung { oeffnen(freigabe = "privat") }
        assertTrue(k, k == "rechte" || k == "freigabe")
        assertEquals("nicht_erreichbar", kennung { SmbAblage.oeffnen("127.0.0.1", 4451, "arrivo", "geheim", "arrivo") })
    }
}
