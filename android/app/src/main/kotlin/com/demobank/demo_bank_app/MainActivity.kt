package com.demobank.demo_bank_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.system.exitProcess

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val SECURITY_CHANNEL = "com.demobank.demo_bank_app/security"
        private const val APP_UPDATE_CHANNEL = "com.demobank.demo_bank_app/app_update"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecureScreen" -> {
                        val secure = call.argument<Boolean>("secure") ?: false
                        runOnUiThread {
                            if (secure) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                            result.success(true)
                        }
                    }
                    "isDeviceRooted" -> {
                        result.success(checkRootIndicators())
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getVersionInfo" -> {
                        try {
                            val (versionName, buildNum) = ApkUpdaterHelper.getInstalledVersionInfo(this)
                            result.success(
                                mapOf(
                                    "versionName" to versionName,
                                    "buildNumber" to buildNum
                                )
                            )
                        } catch (e: Exception) {
                            result.error("VERSION_ERROR", e.message, null)
                        }
                    }
                    "openUpdateUrl" -> {
                        val url = call.argument<String>("url")?.trim()
                        if (url.isNullOrEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                addCategory(Intent.CATEGORY_BROWSABLE)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_URL_ERROR", e.message, null)
                        }
                    }
                    "canInstallPackages" -> {
                        result.success(ApkUpdaterHelper.canInstallPackages(this))
                    }
                    "requestInstallPermission" -> {
                        try {
                            if (!ApkUpdaterHelper.canInstallPackages(this)) {
                                ApkUpdaterHelper.openInstallPermissionSettings(this)
                                result.success(false)
                            } else {
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.error("PERMISSION_ERROR", e.message, null)
                        }
                    }
                    "verifyApk" -> {
                        val path = call.argument<String>("filePath")?.trim()
                        val expectedBuild = call.argument<Int>("expectedBuildNumber") ?: -1
                        if (path.isNullOrEmpty()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }
                        when (val check = ApkUpdaterHelper.verifyApk(this, File(path), expectedBuild)) {
                            ApkUpdaterHelper.VerifyResult.Ok -> result.success("OK")
                            is ApkUpdaterHelper.VerifyResult.Invalid -> {
                                if (check.deleteFile) {
                                    runCatching { File(path).delete() }
                                }
                                result.error(check.code, check.message, null)
                            }
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("filePath")?.trim()
                        val expectedBuild = call.argument<Int>("expectedBuildNumber") ?: -1
                        if (path.isNullOrEmpty()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }
                        val apkFile = File(path)
                        if (!apkFile.exists() || apkFile.length() <= 0L) {
                            result.error("FILE_NOT_FOUND", "APK file not found", null)
                            return@setMethodCallHandler
                        }
                        try {
                            ApkUpdaterHelper.installApk(this, apkFile, result, expectedBuild)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }
                    "restartApp" -> {
                        try {
                            val launchIntent =
                                packageManager.getLaunchIntentForPackage(packageName)
                            if (launchIntent != null) {
                                launchIntent.addFlags(
                                    Intent.FLAG_ACTIVITY_NEW_TASK or
                                        Intent.FLAG_ACTIVITY_CLEAR_TASK
                                )
                                startActivity(launchIntent)
                                finishAffinity()
                                exitProcess(0)
                            } else {
                                result.success(false)
                            }
                        } catch (e: Exception) {
                            result.error("RESTART_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun checkRootIndicators(): Boolean {
        val buildTags = Build.TAGS
        if (buildTags != null && buildTags.contains("test-keys")) {
            return true
        }
        val suPaths = arrayOf(
            "/system/app/Superuser.apk",
            "/sbin/su",
            "/system/bin/su",
            "/system/xbin/su",
            "/data/local/xbin/su",
            "/data/local/bin/su",
            "/system/sd/xbin/su",
            "/su/bin/su",
            "/sbin/magisk"
        )
        return suPaths.any { File(it).exists() }
    }
}
