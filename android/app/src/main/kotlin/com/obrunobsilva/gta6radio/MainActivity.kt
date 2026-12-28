package com.obrunobsilva.gta6radio

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.Bundle
import android.os.StatFs
import android.provider.OpenableColumns
import android.view.View
import android.system.Os
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// AudioServiceActivity: botões de mídia chegam ao player em segundo plano.
class MainActivity : AudioServiceActivity() {
    private var pickResult: MethodChannel.Result? = null
    private val openDocuments = mutableMapOf<String, ParcelFileDescriptor>()
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        esconderBarrasDoSistema()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // Voltar do menu/seletor traz a barra de volta em multimídia
        // antiga: reaplica sempre que a janela recupera o foco.
        if (hasFocus) esconderBarrasDoSistema()
    }

    // Tela cheia imersiva pelo caminho clássico, que multimídia com
    // Android antigo entende (o SystemChrome do Flutter faz o mesmo
    // pedido; os dois juntos cobrem aparelho novo e velho).
    @Suppress("DEPRECATION")
    private fun esconderBarrasDoSistema() {
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            )
    }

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
        // Seletor de arquivos do sistema (SAF): o usuário escolhe o
        // pacote em qualquer pasta e o Android entrega a leitura
        // pelo documento, sem permissão de armazenamento. A leitura
        // é por offset no descritor: nada de copiar ~5 GB p/ cache.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gta6_radio/document")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pickDocument(result)
                    "length" -> documentLength(call.argument<String>("uri"), result)
                    "readAt" -> readAt(
                        call.argument<String>("uri"),
                        (call.argument<Number>("offset"))?.toLong() ?: 0L,
                        (call.argument<Number>("length"))?.toInt() ?: 0,
                        result
                    )
                    "close" -> {
                        closeDocument(call.argument<String>("uri"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickDocument(result: MethodChannel.Result) {
        if (pickResult != null) {
            result.error("busy", "Seletor já aberto.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            // Qualquer tipo: multimídia antiga não conhece o MIME de
            // .tar e esconderia o arquivo. Quem valida é o conteúdo.
            type = "*/*"
        }
        try {
            pickResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICK_DOCUMENT)
        } catch (e: Exception) {
            pickResult = null
            result.error("no_picker", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_PICK_DOCUMENT) return
        val result = pickResult ?: return
        pickResult = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(null) // cancelou a escolha
            return
        }
        ioExecutor.execute {
            try {
                val descriptor = contentResolver.openFileDescriptor(uri, "r")
                    ?: throw IllegalStateException("documento sem descritor")
                val key = uri.toString()
                synchronized(openDocuments) {
                    openDocuments.remove(key)?.close()
                    openDocuments[key] = descriptor
                }
                val info = queryDocumentInfo(uri)
                mainHandler.post {
                    result.success(
                        mapOf(
                            "uri" to key,
                            "name" to info.first,
                            "size" to info.second
                        )
                    )
                }
            } catch (e: Exception) {
                mainHandler.post { result.error("open_failed", e.message, null) }
            }
        }
    }

    private fun queryDocumentInfo(uri: Uri): Pair<String, Long> {
        var name = "gta6-radio-data.tar"
        var size = -1L
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIndex >= 0 && !cursor.isNull(nameIndex)) {
                        name = cursor.getString(nameIndex) ?: name
                    }
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) {
                        size = cursor.getLong(sizeIndex)
                    }
                }
            }
        } catch (_: Exception) {
            // Nome/tamanho são só exibição; a leitura não depende deles.
        }
        if (size < 0) {
            try {
                synchronized(openDocuments) {
                    size = openDocuments[uri.toString()]?.statSize ?: -1L
                }
            } catch (_: Exception) {
            }
        }
        return name to size
    }

    private fun descriptorFor(uri: String?): ParcelFileDescriptor {
        val descriptor = synchronized(openDocuments) { openDocuments[uri] }
        return descriptor ?: throw IllegalStateException("documento fechado")
    }

    private fun documentLength(uri: String?, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val size = descriptorFor(uri).statSize
                mainHandler.post { result.success(size) }
            } catch (e: Exception) {
                mainHandler.post { result.error("length_failed", e.message, null) }
            }
        }
    }

    private fun readAt(
        uri: String?,
        offset: Long,
        length: Int,
        result: MethodChannel.Result
    ) {
        ioExecutor.execute {
            try {
                val descriptor = descriptorFor(uri)
                val buffer = ByteArray(length)
                var read = 0
                while (read < length) {
                    val chunk = Os.pread(
                        descriptor.fileDescriptor,
                        buffer,
                        read,
                        length - read,
                        offset + read
                    )
                    if (chunk <= 0) break
                    read += chunk
                }
                val bytes = if (read == length) buffer else buffer.copyOf(read)
                mainHandler.post { result.success(bytes) }
            } catch (e: Exception) {
                mainHandler.post { result.error("read_failed", e.message, null) }
            }
        }
    }

    private fun closeDocument(uri: String?) {
        synchronized(openDocuments) {
            try {
                openDocuments.remove(uri)?.close()
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val REQUEST_PICK_DOCUMENT = 4711
    }
}
