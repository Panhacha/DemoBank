package com.demobank.demo_bank_app

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean

object ApkUpdaterHelper {
    sealed class VerifyResult {
        object Ok : VerifyResult()
        data class Invalid(val code: String, val message: String, val deleteFile: Boolean) : VerifyResult()
    }

    fun getInstalledVersionInfo(context: Context): Pair<String, Long> {
        val pkgInfo = getPackageInfoCompat(context.packageManager, context.packageName)
        val versionName = pkgInfo.versionName ?: "1.0.0"
        val versionCode = getVersionCodeCompat(pkgInfo)
        return versionName to versionCode
    }

    fun canInstallPackages(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    fun openInstallPermissionSettings(activity: Activity) {
        try {
            val permIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(permIntent)
        } catch (_: Exception) {
            val fallback = Intent(Settings.ACTION_SECURITY_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(fallback)
        }
    }

    fun verifyApk(
        context: Context,
        apkFile: File,
        expectedBuildNumber: Int = -1
    ): VerifyResult {
        if (!apkFile.exists() || apkFile.length() < 1024L * 1024L) {
            return VerifyResult.Invalid(
                code = "CORRUPT_APK",
                message = "Downloaded APK file is incomplete or missing.",
                deleteFile = true
            )
        }

        val pm = context.packageManager
        val archiveInfo = getPackageArchiveInfoCompat(pm, apkFile.absolutePath)
            ?: return VerifyResult.Invalid(
                code = "CORRUPT_APK",
                message = "APK file could not be parsed (corrupted or truncated download).",
                deleteFile = true
            )

        if (archiveInfo.packageName != context.packageName) {
            return VerifyResult.Invalid(
                code = "WRONG_PACKAGE",
                message = "APK package (${archiveInfo.packageName}) does not match this app.",
                deleteFile = true
            )
        }

        val archiveVersionCode = getVersionCodeCompat(archiveInfo)
        val installedInfo = getPackageInfoCompat(pm, context.packageName)
        val installedVersionCode = getVersionCodeCompat(installedInfo)
        if (archiveVersionCode < installedVersionCode) {
            return VerifyResult.Invalid(
                code = "DOWNGRADE_BLOCKED",
                message = "APK build (+$archiveVersionCode) is older than installed (+$installedVersionCode).",
                deleteFile = true
            )
        }

        if (expectedBuildNumber > 0 && archiveVersionCode < expectedBuildNumber.toLong()) {
            return VerifyResult.Invalid(
                code = "BUILD_MISMATCH",
                message = "Server APK is build +$archiveVersionCode, expected +$expectedBuildNumber. Please re-upload the new APK (+$expectedBuildNumber) in Web Admin.",
                deleteFile = true
            )
        }

        val installedSigs = getSigningDigests(installedInfo)
        val archiveSigs = getSigningDigests(archiveInfo)
        if (installedSigs.isNotEmpty() && archiveSigs.isNotEmpty() && installedSigs.intersect(archiveSigs).isEmpty()) {
            return VerifyResult.Invalid(
                code = "SIGNATURE_MISMATCH",
                message = "APK signing key does not match the installed app. Uninstall the old app first before installing.",
                deleteFile = false
            )
        }

        return VerifyResult.Ok
    }

    fun installApk(
        activity: Activity,
        apkFile: File,
        result: MethodChannel.Result,
        expectedBuildNumber: Int = -1
    ) {
        if (!canInstallPackages(activity)) {
            openInstallPermissionSettings(activity)
            result.success("NEEDS_PERMISSION")
            return
        }

        when (val verification = verifyApk(activity, apkFile, expectedBuildNumber)) {
            is VerifyResult.Invalid -> {
                if (verification.deleteFile) {
                    runCatching { apkFile.delete() }
                }
                result.error(verification.code, verification.message, null)
                return
            }
            VerifyResult.Ok -> Unit
        }

        abandonStaleSessions(activity.applicationContext)

        // Launch the foreground FileProvider system package installer directly first.
        // Launching PackageInstaller confirm intents from a BroadcastReceiver is silently
        // blocked or suppressed on Huawei EMUI and several OEM Android skins.
        Handler(Looper.getMainLooper()).post {
            try {
                launchFileProviderInstaller(activity, apkFile)
                result.success("STARTED")
            } catch (fgErr: Exception) {
                Thread {
                    try {
                        installViaPackageInstallerSession(activity, apkFile, result)
                    } catch (sessionErr: Exception) {
                        Handler(Looper.getMainLooper()).post {
                            result.error(
                                "INSTALL_ERROR",
                                fgErr.message ?: sessionErr.message ?: "Failed to open Android package installer",
                                null
                            )
                        }
                    }
                }.start()
            }
        }
    }

    private fun abandonStaleSessions(context: Context) {
        runCatching {
            val installer = context.packageManager.packageInstaller
            for (info in installer.mySessions) {
                runCatching { installer.abandonSession(info.sessionId) }
            }
        }
    }

    private fun installViaPackageInstallerSession(
        activity: Activity,
        apkFile: File,
        result: MethodChannel.Result
    ) {
        val appContext = activity.applicationContext
        val installer = appContext.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL
        ).apply {
            setAppPackageName(appContext.packageName)
            setSize(apkFile.length())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            }
        }

        val sessionId = installer.createSession(params)
        val action = "${appContext.packageName}.APK_INSTALL_STATUS_$sessionId"
        val settled = AtomicBoolean(false)
        val mainHandler = Handler(Looper.getMainLooper())

        lateinit var receiver: BroadcastReceiver
        val cleanupTimeout = Runnable {
            if (settled.compareAndSet(false, true)) {
                runCatching { appContext.unregisterReceiver(receiver) }
                // If OEM silently dropped session broadcast, fall back to FileProvider UI cleanly.
                mainHandler.post {
                    try {
                        launchFileProviderInstaller(activity, apkFile)
                        result.success("STARTED")
                    } catch (e: Exception) {
                        result.error("INSTALL_TIMEOUT", e.message ?: "Installer did not respond", null)
                    }
                }
            }
        }

        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val status = intent.getIntExtra(
                    PackageInstaller.EXTRA_STATUS,
                    PackageInstaller.STATUS_FAILURE
                )
                val statusMessage = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)

