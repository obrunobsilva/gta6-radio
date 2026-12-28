package com.obrunobsilva.gta6radio

import android.os.StatFs
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity: botões de mídia chegam ao player em segundo plano.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Espaço livre do armazenamento interno, para conferir antes
        // de importar o pacote de músicas (~4 GB) para dentro do app.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gta6_radio/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "freeBytes" -> result.success(StatFs(filesDir.path).availableBytes)
                    else -> result.notImplemented()
                }
            }
    }
}
