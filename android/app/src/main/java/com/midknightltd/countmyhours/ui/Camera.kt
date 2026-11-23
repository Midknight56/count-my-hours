package com.midknightltd.countmyhours.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

internal data class HoursPhoto(val bitmap: Bitmap, val jpeg: ByteArray)
internal data class HoursCamera(val capture: () -> Unit, val pick: () -> Unit)

private fun decodePhoto(context: Context, uri: Uri): HoursPhoto? = runCatching {
    val image = if (android.os.Build.VERSION.SDK_INT >= 28) {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, info, _ ->
            val longest = maxOf(info.size.width, info.size.height)
            if (longest > 2048) {
                decoder.setTargetSize((info.size.width * 2048L / longest).toInt().coerceAtLeast(1),
                    (info.size.height * 2048L / longest).toInt().coerceAtLeast(1))
            }
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
    } else {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
        options.inJustDecodeBounds = false
        options.inSampleSize = 1
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 2048) options.inSampleSize *= 2
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
    } ?: return null
    val bytes = ByteArrayOutputStream()
    if (!image.compress(Bitmap.CompressFormat.JPEG, 85, bytes)) return null
    HoursPhoto(image, bytes.toByteArray())
}.getOrNull()

@Composable
internal fun rememberHoursCamera(onResult: (HoursPhoto?) -> Unit): HoursCamera {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val folder = File(context.cacheDir, "export")
    var pending by rememberSaveable { mutableStateOf<String?>(null) }
    fun uri(file: File) = FileProvider.getUriForFile(context, context.packageName + ".copies", file)
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val file = pending?.let { File(folder, it) }
        pending = null
        if (file != null) {
            scope.launch {
                val photo = try {
                    if (ok) withContext(Dispatchers.IO) { decodePhoto(context, uri(file)) } else null
                } finally {
                    file.delete()
                }
                if (ok) onResult(photo)
            }
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { selected ->
        if (selected != null) scope.launch {
            onResult(withContext(Dispatchers.IO) { decodePhoto(context, selected) })
        }
    }
    return HoursCamera(capture = {
        if (pending == null) {
            var file: File? = null
            if (runCatching {
                folder.mkdirs()
                val shot = File.createTempFile("hours-photo-", ".jpg", folder)
                file = shot
                pending = shot.name
                camera.launch(uri(shot))
            }.isFailure) {
                file?.delete()
                pending = null
                onResult(null)
            }
        }
    }, pick = {
        if (runCatching { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }.isFailure) {
            onResult(null)
        }
    })
}

