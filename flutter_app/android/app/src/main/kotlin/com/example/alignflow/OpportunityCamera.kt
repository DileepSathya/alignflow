package com.example.alignflow

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.ExifInterface
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.concurrent.TimeUnit

internal class OpportunityCamera(private val activity: Activity) {
    companion object {
        const val CAMERA_PERMISSION = 6011
        const val LOCATION_PERMISSION = 6012
        const val TAKE_PHOTO = 6013
        const val MAX_BYTES = 12 * 1024 * 1024
    }

    private val handler = Handler(Looper.getMainLooper())
    private val locations = activity.getSystemService(LocationManager::class.java)
    private var pending: MethodChannel.Result? = null
    private var file: File? = null
    private var listener: LocationListener? = null
    private var timeout: Runnable? = null

    fun handle(call: String, result: MethodChannel.Result) {
        when (call) {
            "locationSettings" -> {
                activity.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                result.success(null)
            }
            "appSettings" -> {
                activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null)))
                result.success(null)
            }
            "capture" -> {
                if (pending != null) {
                    result.error("busy", "A photo capture is already in progress.", null)
                    return
                }
                pending = result
                if (granted(Manifest.permission.CAMERA)) checkLocation()
                else activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_PERMISSION)
            }
            else -> result.notImplemented()
        }
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun checkLocation() {
        if (granted(Manifest.permission.ACCESS_FINE_LOCATION)) launchCamera()
        else activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION), LOCATION_PERMISSION)
    }

    fun permissionResult(requestCode: Int) {
        if (pending == null) return
        when (requestCode) {
            CAMERA_PERMISSION -> {
                if (granted(Manifest.permission.CAMERA)) checkLocation()
                else fail("camera_denied", "Enable camera access in Settings to take a photo.")
            }
            LOCATION_PERMISSION -> {
                if (granted(Manifest.permission.ACCESS_FINE_LOCATION)) launchCamera()
                else fail("location_denied", "Enable precise location in Settings to geotag the photo.")
            }
        }
    }

    private fun launchCamera() {
        if (!locations.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            fail("gps_disabled", "Turn on device location services to take a geotagged photo.")
            return
        }
        try {
            val directory = File(activity.cacheDir, "opportunity-camera").apply { mkdirs() }
            val output = File.createTempFile("capture-", ".jpg", directory)
            file = output
            val uri = FileProvider.getUriForFile(activity,
                "${activity.packageName}.opportunity-photos", output)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("Opportunity photo", uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            activity.startActivityForResult(intent, TAKE_PHOTO)
        } catch (e: Exception) {
            fail("camera_unavailable", "Could not open the camera. Check that a camera app is installed.")
        }
    }

    fun activityResult(requestCode: Int, resultCode: Int) {
        if (pending == null || requestCode != TAKE_PHOTO) return
        if (resultCode != Activity.RESULT_OK) {
            clear()?.success(null)
            return
        }
        val output = file
        val length = output?.length() ?: 0
        if (output == null || length == 0L || length > MAX_BYTES) {
            fail("capture_failed", "The camera must return a photo of 12 MB or smaller.")
            return
        }
        val capturedAt = captureTime(output)
        fun deliver(location: Location) {
            val bytes = try { output.readBytes() } catch (e: Exception) {
                fail("capture_failed", "Could not read the captured photo.")
                return
            }
            clear()?.success(mapOf(
                "bytes" to bytes,
                "latitude" to location.latitude,
                "longitude" to location.longitude,
                "captured_at" to capturedAt,
            ))
        }
        try {
            if (!locations.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                fail("gps_disabled", "Turn on device location services and retake the photo.")
                return
            }
            val recent = locations.getLastKnownLocation(LocationManager.GPS_PROVIDER)
            if (recent != null && SystemClock.elapsedRealtimeNanos() - recent.elapsedRealtimeNanos
                <= TimeUnit.SECONDS.toNanos(8)) {
                deliver(recent)
                return
            }
            val callback = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    if (pending != null) deliver(location)
                }

                override fun onProviderEnabled(provider: String) = Unit

                override fun onProviderDisabled(provider: String) {
                    fail("gps_disabled", "Turn on device location services and retake the photo.")
                }

                @Deprecated("Required on older Android versions")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
            }
            listener = callback
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 0L, 0f, callback, Looper.getMainLooper())
            val deadline = Runnable { fail("location_timeout", "No GPS fix. Move to an open area and retake the photo.") }
            timeout = deadline
            handler.postDelayed(deadline, 20000)
        } catch (e: SecurityException) {
            fail("location_denied", "Enable precise location in Settings to geotag the photo.")
        }
    }

    private fun captureTime(output: File): Long {
        return try {
            val exif = ExifInterface(output.absolutePath)
            val date = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
            val offset = exif.getAttribute("OffsetTimeOriginal")
            if (date == null) return System.currentTimeMillis()
            val parser = SimpleDateFormat(
                if (offset == null) "yyyy:MM:dd HH:mm:ss" else "yyyy:MM:dd HH:mm:ssXXX",
                Locale.US,
            ).apply { isLenient = false }
            parser.parse(date + (offset ?: ""))?.time ?: System.currentTimeMillis()
        } catch (e: Exception) {
            System.currentTimeMillis()
        }
    }

    private fun clear(): MethodChannel.Result? {
        listener?.let { locations.removeUpdates(it) }
        timeout?.let { handler.removeCallbacks(it) }
        listener = null
        timeout = null
        file?.delete()
        file = null
        return pending.also { pending = null }
    }

    private fun fail(code: String, message: String) {
        clear()?.error(code, message, null)
    }

    fun dispose() {
        fail("interrupted", "Photo capture was interrupted. Please try again.")
    }
}
