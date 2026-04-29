package ai.oleksandrai.app

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.ResultReceiver
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

class MediaProjectionCaptureService : Service() {
  companion object {
    const val EXTRA_RESULT_CODE = "result_code"
    const val EXTRA_RESULT_DATA = "result_data"
    const val EXTRA_RESULT_RECEIVER = "result_receiver"

    private const val CHANNEL_ID = "oleksandrai_media_projection"
    private const val NOTIFICATION_ID = 4077
  }

  private var mediaProjection: MediaProjection? = null
  private var virtualDisplay: VirtualDisplay? = null
  private var imageReader: ImageReader? = null
  private val handler = Handler(Looper.getMainLooper())

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    startCaptureForeground()

    val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
      ?: Activity.RESULT_CANCELED
    val dataIntent = parcelableIntentExtra(intent, EXTRA_RESULT_DATA)
    val receiver = parcelableResultReceiverExtra(intent, EXTRA_RESULT_RECEIVER)

    if (resultCode != Activity.RESULT_OK || dataIntent == null || receiver == null) {
      sendResult(
        receiver,
        captured = false,
        cancelled = true,
        error = "Missing capture consent data.",
      )
      stopSelf()
      return START_NOT_STICKY
    }

    captureSingleScreenshot(resultCode, dataIntent, receiver)
    return START_NOT_STICKY
  }

  override fun onDestroy() {
    cleanupCapture()
    super.onDestroy()
  }

  private fun captureSingleScreenshot(
    resultCode: Int,
    dataIntent: Intent,
    receiver: ResultReceiver,
  ) {
    val projectionManager = getSystemService(MediaProjectionManager::class.java)
    if (projectionManager == null) {
      sendResult(receiver, captured = false, error = "MediaProjection unavailable.")
      stopSelf()
      return
    }

    val projection = projectionManager.getMediaProjection(resultCode, dataIntent)
    if (projection == null) {
      sendResult(receiver, captured = false, error = "Unable to start projection.")
      stopSelf()
      return
    }

    mediaProjection = projection

    val (width, height, densityDpi) = screenMetrics()
    val reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
    imageReader = reader

    val callback = object : MediaProjection.Callback() {
      override fun onStop() {
        cleanupCapture()
      }
    }
    projection.registerCallback(callback, handler)

    val display = projection.createVirtualDisplay(
      "oa-screenshot",
      width,
      height,
      densityDpi,
      DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
      reader.surface,
      null,
      handler,
    )
    virtualDisplay = display

    var finished = false
    fun finish(
      captured: Boolean,
      cancelled: Boolean = false,
      path: String? = null,
      error: String? = null,
      outWidth: Int = width,
      outHeight: Int = height,
    ) {
      if (finished) {
        return
      }
      finished = true
      sendResult(
        receiver = receiver,
        captured = captured,
        cancelled = cancelled,
        path = path,
        width = outWidth,
        height = outHeight,
        error = error,
      )
      cleanupCapture()
      stopSelf()
    }

    reader.setOnImageAvailableListener(
      { imageSource ->
        val image = imageSource.acquireLatestImage() ?: return@setOnImageAvailableListener
        try {
          val file = persistImage(image, width, height)
          finish(
            captured = true,
            path = file.absolutePath,
            outWidth = width,
            outHeight = height,
          )
        } catch (error: Throwable) {
          finish(
            captured = false,
            error = error.message ?: "Unable to persist screenshot.",
          )
        } finally {
          image.close()
        }
      },
      handler,
    )

    handler.postDelayed(
      {
        finish(captured = false, error = "Screenshot timeout.")
      },
      3500L,
    )
  }

  private fun persistImage(image: Image, width: Int, height: Int): File {
    val plane = image.planes.first()
    val buffer = plane.buffer
    val pixelStride = plane.pixelStride
    val rowStride = plane.rowStride
    val rowPadding = max(0, rowStride - pixelStride * width)

    val bitmap = Bitmap.createBitmap(
      width + rowPadding / pixelStride,
      height,
      Bitmap.Config.ARGB_8888,
    )
    bitmap.copyPixelsFromBuffer(buffer)
    val cropped = Bitmap.createBitmap(bitmap, 0, 0, width, height)
    bitmap.recycle()

    val targetDir = File(cacheDir, "captures").apply {
      if (!exists()) {
        mkdirs()
      }
    }
    val file = File(targetDir, "capture_${System.currentTimeMillis()}.png")
    FileOutputStream(file).use { output ->
      cropped.compress(Bitmap.CompressFormat.PNG, 100, output)
      output.flush()
    }
    cropped.recycle()
    return file
  }

  private fun startCaptureForeground() {
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val channel = NotificationChannel(
        CHANNEL_ID,
        "OleksandrAi Capture",
        NotificationManager.IMPORTANCE_LOW,
      )
      manager.createNotificationChannel(channel)
    }

    val openIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    }
    val pendingIntent = PendingIntent.getActivity(
      this,
      1001,
      openIntent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
      .setSmallIcon(R.mipmap.ic_launcher)
      .setContentTitle("OleksandrAi")
      .setContentText("Capturing screenshot for analysis")
      .setOngoing(true)
      .setSilent(true)
      .setContentIntent(pendingIntent)
      .build()

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
      startForeground(
        NOTIFICATION_ID,
        notification,
        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
      )
    } else {
      startForeground(NOTIFICATION_ID, notification)
    }
  }

  private fun screenMetrics(): Triple<Int, Int, Int> {
    val wm = getSystemService(WindowManager::class.java)
    val bounds = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      wm.maximumWindowMetrics.bounds
    } else {
      @Suppress("DEPRECATION")
      val display = wm.defaultDisplay
      val metrics = android.util.DisplayMetrics()
      @Suppress("DEPRECATION")
      display.getRealMetrics(metrics)
      return Triple(
        max(1, metrics.widthPixels),
        max(1, metrics.heightPixels),
        max(1, metrics.densityDpi),
      )
    }
    val density = resources.configuration.densityDpi
    return Triple(max(1, bounds.width()), max(1, bounds.height()), max(1, density))
  }

  private fun cleanupCapture() {
    handler.removeCallbacksAndMessages(null)
    imageReader?.setOnImageAvailableListener(null, null)
    imageReader?.close()
    imageReader = null
    virtualDisplay?.release()
    virtualDisplay = null
    mediaProjection?.stop()
    mediaProjection = null
  }

  private fun sendResult(
    receiver: ResultReceiver?,
    captured: Boolean,
    cancelled: Boolean = false,
    path: String? = null,
    width: Int = 0,
    height: Int = 0,
    error: String? = null,
  ) {
    if (receiver == null) {
      return
    }
    val data = Bundle().apply {
      putBoolean("captured", captured)
      putBoolean("cancelled", cancelled)
      putString("path", path)
      putInt("width", width)
      putInt("height", height)
      putString("error", error)
    }
    receiver.send(0, data)
  }

  private fun parcelableIntentExtra(intent: Intent?, key: String): Intent? {
    if (intent == null) {
      return null
    }
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      intent.getParcelableExtra(key, Intent::class.java)
    } else {
      @Suppress("DEPRECATION")
      intent.getParcelableExtra(key)
    }
  }

  private fun parcelableResultReceiverExtra(intent: Intent?, key: String): ResultReceiver? {
    if (intent == null) {
      return null
    }
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      intent.getParcelableExtra(key, ResultReceiver::class.java)
    } else {
      @Suppress("DEPRECATION")
      intent.getParcelableExtra(key)
    }
  }
}