                when (status) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        if (settled.compareAndSet(false, true)) {
                            mainHandler.removeCallbacks(cleanupTimeout)
                            runCatching { appContext.unregisterReceiver(this) }
                            val confirmIntent = getParcelableIntentExtra(intent)
                            if (confirmIntent != null) {
                                confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                mainHandler.post {
                                    try {
                                        activity.startActivity(confirmIntent)
                                        result.success("STARTED")
                                    } catch (e: Exception) {
                                        try {
                                            launchFileProviderInstaller(activity, apkFile)
                                            result.success("STARTED")
                                        } catch (fallbackErr: Exception) {
                                            result.error("INSTALL_ERROR", fallbackErr.message ?: e.message, null)
                                        }
                                    }
                                }
                            } else {
                                mainHandler.post {
                                    try {
                                        launchFileProviderInstaller(activity, apkFile)
                                        result.success("STARTED")
                                    } catch (fallbackErr: Exception) {
                                        result.error("INSTALL_ERROR", fallbackErr.message, null)
                                    }
                                }
                            }
                        }
                    }

                    PackageInstaller.STATUS_SUCCESS -> {
                        if (settled.compareAndSet(false, true)) {
                            mainHandler.removeCallbacks(cleanupTimeout)
                            runCatching { appContext.unregisterReceiver(this) }
                            mainHandler.post { result.success("INSTALLED") }
                        }
                    }

                    PackageInstaller.STATUS_FAILURE_ABORTED -> {
                        if (settled.compareAndSet(false, true)) {
                            mainHandler.removeCallbacks(cleanupTimeout)
                            runCatching { appContext.unregisterReceiver(this) }
                            mainHandler.post {
                                result.error("INSTALL_ABORTED", statusMessage ?: "Installation cancelled.", null)
                            }
                        }
                    }

                    else -> {
                        if (settled.compareAndSet(false, true)) {
                            mainHandler.removeCallbacks(cleanupTimeout)
                            runCatching { appContext.unregisterReceiver(this) }
                            mainHandler.post {
                                // Try FileProvider fallback on generic session failure if OEM blocks sessions.
                                try {
                                    launchFileProviderInstaller(activity, apkFile)
                                    result.success("STARTED")
                                } catch (_: Exception) {
                                    result.error(
                                        "INSTALL_FAILED_$status",
                                        statusMessage ?: "Android installer failed (status $status).",
                                        null
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        ContextCompat.registerReceiver(
            appContext,
            receiver,
            IntentFilter(action),
            ContextCompat.RECEIVER_EXPORTED
        )

        val session = installer.openSession(sessionId)
        try {
            session.openWrite("base.apk", 0, apkFile.length()).use { out ->
                FileInputStream(apkFile).use { input ->
                    val buffer = ByteArray(64 * 1024)
                    var read: Int
                    while (input.read(buffer).also { read = it } != -1) {
                        out.write(buffer, 0, read)
                    }
                    session.fsync(out)
                }
            }

            val callbackIntent = Intent(action).apply {
                setPackage(appContext.packageName)
            }
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val pendingIntent = PendingIntent.getBroadcast(
                appContext,
                sessionId,
                callbackIntent,
                piFlags
            )

            mainHandler.postDelayed(cleanupTimeout, 12000L)
            session.commit(pendingIntent.intentSender)
        } catch (e: Exception) {
            mainHandler.removeCallbacks(cleanupTimeout)
            if (settled.compareAndSet(false, true)) {
                runCatching { appContext.unregisterReceiver(receiver) }
            }
            runCatching { session.abandon() }
            throw e
        } finally {
            runCatching { session.close() }
        }
    }

    private fun launchFileProviderInstaller(activity: Activity, apkFile: File) {
        val contentUri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            apkFile
        )

        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(contentUri, "application/vnd.android.package-archive")
            clipData = ClipData.newRawUri("APK", contentUri)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        grantUriToHandlers(activity, viewIntent, contentUri)

        try {
            activity.startActivity(viewIntent)
        } catch (_: Exception) {
            @Suppress("DEPRECATION")
            val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                data = contentUri
                clipData = ClipData.newRawUri("APK", contentUri)
                putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                putExtra(Intent.EXTRA_RETURN_RESULT, true)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            grantUriToHandlers(activity, installIntent, contentUri)
            activity.startActivity(installIntent)
        }
    }

    private fun grantUriToHandlers(context: Context, intent: Intent, uri: Uri) {
        val pm = context.packageManager
        val resInfoList = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
        }
        for (resolveInfo in resInfoList) {
            val targetPkg = resolveInfo.activityInfo?.packageName ?: continue
            runCatching {
                context.grantUriPermission(targetPkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableIntentExtra(intent: Intent): Intent? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        }
    }

    @Suppress("DEPRECATION")
    private fun getPackageInfoCompat(pm: PackageManager, pkg: String): PackageInfo {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES.toLong()
        } else {
            PackageManager.GET_SIGNATURES.toLong()
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(flags))
        } else {
            pm.getPackageInfo(pkg, flags.toInt())
        }
    }

    @Suppress("DEPRECATION")
    private fun getPackageArchiveInfoCompat(pm: PackageManager, path: String): PackageInfo? {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES.toLong()
        } else {
            PackageManager.GET_SIGNATURES.toLong()
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(path, PackageManager.PackageInfoFlags.of(flags))
        } else {
            pm.getPackageArchiveInfo(path, flags.toInt())
        }
    }

    private fun getVersionCodeCompat(pkgInfo: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkgInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            pkgInfo.versionCode.toLong()
        }
    }

    @Suppress("DEPRECATION")
    private fun getSigningDigests(pkgInfo: PackageInfo): Set<String> {
        val sigs: Array<Signature>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            pkgInfo.signingInfo?.let { info ->
                if (info.hasMultipleSigners()) info.apkContentsSigners else info.signingCertificateHistory
            }
        } else {
            pkgInfo.signatures
        }
        if (sigs == null) return emptySet()
        val digest = MessageDigest.getInstance("SHA-256")
        return sigs.map { sig ->
            digest.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
        }.toSet()
    }
}

