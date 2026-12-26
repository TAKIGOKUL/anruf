package com.taki.anruf

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingPick: MethodChannel.Result? = null
    private var receiverRegistered = false

    // Android's package installer reports back here: first "needs the user's OK",
    // then success or the exact reason it refused (e.g. a different signing key).
    private val installReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                val confirm: Intent? = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(confirm)
                }
            }
            channel?.invokeMethod(
                "installStatus",
                mapOf("status" to status, "message" to (intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""))
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!receiverRegistered) {
            ContextCompat.registerReceiver(this, installReceiver, IntentFilter(ACTION_INSTALL_STATUS), ContextCompat.RECEIVER_NOT_EXPORTED)
            receiverRegistered = true
        }
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "anruf/updater")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "canInstall" -> result.success(
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) packageManager.canRequestPackageInstalls() else true
                    )
                    "openInstallSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startActivity(
                                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                        }
                        result.success(null)
                    }
                    "checkApk" -> result.success(checkApk(call.argument<String>("path")!!))
                    "install" -> {
                        val file = File(call.argument<String>("path")!!)
                        // Copying a large APK into the installer takes a moment: keep it off the UI thread.
                        Thread {
                            val ok = try {
                                installWithSession(file)
                                true
                            } catch (e: Exception) {
                                false
                            }
                            runOnUiThread {
                                if (!ok) installWithViewIntent(file)
                                result.success(ok)
                            }
                        }.start()
                    }
                    "openUrl" -> {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")!!)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "saveToDownloads" -> result.success(saveToDownloads(call.argument<String>("name")!!, call.argument<String>("text")!!))
                    "shareFile" -> {
                        val dir = File(cacheDir, "backup").apply { mkdirs() }
                        val file = File(dir, call.argument<String>("name")!!)
                        file.writeText(call.argument<String>("text")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
                        val send = Intent(Intent.ACTION_SEND)
                            .setType("application/json")
                            .putExtra(Intent.EXTRA_STREAM, uri)
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        startActivity(Intent.createChooser(send, call.argument<String>("title") ?: "Anruf").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "pickFile" -> {
                        pendingPick?.success(null)
                        pendingPick = result
                        val pick = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                        @Suppress("DEPRECATION") startActivityForResult(pick, PICK_REQUEST)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("updater", e.message, null)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_REQUEST) return
        val res = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            res.success(null)
            return
        }
        try {
            res.success(contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) })
        } catch (e: Exception) {
            res.error("pick", e.message, null)
        }
    }

    override fun onDestroy() {
        if (receiverRegistered) {
            try {
                unregisterReceiver(installReceiver)
            } catch (_: Exception) {
            }
            receiverRegistered = false
        }
        super.onDestroy()
    }

    private fun signatureFlags(): Int =
        if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else @Suppress("DEPRECATION") PackageManager.GET_SIGNATURES

    private fun certs(info: PackageInfo?): Set<String>? {
        if (info == null) return null
        val sigs: Array<Signature>? = if (Build.VERSION.SDK_INT >= 28) {
            val si = info.signingInfo ?: return null
            if (si.hasMultipleSigners()) si.apkContentsSigners else si.signingCertificateHistory
        } else {
            @Suppress("DEPRECATION") info.signatures
        }
        return sigs?.map { it.toCharsString() }?.toSet()
    }

    /** Compares the downloaded APK's signing certificate with the installed app's. */
    private fun checkApk(path: String): String {
        @Suppress("DEPRECATION")
        val archive = packageManager.getPackageArchiveInfo(path, signatureFlags()) ?: return "invalid"
        if (archive.packageName != packageName) return "invalid"
        @Suppress("DEPRECATION")
        val installed = packageManager.getPackageInfo(packageName, signatureFlags())
        val a = certs(archive)
        val b = certs(installed)
        if (a.isNullOrEmpty() || b.isNullOrEmpty()) return "unknown"
        return if (a.intersect(b).isNotEmpty()) "same" else "different"
    }

    private fun installWithSession(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        params.setSize(file.length())
        val id = installer.createSession(params)
        val session = installer.openSession(id)
        try {
            session.openWrite("anruf.apk", 0, file.length()).use { out ->
                file.inputStream().use { it.copyTo(out, 1 shl 16) }
                session.fsync(out)
            }
            val intent = Intent(ACTION_INSTALL_STATUS).setPackage(packageName)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            session.commit(PendingIntent.getBroadcast(this, id, intent, flags).intentSender)
        } catch (e: Exception) {
            session.abandon()
            throw e
        } finally {
            session.close()
        }
    }

    /** Fallback for phones where the session installer isn't available. */
    private fun installWithViewIntent(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }

    /** Saves a progress backup to Downloads (Android 10+), where it survives an uninstall. */
    private fun saveToDownloads(name: String, text: String): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, "application/json")
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return false
        contentResolver.openOutputStream(uri)?.use { it.write(text.toByteArray(Charsets.UTF_8)) } ?: return false
        return true
    }

    companion object {
        private const val ACTION_INSTALL_STATUS = "com.taki.anruf.INSTALL_STATUS"
        private const val PICK_REQUEST = 4711
    }
}
