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

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
private fun keys() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
private fun send(mac: FoundMac, receiver: String, code: String?): String {
    val alias = "maccast.v2." + mac.fp
    val store = keys()
    val newKey = if (code != null) ByteArray(32).also { SecureRandom().nextBytes(it) } else null
    val old = if (code == null) store.getKey(alias, null) as? SecretKey ?: return "AUTH" else null
    try {
        val tv = android.util.Base64.encodeToString(receiver.toByteArray(), android.util.Base64.NO_WRAP)
        val result = MacConnect.request(mac.fp, tv, mac.host, mac.port, code, newKey, old)
        if (result == "PAIRED" && newKey != null) {
            val protection = KeyProtection.Builder(KeyProperties.PURPOSE_SIGN)
                .setDigests(KeyProperties.DIGEST_SHA256).build()
            store.setEntry(alias, KeyStore.SecretKeyEntry(SecretKeySpec(newKey, "HmacSHA256")), protection)
        }
        return result
    } finally { newKey?.fill(0) }
}

@Composable
internal fun MacRequestButton(receiver: String) {
    val context = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var list by remember { mutableStateOf(emptyList<FoundMac>()) }
    var refresh by remember { mutableIntStateOf(0) }
    var picker by remember { mutableStateOf(false) }
    var current by remember { mutableStateOf<FoundMac?>(null) }
    var paired by remember { mutableStateOf(false) }
    DisposableEffect(refresh) {
        val scan = Discovery(context) { list = it }
        scan.start()
        onDispose { scan.stop() }
    }
    var dialog by remember { mutableStateOf(false) }
    var code by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    fun request(pin: String?) {
        val mac = current ?: return
        if (busy) return
        busy = true
        note = ""
        scope.launch {
            var justPaired = false
            try {
                val result = requestMirror(pin, { credential ->
                    withContext(Dispatchers.IO) { send(mac, receiver, credential) }
                }) {
                    justPaired = true
                    paired = true
                    code = ""
                    dialog = false
                    picker = false
                    note = context.getString(R.string.maccast_paired)
                }
                when (result) {
                    "ACCEPTED" -> { note=context.getString(R.string.maccast_accepted); delay(16000); note=context.getString(R.string.maccast_timeout) }
                    "ALREADY" -> note=context.getString(R.string.maccast_already)
                    "BUSY" -> note=context.getString(R.string.maccast_busy)
                    "LOCKED" -> note=context.getString(R.string.maccast_locked)
                    "OTHER" -> note=context.getString(R.string.maccast_other)
                    "AUTH" -> { paired=false; picker=false; dialog=true; note=context.getString(R.string.maccast_auth) }
                    "CODE" -> note=context.getString(R.string.maccast_expired)
                    "TARGET" -> note=context.getString(R.string.maccast_target)
                    else -> note=context.getString(R.string.maccast_check)
                }
            } catch (e: CancellationException) { throw e }
            catch (_: javax.net.ssl.SSLException) { note=context.getString(R.string.maccast_cert) }
            catch (_: java.security.GeneralSecurityException) { note=context.getString(R.string.maccast_storage) }
            catch (_: Exception) { note=context.getString(if (justPaired) R.string.maccast_retry else R.string.maccast_failed) }
            finally { busy=false }
        }
    }
    fun select(mac: FoundMac, manage: Boolean = false) {
        if (busy) return
        current = mac
        paired = runCatching { keys().containsAlias("maccast.v2." + mac.fp) }.getOrDefault(false)
        code = ""
        note = ""
        picker = false
        if (paired && !manage) request(null) else dialog = true
    }
    Spacer(Modifier.height(8.dp))
    val single = list.singleOrNull()
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        HomeButton(if (busy) context.getString(R.string.maccast_sending)
            else single?.title ?: context.getString(R.string.maccast_choose, list.size)) {
            if (single != null) select(single) else if (!busy) picker = true
        }
        if (single != null) HomeButton(context.getString(R.string.maccast_manage), muted = true) {
            if (!busy) picker = true
        }
    }
    if (picker) AlertDialog(
        onDismissRequest = { picker = false },
        title = { Text(context.getString(R.string.maccast_choose, list.size)) },
        text = { Column(Modifier.verticalScroll(rememberScrollState())) {
            if (list.isEmpty()) Text(context.getString(R.string.maccast_search))
            list.forEach { mac ->
                Row {
                    TextButton(onClick = { select(mac) }) { Text(mac.title) }
                    TextButton(onClick = { select(mac,true) }) { Text(context.getString(R.string.maccast_manage)) }
                }
            }
        }},
        confirmButton = { TextButton(onClick = { list = emptyList(); refresh++ }) { Text(context.getString(R.string.maccast_refresh)) } },
        dismissButton = { TextButton(onClick = { picker = false }) { Text(context.getString(R.string.maccast_cancel)) } }
    )
    if(note.isNotEmpty() && !dialog && !picker) Text(note, color=Color.White,fontSize=15.sp,lineHeight=19.sp)
    if(dialog) AlertDialog(
        onDismissRequest={if(!busy){dialog=false;code="";note=""}},
        title={Text(context.getString(R.string.maccast_pair_title))},
        text={ Column(Modifier.verticalScroll(rememberScrollState())) {
            Text(context.getString(R.string.maccast_details, current?.fp?.take(6)?.uppercase().orEmpty()))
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
                    val ok=withContext(Dispatchers.IO){runCatching{keys().deleteEntry("maccast.v2." + current!!.fp)}.isSuccess}
                    if(ok){paired=false;code="";dialog=false;note=context.getString(R.string.maccast_removed)}
                }
            }){ Text(context.getString(R.string.maccast_remove)) }
            TextButton(enabled=!busy,onClick={dialog=false;code="";note=""}){Text(context.getString(R.string.maccast_cancel))}
        }}
    )
}
