package dev.captureguard.capture_guard

import android.app.Activity
import android.app.AlertDialog
import android.content.res.Configuration
import android.os.Build
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding

/**
 * Blocks captures with [FLAG_SECURE].
 *
 * The app is then black in screenshots, recordings and the recent apps. Some
 * versions refuse the screenshot instead and show a message. Android offers no
 * way to capture something else, so the placeholder is ignored.
 */
class CaptureGuardPlugin :
    FlutterPlugin,
    ActivityAware,
    CaptureGuardHostApi {
    private var activity: Activity? = null
    private var enabled = false

    /** Whether this plugin set the flag, as opposed to the app itself. */
    private var ownsFlag = false

    private var message: String? = null

    /** An `Activity.ScreenCaptureCallback`, which older versions do not know. */
    private var captureCallback: Any? = null
    private var dialog: AlertDialog? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        CaptureGuardHostApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        CaptureGuardHostApi.setUp(binding.binaryMessenger, null)
    }

    override fun enable(backgroundColor: Long, coverWhenInactive: Boolean, message: String?) {
        val activity = activity ?: throw FlutterError("no_view", "There is no activity to protect.")
        enabled = true
        this.message = message
        secure(activity)
        updateCaptureCallback()
    }

    override fun setPlaceholder(png: ByteArray?, pixelRatio: Double) = Unit

    override fun disable() {
        enabled = false
        if (ownsFlag) activity?.window?.clearFlags(FLAG_SECURE)
        ownsFlag = false
        message = null
        updateCaptureCallback()
    }

    /** Listens for screenshots for as long as there is a message to show. */
    private fun updateCaptureCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        val activity = activity ?: return
        val current = captureCallback as Activity.ScreenCaptureCallback?
        if (message != null && current == null) {
            val callback =
                Activity.ScreenCaptureCallback {
                    message?.let { showMessage(activity, it) }
                }
            activity.registerScreenCaptureCallback(activity.mainExecutor, callback)
            captureCallback = callback
        } else if (message == null && current != null) {
            activity.unregisterScreenCaptureCallback(current)
            captureCallback = null
        }
    }

    /**
     * Shows [text] in a dialog, since the system covers toasts with its own
     * notice about the screenshot.
     */
    private fun showMessage(activity: Activity, text: String) {
        if (activity.isFinishing || dialog?.isShowing == true) return
        val night = activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        val theme =
            if (night == Configuration.UI_MODE_NIGHT_YES) {
                android.R.style.Theme_DeviceDefault_Dialog_Alert
            } else {
                android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
            }
        dialog =
            AlertDialog
                .Builder(activity, theme)
                .setMessage(text)
                .setPositiveButton(android.R.string.ok, null)
                .show()
    }

    private fun secure(activity: Activity) {
        val window = activity.window
        if (window.attributes.flags and FLAG_SECURE != 0) return
        window.addFlags(FLAG_SECURE)
        ownsFlag = true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        // A recreated activity has a new window without the flag.
        if (enabled) secure(binding.activity)
        updateCaptureCallback()
    }

    override fun onDetachedFromActivity() {
        dialog?.dismiss()
        dialog = null
        activity = null
        ownsFlag = false
        // The callback goes away together with its activity.
        captureCallback = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
