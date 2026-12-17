package com.example.misda_fee_collector_fresh

import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/whatsapp")
            .setMethodCallHandler { call, result ->
                if (call.method == "sendImage") {
                    val phone = call.argument<String>("phone")!!
                    val path = call.argument<String>("path")!!
                    val text = call.argument<String>("text")

                    val uri = FileProvider.getUriForFile(
                        this, "${applicationContext.packageName}.fileprovider", File(path)
                    )
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_TEXT, text)
                        putExtra("jid", "$phone@s.whatsapp.net")
                        setPackage("com.whatsapp") // "com.whatsapp.w4b" for WhatsApp Business
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    try {
                        startActivity(intent)
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
}