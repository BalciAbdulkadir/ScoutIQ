package com.footylore.app

import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Paylaşım kartını Instagram Hikayesi'ne gönderir (lib/services/kart_paylasimi.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "footylore/instagram").setMethodCallHandler { cagri, sonuc ->
            when (cagri.method) {
                "yukluMu" -> sonuc.success(instagramYuklu())
                "hikayeyePaylas" -> {
                    val yol = cagri.argument<String>("dosyaYolu")
                    sonuc.success(yol != null && hikayeyePaylas(yol))
                }
                else -> sonuc.notImplemented()
            }
        }
    }

    private fun instagramYuklu(): Boolean = try {
        @Suppress("DEPRECATION")
        packageManager.getPackageInfo(INSTAGRAM, 0)
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    // Meta'nın "Sharing to Stories" intent'i. Facebook App ID (res/values/strings.xml, facebook_app_id) boşsa açılmaz,
    // Dart tarafı telefonun paylaşım penceresine döner.
    private fun hikayeyePaylas(yol: String): Boolean {
        val uygulamaKimligi = getString(R.string.facebook_app_id).trim()
        if (uygulamaKimligi.isEmpty() || !instagramYuklu()) return false
        return try {
            val uri = FileProvider.getUriForFile(this, PAYLASIM_SAGLAYICISI, File(yol))
            val niyet = Intent("com.instagram.share.ADD_TO_STORY").apply {
                setDataAndType(uri, "image/png")
                putExtra("source_application", uygulamaKimligi)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                setPackage(INSTAGRAM)
            }
            grantUriPermission(INSTAGRAM, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(niyet)
            true
        } catch (e: Exception) {
            false
        }
    }

    companion object {
        private const val INSTAGRAM = "com.instagram.android"
        private const val PAYLASIM_SAGLAYICISI = "com.footylore.app.paylasim"
    }
}
