package com.example.controller_sennor_heath_app
import io.flutter.embedding.engine.FlutterEngine

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity(){
    private lateinit var usbPermissionHandler: USBPermissionHandler
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        usbPermissionHandler = USBPermissionHandler(this)
        usbPermissionHandler.setupMethodChannel(flutterEngine)
    }
}
