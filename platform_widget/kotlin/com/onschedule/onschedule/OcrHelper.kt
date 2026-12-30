package com.onschedule.onschedule

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import java.io.File

object OcrHelper {
    fun recognize(context: Context, imagePath: String, callback: (String) -> Unit) {
        try {
            val file = File(imagePath)
            if (!file.exists()) {
                callback("")
                return
            }
            val image = InputImage.fromFilePath(context, Uri.fromFile(file))
            val recognizer = TextRecognition.getClient(
                ChineseTextRecognizerOptions.Builder().build()
            )
            recognizer.process(image)
                .addOnSuccessListener { result ->
                    recognizer.close()
                    callback(result.text ?: "")
                }
                .addOnFailureListener {
                    recognizer.close()
                    callback("")
                }
        } catch (_: Exception) {
            callback("")
        }
    }
}
