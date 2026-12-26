package no.slytech.slyed

import android.os.Build
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.QrCodeScanner
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONObject

@Composable
fun Login(known: String, done: (local: String, remote: String, token: String) -> Unit) {
    var url by rememberSaveable { mutableStateOf(known) }
    var code by rememberSaveable { mutableStateOf("") }
    var said by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current

    fun enter(local: String, remote: String, with: String) {
        busy = true
        said = ""
        scope.launch {
            val link = Link(local, remote)
            try {
                done(local, remote, link.login(with, Build.MODEL))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                said = if (error is Refused) error.message ?: "" else "the machine did not answer at that address"
            }
            busy = false
        }
    }

    fun scan() {
        val options = GmsBarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).enableAutoZoom().build()
        said = ""
        GmsBarcodeScanning.getClient(context, options).startScan()
            .addOnSuccessListener { found ->
                val read = runCatching { JSONObject(found.rawValue ?: "") }.getOrNull()
                val local = read?.optString("local")?.trimEnd('/')?.takeIf { plain(it) } ?: ""
                val remote = read?.optString("url")?.trimEnd('/')?.takeIf { sealed(it) } ?: ""
                val given = read?.optString("code") ?: ""
                if (given.isEmpty() || (local.isEmpty() && remote.isEmpty())) {
                    said = "that is not a Slyed code"
                } else {
                    url = local.ifEmpty { remote }
                    enter(local, remote, given)
                }
            }
            .addOnFailureListener { if ((it as? MlKitException)?.errorCode != MlKitException.CODE_SCANNER_CANCELLED) said = "nothing was scanned, the address can be typed instead" }
    }

    val address = url.trimEnd('/')
    Column(Modifier.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
        Column {
            Text("Slyed", color = Ink.fg, fontSize = 28.sp, fontWeight = FontWeight.SemiBold)
            Text("Log in to your Mac", color = Ink.dim, fontSize = 15.sp)
        }
        OutlinedButton(::scan, Modifier.fillMaxWidth(), enabled = !busy) {
            Icon(Icons.Rounded.QrCodeScanner, null, Modifier.padding(end = 8.dp).size(18.dp))
            Text("Scan the QR code")
        }
        Pane {
            Head("Machine")
            Field(url, "http://192.168.…:port or https://…", mono = true, keys = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false)) { url = it.trim() }
            if (address.startsWith("http://") && address.length > 12 && !allowed(address)) Text("http only works for an address on your own network", color = Ink.warn, fontSize = 13.sp)
            Head("Code")
            Field(code, "the code the Mac shows", mono = true, keys = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false)) { code = it.trim() }
            if (said.isNotEmpty()) Text(said, color = Ink.bad, fontSize = 13.sp)
            Button({ enter(if (plain(address)) address else "", if (sealed(address)) address else "", code) }, Modifier.fillMaxWidth(), enabled = !busy && allowed(address) && code.isNotEmpty()) {
                Text(if (busy) "Logging in…" else "Log in")
            }
        }
        Text("On the same network the local address is enough. ngrok is only for away.", color = Ink.dim, fontSize = 13.sp)
    }
}
