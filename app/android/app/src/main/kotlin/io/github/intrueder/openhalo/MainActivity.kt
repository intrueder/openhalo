package io.github.intrueder.openhalo

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AlertsChannels.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }
}
