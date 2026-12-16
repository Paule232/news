package de.anfahrtskarte.anfahrt

import com.hierynomus.msdtyp.AccessMask
import com.hierynomus.mserref.NtStatus
import com.hierynomus.mssmb2.SMB2CreateDisposition
import com.hierynomus.mssmb2.SMB2CreateOptions
import com.hierynomus.mssmb2.SMB2ShareAccess
import com.hierynomus.mssmb2.SMBApiException
import com.hierynomus.smbj.SMBClient
import com.hierynomus.smbj.SmbConfig
import com.hierynomus.smbj.auth.AuthenticationContext
import com.hierynomus.smbj.connection.Connection
import com.hierynomus.smbj.session.Session
import com.hierynomus.smbj.share.DiskShare
import com.hierynomus.security.bc.BCSecurityProvider
import java.io.IOException
import java.util.EnumSet
import java.util.concurrent.TimeUnit

/** Fehler mit einer Kennung, die die App in einen verständlichen Text übersetzt. */
class SmbFehler(val kennung: String, text: String) : Exception(text)

/**
 * Zugriff auf eine SMB-Freigabe (z. B. auf der WD My Cloud) für den Abgleich.
 * Pfade sind relativ zur Freigabe und mit „/“ getrennt.
 */
class SmbAblage private constructor(
    private val client: SMBClient,
    private val verbindung: Connection,
    private val sitzung: Session,
    private val freigabe: DiskShare,
) {
    companion object {
        private val config: SmbConfig = SmbConfig.builder()
            .withSecurityProvider(BCSecurityProvider()) // Android bringt nicht alle Verfahren mit (MD4, AES-CMAC)
            .withTimeout(60, TimeUnit.SECONDS) // schlafende NAS-Festplatten brauchen zum Anlaufen eine Weile
            .withSoTimeout(75, TimeUnit.SECONDS)
            .withEncryptData(false) // SMB-3-Verschlüsselung nutzen, wenn der Server sie anbietet
            .build()

        fun oeffnen(host: String, port: Int, benutzer: String, passwort: String, freigabeName: String): SmbAblage {
            val client = SMBClient(config)
            val verbindung = try {
                client.connect(host, port)
            } catch (e: IOException) {
                client.close()
                throw SmbFehler("nicht_erreichbar", "NAS nicht erreichbar: ${e.message}")
            }
            try {
                val sitzung = try {
                    verbindung.authenticate(AuthenticationContext(benutzer, passwort.toCharArray(), ""))
                } catch (e: SMBApiException) {
                    throw when (e.status) {
                        NtStatus.STATUS_LOGON_FAILURE, NtStatus.STATUS_ACCOUNT_DISABLED, NtStatus.STATUS_PASSWORD_EXPIRED ->
                            SmbFehler("anmeldung", "Benutzer oder Passwort falsch")
                        else -> SmbFehler("fehler", "Anmeldung abgelehnt: ${e.status}")
                    }
                }
                val share = try {
                    sitzung.connectShare(freigabeName)
                } catch (e: SMBApiException) {
                    throw when (e.status) {
                        NtStatus.STATUS_BAD_NETWORK_NAME -> SmbFehler("freigabe", "Freigabe „$freigabeName“ nicht gefunden")
                        NtStatus.STATUS_ACCESS_DENIED -> SmbFehler("rechte", "Kein Zugriff auf die Freigabe „$freigabeName“")
                        else -> SmbFehler("fehler", "Freigabe nicht verfügbar: ${e.status}")
                    }
                }
                if (share !is DiskShare) throw SmbFehler("freigabe", "„$freigabeName“ ist keine Ordner-Freigabe")
                return SmbAblage(client, verbindung, sitzung, share)
            } catch (e: Exception) {
                runCatching { verbindung.close() }
                client.close()
                throw e
            }
        }
    }

    private fun p(pfad: String) = pfad.trim('/').replace('/', '\\')

    private inline fun <T> rechte(pfad: String, block: () -> T): T = try {
        block()
    } catch (e: SMBApiException) {
        throw when (e.status) {
            NtStatus.STATUS_ACCESS_DENIED -> SmbFehler("rechte", "Keine Schreibrechte in „$pfad“")
            NtStatus.STATUS_DISK_FULL -> SmbFehler("fehler", "Das NAS ist voll")
            else -> SmbFehler("fehler", "$pfad: ${e.status}")
        }
    }

    fun ordnerAnlegen(pfad: String) {
        val teile = pfad.trim('/').split('/').filter { it.isNotEmpty() }
        for (i in 1..teile.size) {
            val t = teile.subList(0, i).joinToString("\\")
            rechte(pfad) { if (!freigabe.folderExists(t)) freigabe.mkdir(t) }
        }
    }

    fun liste(pfad: String): List<String> = rechte(pfad) {
        if (!freigabe.folderExists(p(pfad))) return emptyList()
        freigabe.list(p(pfad)).map { it.fileName }.filter { it != "." && it != ".." }
    }

    fun holen(pfad: String): ByteArray = rechte(pfad) {
        freigabe.openFile(
            p(pfad), EnumSet.of(AccessMask.GENERIC_READ), null, SMB2ShareAccess.ALL,
            SMB2CreateDisposition.FILE_OPEN, EnumSet.of(SMB2CreateOptions.FILE_NON_DIRECTORY_FILE),
        ).use { f -> f.inputStream.use { it.readBytes() } }
    }

    /** Erst unter einem Zwischennamen schreiben, dann umbenennen: andere lesen nie eine halbe Datei. */
    fun ablegen(pfad: String, daten: ByteArray) = rechte(pfad) {
        val tmp = p("$pfad.tmp")
        freigabe.openFile(
            tmp, EnumSet.of(AccessMask.GENERIC_WRITE, AccessMask.DELETE), null, SMB2ShareAccess.ALL,
            SMB2CreateDisposition.FILE_OVERWRITE_IF, EnumSet.of(SMB2CreateOptions.FILE_NON_DIRECTORY_FILE),
        ).use { f ->
            f.outputStream.use { it.write(daten) }
            f.rename(p(pfad), true)
        }
    }

    fun loeschen(pfad: String) {
        try {
            freigabe.rm(p(pfad))
        } catch (e: SMBApiException) {
            if (e.status != NtStatus.STATUS_OBJECT_NAME_NOT_FOUND) throw SmbFehler("fehler", "$pfad: ${e.status}")
        }
    }

    fun schliessen() {
        runCatching { freigabe.close() }
        runCatching { sitzung.close() }
        runCatching { verbindung.close() }
        runCatching { client.close() }
    }
}
