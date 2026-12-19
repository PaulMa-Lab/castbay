package com.weenas.castbay.ui.screen

import android.content.Context
import com.weenas.castbay.R
import android.security.keystore.KeyProperties
import android.security.keystore.KeyProtection
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.SecretKey
import javax.crypto.spec.SecretKeySpec
import kotlinx.coroutines.*

private const val ALIAS = "maccast.v1"
private fun keys() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
private fun send(context: Context, code: String?): String {
    val store = keys()
    val newKey = if (code != null) ByteArray(32).also { SecureRandom().nextBytes(it) } else null
    val old = if (code == null) store.getKey(ALIAS, null) as? SecretKey ?: return "AUTH" else null
    try {
        val cert = context.assets.open("maccast/host.der").use { it.readBytes() }
        val result = MacWire.request(cert, context.assets.open("maccast/host.txt").bufferedReader().use { it.readText().trim() }, 18136, code, newKey, old)
        if (result == "PAIRED" && newKey != null) {
            val protection = KeyProtection.Builder(KeyProperties.PURPOSE_SIGN)
                .setDigests(KeyProperties.DIGEST_SHA256).build()
            store.setEntry(ALIAS, KeyStore.SecretKeyEntry(SecretKeySpec(newKey, "HmacSHA256")), protection)
        }
        return result
    } finally { newKey?.fill(0) }
}

@Composable
internal fun MacRequestButton(receiver: String) {
    val context = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    if (!remember { context.assets.list("maccast")?.toSet()?.containsAll(listOf("host.txt","host.der")) == true }) return
    var paired by remember { mutableStateOf(runCatching { keys().containsAlias(ALIAS) }.getOrDefault(false)) }
    var dialog by remember { mutableStateOf(false) }
    var code by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    fun request(pin: String?) {
        if (busy) return
        busy = true
        note = ""
        scope.launch {
            try {
                val result = withContext(Dispatchers.IO) { send(context,pin) }
                when (result) {
                    "PAIRED" -> { paired=true; code=""; dialog=false; note=context.getString(R.string.maccast_paired) }
                    "ACCEPTED" -> { note=context.getString(R.string.maccast_accepted); delay(16000); note=context.getString(R.string.maccast_timeout) }
                    "ALREADY" -> note=context.getString(R.string.maccast_already)
                    "BUSY" -> note=context.getString(R.string.maccast_busy)
                    "LOCKED" -> note=context.getString(R.string.maccast_locked)
                    "OTHER" -> note=context.getString(R.string.maccast_other)
                    "AUTH" -> { paired=false; dialog=true; note=context.getString(R.string.maccast_auth) }
                    "CODE" -> note=context.getString(R.string.maccast_expired)
                    "TARGET" -> note=context.getString(R.string.maccast_target)
                    else -> note=context.getString(R.string.maccast_check)
                }
            } catch (e: CancellationException) { throw e }
            catch (_: javax.net.ssl.SSLException) { note=context.getString(R.string.maccast_cert) }
            catch (_: java.security.GeneralSecurityException) { note=context.getString(R.string.maccast_storage) }
            catch (_: Exception) { note=context.getString(R.string.maccast_failed) }
            finally { busy=false }
        }
    }
    Spacer(Modifier.height(8.dp))
    Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        HomeButton(if (busy) context.getString(R.string.maccast_sending) else if(paired) context.getString(R.string.maccast_cast) else context.getString(R.string.maccast_pair_title)) {
            if(!busy) {
                if(receiver!="MacCast TV") note=context.getString(R.string.maccast_rename)
                else if(paired) request(null) else {note=""; dialog=true}
            }
        }
        if(paired) HomeButton(context.getString(R.string.maccast_manage),muted=true) {if(!busy){note="";dialog=true}}
    }
    if(note.isNotEmpty() && !dialog) Text(note, color=Color.White,fontSize=15.sp,lineHeight=19.sp)
    if(dialog) AlertDialog(
        onDismissRequest={if(!busy){dialog=false;code="";note=""}},
        title={Text(context.getString(R.string.maccast_pair_title))},
        text={ Column {
            Text(context.getString(R.string.maccast_details))
            Text("CastBay · weenas & contributors | MacCast · PaulMa-Lab", fontSize=12.sp)
            OutlinedTextField(value=code,onValueChange={code=it.filter{c->c in '0'..'9'}.take(6)},
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),singleLine=true,
                label={Text(context.getString(R.string.maccast_code))})
            if(note.isNotEmpty()) Text(note)
        }},
        confirmButton={Button(enabled=code.length==6 && !busy,onClick={request(code)}){Text(context.getString(R.string.maccast_pair))}},
        dismissButton={Row{
            if(paired) TextButton(enabled=!busy,onClick={
                scope.launch {
                    val ok=withContext(Dispatchers.IO){runCatching{keys().deleteEntry(ALIAS)}.isSuccess}
                    if(ok){paired=false;code="";dialog=false;note=context.getString(R.string.maccast_removed)}
                }
            }){ Text(context.getString(R.string.maccast_remove)) }
            TextButton(enabled=!busy,onClick={dialog=false;code="";note=""}){Text(context.getString(R.string.maccast_cancel))}
        }}
    )
}
