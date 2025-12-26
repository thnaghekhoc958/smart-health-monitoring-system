package com.example.controller_sennor_heath_app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class USBPermissionHandler(private val context: Context) {
    private val usbManager: UsbManager = context.getSystemService(Context.USB_SERVICE) as UsbManager
    private val channel = "usb_permission_channel"
    private var usbDevice: UsbDevice? = null
    private var usbConnection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var writeEndpoint: UsbEndpoint? = null
    private var readEndpoint: UsbEndpoint? = null
    
    // Supported devices
    private val supportedDevices = listOf(
        DeviceConfig(4292, 60000, "CP210x"),
        DeviceConfig(12346, 4097, "Custom JTAG/Serial Device"),
        DeviceConfig(6790, 29987, "CH340"),
        DeviceConfig(1659, 8963, "PL2303")
    )
    
    data class DeviceConfig(val vendorId: Int, val productId: Int, val name: String)
    
    fun setupMethodChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestUSBPermission" -> {
                    requestUSBPermission(result)
                }
                "getUSBDevices" -> {
                    getUSBDevices(result)
                }
                "connectToDevice" -> {
                    connectToDevice(result)
                }
                "connectToSpecificDevice" -> {
                    val vendorId = call.argument<Int>("vendorId") ?: 0
                    val productId = call.argument<Int>("productId") ?: 0
                    connectToSpecificDevice(vendorId, productId, result)
                }
                "sendCommand" -> {
                    val command = call.arguments as String
                    sendCommand(command, result)
                }
                "disconnectDevice" -> {
                    disconnectDevice(result)
                }
                "checkConnection" -> {
                    checkConnection(result)
                }
                else -> result.notImplemented()
            }
        }
    }
    
    private fun requestUSBPermission(result: MethodChannel.Result) {
        try {
            val devices = usbManager.deviceList.values.toList()
            
            if (devices.isEmpty()) {
                Log.d("USB", "No USB devices found")
                result.success(false)
                return
            }
            
            // Find supported device
            val targetDevice = findSupportedDevice(devices)
            
            if (targetDevice == null) {
                Log.d("USB", "No supported USB device found")
                result.success(false)
                return
            }
            
            usbDevice = targetDevice
            val deviceConfig = getDeviceConfig(targetDevice.vendorId, targetDevice.productId)
            Log.d("USB", "Found supported device: ${deviceConfig?.name ?: "Unknown"} (VID: ${targetDevice.vendorId}, PID: ${targetDevice.productId})")
            
            // QUAN TRỌNG: Kiểm tra permission trực tiếp từ usbManager
            val hasPermission = usbManager.hasPermission(targetDevice)
            Log.d("USB", "Permission check result: $hasPermission")
            
            if (hasPermission) {
                Log.d("USB", "Already has USB permission")
                result.success(true)
            } else {
                Log.d("USB", "Requesting USB permission...")
                requestPermissionWithTimeout(targetDevice, result)
            }
        } catch (e: Exception) {
            Log.e("USB", "Error requesting permission", e)
            result.error("USB_ERROR", "Error requesting permission: ${e.message}", null)
        }
    }
    
    private fun findSupportedDevice(devices: List<UsbDevice>): UsbDevice? {
        return devices.find { device ->
            supportedDevices.any { config ->
                device.vendorId == config.vendorId && device.productId == config.productId
            }
        }
    }
    
    private fun getDeviceConfig(vendorId: Int, productId: Int): DeviceConfig? {
        return supportedDevices.find { it.vendorId == vendorId && it.productId == productId }
    }
    
    private fun requestPermissionWithTimeout(device: UsbDevice, result: MethodChannel.Result) {
        val permissionIntent = PendingIntent.getBroadcast(
            context, 0, 
            Intent(ACTION_USB_PERMISSION), 
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        
        val usbReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (ACTION_USB_PERMISSION == intent.action) {
                    synchronized(this) {
                        val receivedDevice: UsbDevice? = intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                        val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                        
                        Log.d("USB", "Permission received - Granted: $granted, Device: ${receivedDevice?.deviceName}")
                        
                        if (receivedDevice?.vendorId == device.vendorId && receivedDevice.productId == device.productId) {
                            usbDevice = receivedDevice
                            result.success(granted)
                        } else {
                            result.success(false)
                        }
                        
                        try {
                            context.unregisterReceiver(this)
                        } catch (e: Exception) {
                            // Ignore if already unregistered
                        }
                    }
                }
            }
        }
        
        val filter = IntentFilter(ACTION_USB_PERMISSION)
        try {
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(usbReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                context.registerReceiver(usbReceiver, filter)
            }
            
            usbManager.requestPermission(device, permissionIntent)
            
            // Timeout after 5 seconds
            android.os.Handler().postDelayed({
                try {
                    context.unregisterReceiver(usbReceiver)
                    Log.w("USB", "Permission request timeout")
                    result.success(false)
                } catch (e: Exception) {
                    result.success(false)
                }
            }, 5000)
            
        } catch (e: Exception) {
            Log.e("USB", "Error setting up permission request", e)
            result.error("USB_ERROR", "Error setting up permission: ${e.message}", null)
        }
    }
    
    private fun connectToDevice(result: MethodChannel.Result) {
        try {
            // QUAN TRỌNG: Reset state trước khi kết nối mới
            resetConnection()
            
            // Nếu usbDevice không được set, tìm từ danh sách devices
            if (usbDevice == null) {
                val devices = usbManager.deviceList.values.toList()
                usbDevice = findSupportedDevice(devices)
            }
            
            if (usbDevice == null) {
                Log.e("USB", "No supported USB device found for connection")
                result.error("USB_ERROR", "No supported USB device found", null)
                return
            }
            
            val deviceConfig = getDeviceConfig(usbDevice!!.vendorId, usbDevice!!.productId)
            Log.d("USB", "Connecting to device: ${deviceConfig?.name ?: "Unknown"} (VID: ${usbDevice!!.vendorId}, PID: ${usbDevice!!.productId})")
            
            // QUAN TRỌNG: Debug chi tiết về device và permission
            Log.d("USB", "Device details: ${usbDevice!!.deviceName}, DeviceId: ${usbDevice!!.deviceId}")
            Log.d("USB", "All available devices:")
            usbManager.deviceList.values.forEach { device ->
                val hasPerm = usbManager.hasPermission(device)
                Log.d("USB", "  - ${device.deviceName}: VID=${device.vendorId}, PID=${device.productId}, Permission=$hasPerm")
            }
            
            // QUAN TRỌNG: Kiểm tra permission trực tiếp
            val hasPermission = usbManager.hasPermission(usbDevice!!)
            Log.d("USB", "Permission check before connection for ${usbDevice!!.deviceName}: $hasPermission")
            
            if (!hasPermission) {
                Log.e("USB", "No USB permission for device: ${usbDevice!!.deviceName}")
                
                // Thử tìm lại device từ danh sách và kiểm tra permission
                val currentDevices = usbManager.deviceList.values
                val currentDevice = currentDevices.find { 
                    it.vendorId == usbDevice!!.vendorId && it.productId == usbDevice!!.productId 
                }
                
                if (currentDevice != null) {
                    val currentPermission = usbManager.hasPermission(currentDevice)
                    Log.d("USB", "Re-check permission for same device: $currentPermission")
                    
                    if (currentPermission) {
                        Log.d("USB", "Device found with permission, updating usbDevice reference")
                        usbDevice = currentDevice
                        // Tiếp tục kết nối với device mới
                    } else {
                        result.error("USB_ERROR", "No USB permission for device (re-checked)", null)
                        return
                    }
                } else {
                    result.error("USB_ERROR", "Device no longer available", null)
                    return
                }
            }
            
            // Mở kết nối device
            usbConnection = usbManager.openDevice(usbDevice)
            if (usbConnection == null) {
                Log.e("USB", "Failed to open USB device")
                result.error("USB_ERROR", "Failed to open USB device", null)
                return
            }
            
            Log.d("USB", "USB device opened successfully")
            
            // Tìm và setup interface và endpoints
            if (!setupInterfaceAndEndpoints()) {
                Log.e("USB", "Failed to setup interface and endpoints")
                disconnectDeviceSilently()
                result.error("USB_ERROR", "Failed to setup interface and endpoints", null)
                return
            }
            
            Log.d("USB", "USB connection established successfully")
            result.success(true)
            
        } catch (e: Exception) {
            Log.e("USB", "Error connecting to device", e)
            disconnectDeviceSilently()
            result.error("USB_ERROR", "Error connecting: ${e.message}", null)
        }
    }
    
    private fun resetConnection() {
        // Chỉ reset connection-related objects, giữ usbDevice
        usbConnection = null
        usbInterface = null
        writeEndpoint = null
        readEndpoint = null
    }
    
    private fun disconnectDeviceSilently() {
        try {
            usbInterface?.let { 
                usbConnection?.releaseInterface(it)
            }
            usbConnection?.close()
        } catch (e: Exception) {
            // Ignore errors during silent disconnect
        } finally {
            resetConnection()
        }
    }
    
    private fun setupInterfaceAndEndpoints(): Boolean {
        var interfaceClaimed = false
        
        // Strategy 1: Prefer DATA interface (Class=10) for CDC devices
        for (i in 0 until (usbDevice?.interfaceCount ?: 0)) {
            val currentInterface = usbDevice?.getInterface(i)
            if (currentInterface != null && currentInterface.interfaceClass == 10) {
                Log.d("USB", "Found CDC DATA interface $i: Class=${currentInterface.interfaceClass}")
                
                if (tryClaimInterface(currentInterface)) {
                    interfaceClaimed = true
                    break
                }
            }
        }
        
        // Strategy 2: Try any non-COMM interface if DATA interface not found
        if (!interfaceClaimed) {
            Log.d("USB", "No CDC DATA interface found, trying other interfaces...")
            for (i in 0 until (usbDevice?.interfaceCount ?: 0)) {
                val currentInterface = usbDevice?.getInterface(i)
                if (currentInterface != null && currentInterface.interfaceClass != 2) { // Avoid COMM interface
                    Log.d("USB", "Trying interface $i: Class=${currentInterface.interfaceClass}")
                    
                    if (tryClaimInterface(currentInterface)) {
                        interfaceClaimed = true
                        break
                    }
                }
            }
        }
        
        // Strategy 3: Try any interface as last resort
        if (!interfaceClaimed) {
            Log.d("USB", "Trying all interfaces as last resort...")
            for (i in 0 until (usbDevice?.interfaceCount ?: 0)) {
                val currentInterface = usbDevice?.getInterface(i)
                if (currentInterface != null) {
                    Log.d("USB", "Trying interface $i: Class=${currentInterface.interfaceClass}")
                    
                    if (tryClaimInterface(currentInterface)) {
                        interfaceClaimed = true
                        break
                    }
                }
            }
        }
        
        if (!interfaceClaimed) {
            Log.e("USB", "Failed to claim any USB interface")
            return false
        }
        
        if (writeEndpoint == null) {
            Log.e("USB", "No write endpoint found - cannot send commands")
            return false
        }
        
        Log.d("USB", "Interface setup completed - Write endpoint: ${writeEndpoint != null}, Read endpoint: ${readEndpoint != null}")
        return true
    }
    
    private fun tryClaimInterface(usbInterface: UsbInterface): Boolean {
        return if (usbConnection?.claimInterface(usbInterface, true) == true) {
            this.usbInterface = usbInterface
            Log.d("USB", "Successfully claimed interface: Class=${usbInterface.interfaceClass}")
            
            // Find endpoints
            findEndpoints(usbInterface)
            true
        } else {
            Log.w("USB", "Failed to claim interface: Class=${usbInterface.interfaceClass}")
            false
        }
    }
    
    private fun findEndpoints(usbInterface: UsbInterface) {
        for (j in 0 until usbInterface.endpointCount) {
            val endpoint = usbInterface.getEndpoint(j)
            Log.d("USB", "Endpoint $j: type=${endpoint.type}, direction=${endpoint.direction}, address=${endpoint.address}")
            
            when (endpoint.direction) {
                android.hardware.usb.UsbConstants.USB_DIR_IN -> {
                    readEndpoint = endpoint
                    Log.d("USB", "Found READ endpoint")
                }
                android.hardware.usb.UsbConstants.USB_DIR_OUT -> {
                    writeEndpoint = endpoint
                    Log.d("USB", "Found WRITE endpoint")
                }
                else -> {
                    Log.d("USB", "Found endpoint with unknown direction: ${endpoint.direction}")
                }
            }
        }
    }
    
    private fun connectToSpecificDevice(vendorId: Int, productId: Int, result: MethodChannel.Result) {
        try {
            Log.d("USB", "Connecting to specific device: VID=$vendorId, PID=$productId")
            
            val devices = usbManager.deviceList.values.toList()
            usbDevice = devices.find { device ->
                device.vendorId == vendorId && device.productId == productId
            }
            
            if (usbDevice == null) {
                Log.e("USB", "Specific USB device not found: VID=$vendorId, PID=$productId")
                result.error("USB_ERROR", "Specific USB device not found", null)
                return
            }
            
            // Gọi lại connectToDevice với device đã được set
            connectToDevice(result)
            
        } catch (e: Exception) {
            Log.e("USB", "Error connecting to specific device", e)
            result.error("USB_ERROR", "Error connecting to specific device: ${e.message}", null)
        }
    }
    
    private fun sendCommand(command: String, result: MethodChannel.Result) {
        try {
            if (!checkConnectionState()) {
                result.error("USB_ERROR", "USB not properly connected", null)
                return
            }
            
            val bytes = command.toByteArray(Charsets.UTF_8)
            Log.d("USB", "Sending command: ${command.trim()}, bytes: ${bytes.size}")
            Log.d("USB", "Using write endpoint: address=${writeEndpoint!!.address}")
            
            // Thử bulk transfer với retries
            var retries = 3
            var sent = -1
            
            while (retries > 0 && sent < 0) {
                sent = usbConnection!!.bulkTransfer(writeEndpoint, bytes, bytes.size, 2000)
                Log.d("USB", "Bulk transfer attempt ${4 - retries}: result=$sent")
                
                if (sent < 0) {
                    retries--
                    if (retries > 0) {
                        Log.d("USB", "Retrying after 100ms...")
                        Thread.sleep(100)
                    }
                }
            }
            
            if (sent == bytes.size) {
                Log.d("USB", "Command sent successfully")
                result.success(true)
            } else {
                Log.e("USB", "Failed to send command after $retries retries, result: $sent")
                result.error("USB_ERROR", "Bulk transfer failed: $sent", null)
            }
        } catch (e: Exception) {
            Log.e("USB", "Error sending command", e)
            result.error("USB_ERROR", "Error sending command: ${e.message}", null)
        }
    }
    
    private fun checkConnectionState(): Boolean {
        return usbConnection != null && 
               usbInterface != null && 
               writeEndpoint != null &&
               usbDevice != null &&
               usbManager.hasPermission(usbDevice!!) // QUAN TRỌNG: Kiểm tra permission mỗi lần
    }
    
    private fun checkConnection(result: MethodChannel.Result) {
        try {
            val isConnected = checkConnectionState()
            Log.d("USB", "Connection check: $isConnected")
            result.success(isConnected)
        } catch (e: Exception) {
            Log.e("USB", "Error checking connection", e)
            result.error("USB_ERROR", "Error checking connection: ${e.message}", null)
        }
    }
    
    private fun disconnectDevice(result: MethodChannel.Result) {
        try {
            Log.d("USB", "Disconnecting USB device...")
            
            usbInterface?.let { 
                usbConnection?.releaseInterface(it)
                Log.d("USB", "Released USB interface")
            }
            
            usbConnection?.close()
            Log.d("USB", "Closed USB connection")
            
            // Reset all states
            resetConnection()
            // Note: Keep usbDevice for reconnection attempts
            
            Log.d("USB", "USB device disconnected successfully")
            result.success(true)
            
        } catch (e: Exception) {
            Log.e("USB", "Error disconnecting device", e)
            result.error("USB_ERROR", "Error disconnecting: ${e.message}", null)
        }
    }
    
    private fun getUSBDevices(result: MethodChannel.Result) {
        try {
            val devices = usbManager.deviceList.values.map { device ->
                val deviceConfig = getDeviceConfig(device.vendorId, device.productId)
                // QUAN TRỌNG: Kiểm tra permission trực tiếp cho mỗi device
                val hasPermission = usbManager.hasPermission(device)
                
                mapOf(
                    "deviceName" to device.deviceName,
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "deviceId" to device.deviceId,
                    "productName" to device.productName,
                    "hasPermission" to hasPermission, // Sử dụng giá trị thực tế
                    "isSupported" to (deviceConfig != null),
                    "deviceType" to (deviceConfig?.name ?: "Unknown")
                )
            }
            Log.d("USB", "Found ${devices.size} USB devices")
            result.success(devices)
        } catch (e: Exception) {
            Log.e("USB", "Error getting USB devices", e)
            result.error("USB_ERROR", "Error getting devices: ${e.message}", null)
        }
    }
    
    companion object {
        const val ACTION_USB_PERMISSION = "com.example.controller_sennor_heath_app.USB_PERMISSION"
    }
}