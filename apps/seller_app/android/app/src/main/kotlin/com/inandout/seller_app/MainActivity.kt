package com.inandout.seller_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "inout/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method == "pick") pickPhotos(result) else result.notImplemented()
            }
    }

    /**
     * Selector de archivos del sistema, varias fotos a la vez. No se usa el
     * selector de fotos (ACTION_PICK_IMAGES) porque quita la ubicación.
     */
    private fun pickPhotos(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "La galería ya está abierta", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        pendingPick = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, PICK_PHOTOS)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.error("unavailable", "Este celular no tiene selector de archivos", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_PHOTOS) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        // Null si Android cerró la app con el selector abierto: se elige de nuevo.
        val result = pendingPick ?: return
        pendingPick = null
        val uris = if (resultCode == Activity.RESULT_OK) selectedUris(data) else emptyList()
        // Copiar puede tardar (varias fotos grandes): fuera del hilo de la pantalla.
        thread {
            val dir = File(cacheDir, "gallery_pick")
            dir.deleteRecursively() // copias de una selección anterior interrumpida
            dir.mkdirs()
            // Una foto que no se pudo copiar se entrega igual: al leerla falla
            // y el vendedor ve cuántas no se pudieron abrir.
            val paths = uris.map { copyToCache(it, dir) }
            Handler(Looper.getMainLooper()).post { result.success(paths) }
        }
    }

    private fun selectedUris(data: Intent?): List<Uri> {
        val clip = data?.clipData
        if (clip != null) return (0 until clip.itemCount).map { clip.getItemAt(it).uri }
        return listOfNotNull(data?.data)
    }

    private fun copyToCache(uri: Uri, dir: File): String {
        val file = File(dir, UUID.randomUUID().toString())
        try {
            contentResolver.openInputStream(uri)?.use { input ->
                file.outputStream().use { input.copyTo(it) }
            }
        } catch (e: Exception) {
            file.delete()
        }
        return file.path
    }

    private companion object {
        const val PICK_PHOTOS = 4107
    }
}
