package id.klippy.app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pdfStatementPlugin: PdfStatementPlugin? = null
    private var pdfChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val plugin = PdfStatementPlugin(this)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PdfStatementPlugin.CHANNEL,
        )
        pdfStatementPlugin = plugin
        pdfChannel = channel
        channel.setMethodCallHandler(plugin)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (pdfStatementPlugin?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        pdfChannel?.setMethodCallHandler(null)
        pdfChannel = null
        pdfStatementPlugin?.dispose()
        pdfStatementPlugin = null
        super.onDestroy()
    }
}
