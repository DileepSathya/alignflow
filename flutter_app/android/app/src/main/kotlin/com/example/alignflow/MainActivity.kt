package com.example.alignflow

import io.flutter.embedding.android.FlutterActivity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "alignflow/opportunity_camera")
            .setMethodCallHandler { call, result -> opportunityCamera.handle(call.method, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "alignflow/plan_notes")
            .setMethodCallHandler { call, result ->
                if (call.method != "copy") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val text = call.argument<String>("text")
                val html = call.argument<String>("html")
                if (text == null || html == null) {
                    result.error("invalid_note", "Missing clipboard content", null)
                    return@setMethodCallHandler
                }
                val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.setPrimaryClip(ClipData.newHtmlText("Treatment plan", text, html))
                result.success(null)
            }
    }

    private val opportunityCamera by lazy { OpportunityCamera(this) }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        opportunityCamera.permissionResult(requestCode)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        opportunityCamera.activityResult(requestCode, resultCode)
    }

    override fun onDestroy() {
        opportunityCamera.dispose()
        super.onDestroy()
    }
}