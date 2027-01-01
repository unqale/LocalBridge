package com.localdrop.localdrop

import android.app.DownloadManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "localbridge/android"
        private const val KEY_ALIAS = "localbridge_master_aes_key_v1"
        private const val GCM_IV_LEN = 12
        private const val GCM_TAG_BITS = 128
    }

    private var androidChannel: MethodChannel? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private val pendingSharedPaths = mutableListOf<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdgeGlass()
        enableHighRefreshRate()
        captureShareIntent(intent)
    }

    private fun enableEdgeToEdgeGlass() {
        try {
            WindowCompat.setDecorFitsSystemWindows(window, false)
            @Suppress("DEPRECATION")
            window.statusBarColor = Color.TRANSPARENT
            @Suppress("DEPRECATION")
            window.navigationBarColor = Color.TRANSPARENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                window.isNavigationBarContrastEnforced = false
            }
        } catch (_: Throwable) {}
    }

    override fun onResume() {
        super.onResume()
        enableHighRefreshRate()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            enableHighRefreshRate()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val newlyShared = captureShareIntent(intent)
        if (newlyShared.isNotEmpty()) {
            androidChannel?.invokeMethod("onFilesShared", newlyShared)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        androidChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        androidChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setMulticastLock" -> {
                    val enable = (call.arguments as? Boolean) ?: false
                    setMulticastLock(enable)
                    result.success(true)
                }
                "protectSecret" -> {
                    val raw = call.arguments as? ByteArray
                    if (raw == null) {
                        result.success(null)
                    } else {
                        result.success(protectSecret(raw))
                    }
                }
                "unprotectSecret" -> {
                    val blob = call.arguments as? ByteArray
                    if (blob == null) {
                        result.success(null)
                    } else {
                        result.success(unprotectSecret(blob))
                    }
                }
                "saveToDownloads" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?>
                    val src = args?.get("sourcePath") as? String
                    val name = args?.get("fileName") as? String
                    val mime = (args?.get("mimeType") as? String) ?: "application/octet-stream"
                    if (src.isNullOrBlank() || name.isNullOrBlank()) {
                        result.success(null)
                    } else {
                        result.success(saveToDownloads(src, name, mime))
                    }
                }
                "openDownloadsFolder" -> {
                    result.success(openDownloadsFolder())
                }
                "getInitialSharedFiles" -> {
                    val copy = ArrayList(pendingSharedPaths)
                    pendingSharedPaths.clear()
                    result.success(copy)
                }
                "setForegroundTransfer" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?>
                    val active = (args?.get("active") as? Boolean) ?: false
                    val title = (args?.get("title") as? String) ?: "LocalBridge"
                    val text = (args?.get("text") as? String) ?: "LocalBridge session active"
                    setForegroundTransfer(active, title, text)
                    result.success(true)
                }
                "setKeepScreenOn" -> {
                    val enable = (call.arguments as? Boolean) ?: false
                    runOnUiThread {
                        try {
                            if (enable) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        } catch (_: Throwable) {}
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        releaseMulticastLock()
        try {
            stopService(Intent(this, LocalBridgeTransferService::class.java))
        } catch (_: Throwable) {}
        super.onDestroy()
    }

    private fun setMulticastLock(enable: Boolean) {
        try {
            if (enable) {
                if (multicastLock == null) {
                    val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                    multicastLock = wifi?.createMulticastLock("LocalBridgeDiscoveryLock")?.apply {
                        setReferenceCounted(false)
                    }
                }
                if (multicastLock?.isHeld == false) {
                    multicastLock?.acquire()
                }
            } else {
                releaseMulticastLock()
            }
        } catch (_: Throwable) {}
    }

    private fun releaseMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        } catch (_: Throwable) {}
    }

    private fun getOrCreateKeystoreKey(): SecretKey? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            val existing = ks.getKey(KEY_ALIAS, null) as? SecretKey
            if (existing != null) return existing
            val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            gen.init(
                KeyGenParameterSpec.Builder(
                    KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            gen.generateKey()
        } catch (_: Throwable) {
            null
        }
    }

    private fun protectSecret(plain: ByteArray): ByteArray? {
        val key = getOrCreateKeystoreKey() ?: return null
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key)
            val iv = cipher.iv
            val enc = cipher.doFinal(plain)
            ByteArray(iv.size + enc.size).apply {
                System.arraycopy(iv, 0, this, 0, iv.size)
                System.arraycopy(enc, 0, this, iv.size, enc.size)
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun unprotectSecret(blob: ByteArray): ByteArray? {
        if (blob.size <= GCM_IV_LEN) return null
        val key = getOrCreateKeystoreKey() ?: return null
        return try {
            val iv = blob.copyOfRange(0, GCM_IV_LEN)
            val enc = blob.copyOfRange(GCM_IV_LEN, blob.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
            cipher.doFinal(enc)
        } catch (_: Throwable) {
            null
        }
    }

    private fun saveToDownloads(sourcePath: String, fileName: String, mimeType: String): String? {
        val srcFile = File(sourcePath)
        if (!srcFile.exists() || !srcFile.isFile) return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return try {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(
                        MediaStore.Downloads.RELATIVE_PATH,
                        Environment.DIRECTORY_DOWNLOADS + "/LocalBridge",
                    )
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: return null
                contentResolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(srcFile).use { input ->
                        input.copyTo(out, 64 * 1024)
                    }
                } ?: return null
                val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                contentResolver.update(uri, done, null, null)
                "Downloads/LocalBridge/$fileName"
            } catch (_: Throwable) {
                null
            }
        }
        return null
    }

    private fun openDownloadsFolder(): Boolean {
        return try {
            val intent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun setForegroundTransfer(active: Boolean, title: String, text: String) {
        try {
            val svcIntent = Intent(this, LocalBridgeTransferService::class.java).apply {
                putExtra(LocalBridgeTransferService.EXTRA_TITLE, title)
                putExtra(LocalBridgeTransferService.EXTRA_TEXT, text)
            }
            if (active) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(svcIntent)
                } else {
                    startService(svcIntent)
                }
            } else {
                stopService(svcIntent)
            }
        } catch (_: Throwable) {}
    }

    private fun captureShareIntent(intent: Intent?): List<String> {
        if (intent == null) return emptyList()
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_SEND -> {
                val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                if (uri != null) uris.add(uri)
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
                }
                if (list != null) uris.addAll(list)
            }
        }
        if (uris.isEmpty()) return emptyList()
        val outDir = File(cacheDir, "shared_inbox").apply { mkdirs() }
        val copied = mutableListOf<String>()
        for (uri in uris) {
            try {
                val displayName = resolveDisplayName(uri)
                    .replace(Regex("[\\\\/:*?\"<>|]"), "_")
                    .ifBlank { "shared_${System.currentTimeMillis()}" }
                val dest = File(outDir, "${System.currentTimeMillis()}_$displayName")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(dest).use { out ->
                        input.copyTo(out, 64 * 1024)
                    }
                }
                if (dest.exists() && dest.length() >= 0) {
                    copied.add(dest.absolutePath)
                }
            } catch (_: Throwable) {}
        }
        if (copied.isNotEmpty()) {
            pendingSharedPaths.addAll(copied)
        }
        return copied
    }

    private fun resolveDisplayName(uri: Uri): String {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) return c.getString(idx) ?: ""
            }
        }
        return uri.lastPathSegment ?: "file"
    }

    /**
     * Unlocks the display's true native maximum refresh rate (60/90/120/144/165Hz+)
     * without capping or assuming a fixed rate. Re-applied on resume & focus gain
     * so LTPO / OEM adaptive refresh managers keep the panel at full fluidity.
     */
    private fun enableHighRefreshRate() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    this.display
                } else {
                    @Suppress("DEPRECATION")
                    windowManager.defaultDisplay
                } ?: return

                val modes = display.supportedModes
                if (modes.isEmpty()) return
                val currentMode = display.mode

                val sameResBest = modes
                    .filter {
                        it.physicalWidth == currentMode.physicalWidth &&
                            it.physicalHeight == currentMode.physicalHeight
                    }
                    .maxByOrNull { it.refreshRate }
                val overallBest = modes.maxByOrNull { it.refreshRate }
                val bestMode = when {
                    sameResBest != null && overallBest != null &&
                        sameResBest.refreshRate >= overallBest.refreshRate - 1f -> sameResBest
                    overallBest != null -> overallBest
                    else -> sameResBest
                } ?: return

                val params = window.attributes
                var changed = false
                if (params.preferredDisplayModeId != bestMode.modeId) {
                    params.preferredDisplayModeId = bestMode.modeId
                    changed = true
                }
                if (params.preferredRefreshRate != bestMode.refreshRate) {
                    params.preferredRefreshRate = bestMode.refreshRate
                    changed = true
                }
                if (changed) {
                    window.attributes = params
                }
            } catch (_: Throwable) {
                // Safe fallback if the OEM window manager restricts mode switching
            }
        }
    }
}
