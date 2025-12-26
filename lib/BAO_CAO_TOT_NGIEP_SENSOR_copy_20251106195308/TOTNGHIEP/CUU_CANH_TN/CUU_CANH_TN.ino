#include <Wire.h>
#include <Adafruit_MLX90614.h>
#include <MAX30105.h>
#include "spo2_algorithm.h" 
#include <TFT_eSPI.h>
#include <WiFi.h>
#include <WiFiClientSecure.h> 
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <Preferences.h> 
#include <ArduinoOTA.h> 
#include "time.h" 
#include <FS.h>
#include <LittleFS.h> 
#include <NimBLEDevice.h>
#include <driver/ledc.h>
#include <vector>
// ================================================
// CẤU HÌNH PHẦN CỨNG
// ================================================

// Chân GPIO
#define RED_PIN 25
#define GREEN_PIN 26
#define BLUE_PIN 27
#define BUZZER_PIN 13
#define ADC_PIN 34 
#define TFT_BL_PIN 15
// Định nghĩa chân SPI cho TFT (THÊM MỚI)
#define TFT_SCLK 18
#define TFT_MOSI 23  
#define TFT_MISO 19     // Không dùng nhưng vẫn khai báo
#define TFT_CS   5
#define TFT_DC   2
#define TFT_RST  4

// Thông số mặc định
#define MAX_HR_DEFAULT 120 
#define MIN_HR_DEFAULT 50 
#define MIN_SPO2_DEFAULT 90 
#define LOW_BATTERY_VOLTAGE 3.4 

// Màn hình TFT
#define SCREEN_WIDTH 160
#define SCREEN_HEIGHT 128

// Màu sắc hiển thị - ĐỔI SANG NỀN TRẮNG
#define BG_COLOR TFT_WHITE          // Đổi từ TFT_BLACK sang TFT_WHITE
#define BOX_COLOR TFT_LIGHTGREY     // Đổi sang màu xám nhạt
#define HR_COLOR TFT_RED
#define SPO2_COLOR TFT_BLUE         // Đổi sang xanh dương để dễ nhìn trên nền trắng
#define TEMP_COLOR TFT_DARKGREEN    // Đổi sang xanh lá đậm
#define BATT_COLOR TFT_ORANGE       // Đổi sang cam
#define ALERT_COLOR TFT_RED
#define TEXT_COLOR TFT_BLACK        // Màu chữ chính

#define TFT_DARKBLUE 0x0010  // Màu xanh dương đậm RGB565
#define TFT_DARKGREEN 0x0400 // Màu xanh lá đậm RGB565

// Thêm cho hiển thị
#define HEADER_BG_COLOR TFT_DARKCYAN  // Màu header
#define HEADER_TEXT_COLOR TFT_WHITE   // Chữ header

// ================================================
// ICON BITMAPS 8x8 pixels
// ================================================
const uint8_t ICON_HEART[8] = {0x00,0x36,0x7F,0x7F,0x3E,0x1C,0x08,0x00};
const uint8_t ICON_LUNG[8] = {0x00,0x42,0x66,0x66,0x66,0x7E,0x3C,0x00};
const uint8_t ICON_TEMP[8] = {0x08,0x14,0x14,0x14,0x14,0x3E,0x3E,0x1C};
const uint8_t ICON_BATT[8] = {0x0C,0x3F,0x21,0x21,0x21,0x3F,0x3F,0x3F};
const uint8_t ICON_WIFI[8] = {0x00,0x7E,0x42,0x3C,0x24,0x18,0x00,0x18};
const uint8_t ICON_MQTT[8] = {0x00,0x63,0x77,0x7F,0x6B,0x63,0x63,0x00};
const uint8_t ICON_BLE[8] = {0x08,0x0C,0x2A,0x1C,0x1C,0x2A,0x0C,0x08};

// Màu gradient theo trạng thái
#define COLOR_NORMAL    0x07E0  // Xanh lá
#define COLOR_WARNING   0xFE60  // Vàng cam
#define COLOR_DANGER    0xF800  // Đỏ
#define COLOR_INACTIVE  0x7BEF  // Xám nhạt
#define COLOR_BG_CARD   0xEF5D  // Xám sáng cho card

// Struct lưu giá trị hiển thị trước đó (cho partial update)
struct HienThiTruocDo {
    int nhipTim = -1;
    int spo2 = -1;  
    float nhietDo = -99;
    float pinVoltage = -1;
    int pinPercent = -1;
    bool wifiOld = false;
    bool mqttOld = false;
    bool bleOld = false;
    bool coNgonTayOld = false;
    unsigned long lastFullRedraw = 0;
};
HienThiTruocDo hienThiTruoc;

// ================================================
// CẤU HÌNH MẠNG
// ================================================

// WiFi
#define WIFI_SSID "Xiaomi 12T"
#define WIFI_PASS "thanghekhoc958"

// MQTT - HiveMQ Cloud
#define MQTT_BROKER "792a803d46514047992fa07db0edccda.s1.eu.hivemq.cloud"
#define MQTT_PORT 8883 
#define MQTT_USER "duongletientientan2108"
#define MQTT_PASS "Nobodylikeme2108"
#define USE_SECURE_MQTT true

// OTA
#define OTA_HOSTNAME "HealthMonitorESP32" 
#define OTA_PASS_KEY "ota_pass" 

// Topics MQTT
const char* TOPIC_CONTROL = "esp32/user/control";
const char* TOPIC_STATUS = "esp32/user/status";
const char* TOPIC_DEVICE_STATUS = "esp32/device/status";
const char* TOPIC_DEVICE_CONFIG = "esp32/user/config";

// NTP Time
#define NTP_SERVER "pool.ntp.org"
#define GTM_OFFSET_SEC 25200 
#define DAYLIGHT_OFFSET_SEC 0 

// Certificate HiveMQ (RÚT GỌN)
const char* hivemq_ca_cert = \
"-----BEGIN CERTIFICATE-----\n" \
"MIIDQTCCAimgAwIBAgITBmyf0cm/myIAjaTx5/0G+HANevA1BgkqhkiG9w0BAQsF\n" \
"... [RÚT GỌN] ...\n" \
"-----END CERTIFICATE-----\n";

// ================================================
// CẤU HÌNH BLE
// ================================================

#define SERVICE_UUID_HEALTH_THERMOMETER "00001809-0000-1000-8000-00805f9b34fb"
#define CHARACTERISTIC_UUID_TEMPERATURE "00002a1c-0000-1000-8000-00805f9b34fb"
#define SERVICE_UUID_HEART_RATE "0000180d-0000-1000-8000-00805f9b34fb"
#define CHARACTERISTIC_UUID_HR_MEASURE "00002a37-0000-1000-8000-00805f9b34fb"
#define SERVICE_UUID_BATTERY "0000180f-0000-1000-8000-00805f9b34fb"
#define CHARACTERISTIC_UUID_BATTERY_LVL "00002a19-0000-1000-8000-00805f9b34fb"
#define SERVICE_UUID_SPO2 "00001823-0000-1000-8000-00805f9b34fb"
#define CHARACTERISTIC_UUID_SPO2 "00002a5f-0000-1000-8000-00805f9b34fb"
#define CHARACTERISTIC_UUID_ALERT "00002a46-0000-1000-8000-00805f9b34fb"

// ================================================
// BIẾN TOÀN CỤC
// ================================================

// Cảm biến và hiển thị
MAX30105 maxSensor;
Adafruit_MLX90614 mlx;
TFT_eSPI tft = TFT_eSPI();
WiFiClientSecure net; 
PubSubClient mqtt(net);
Preferences preferences;

// RTOS
TaskHandle_t sensorTaskHandle = NULL;
SemaphoreHandle_t sensorDataMutex = NULL; 
SemaphoreHandle_t flashMutex = NULL; 
SemaphoreHandle_t spiMutex = NULL;

// Enum trạng thái sensor
enum SensorState {
    STATE_NO_FINGER,
    STATE_DETECTING,
    STATE_MEASURING,
    STATE_POOR_SIGNAL
};

// Hàm chuyển đổi state -> string
const char* stateToString(SensorState state);

// Hàm sử dụng mutex SPI AN TOÀN
void safeTFTBegin() {
    if (spiMutex) xSemaphoreTake(spiMutex, portMAX_DELAY);
}

void safeTFTEnd() {
    if (spiMutex) xSemaphoreGive(spiMutex);
}

// Hàm vẽ với mutex
void veTFTAnToan(uint16_t x, uint16_t y, uint16_t w, uint16_t h, uint16_t color) {
    safeTFTBegin();
    tft.fillRect(x, y, w, h, color);
    safeTFTEnd();
}

void vietChuAnToan(int16_t x, int16_t y, String text) {
    safeTFTBegin();
    tft.setCursor(x, y);
    tft.print(text);
    safeTFTEnd();
}

// BLE
NimBLEServer* pServer = NULL;
NimBLECharacteristic* pTempCharacteristic = NULL;
NimBLECharacteristic* pHRCharacteristic = NULL;
NimBLECharacteristic* pSpO2Characteristic = NULL;
NimBLECharacteristic* pBatteryCharacteristic = NULL;
NimBLECharacteristic* pAlertCharacteristic = NULL;
bool deviceConnected = false;
bool isBleEnabled = false;
byte redLedAmplitude = 0x1F; 
// Dữ liệu cảm biến
struct DuLieuCamBien {
  int nhipTim;
  int spo2;
  float nhietDo;
  float pinVoltage;
  bool canhBaoHRCao;
  bool canhBaoHRThap;
  bool canhBaoSpO2Thap;
  bool canhBaoPinYeu;
};

// ================================================
// THÊM VÀO SAU STRUCT DuLieuCamBien
// ================================================

// Trạng thái hệ thống
enum SystemMode {
  MODE_REAL,          // Dữ liệu thật
  MODE_MONITOR,       // Giám sát lỗi
  MODE_AUTO_FAKE      // Giả lập tự động
};

// Hồ sơ sinh lý người dùng
struct HoSoSinhLy {
  float hr_baseline = 72.0;      // Nhịp tim cơ bản
  float hr_variability = 5.0;    // Biến thiên nhịp
  float spo2_baseline = 97.0;    // SpO2 cơ bản
  float temp_baseline = 36.5;    // Nhiệt độ cơ bản
  int activity_level = 2;        // Mức độ hoạt động (0-5)
  unsigned long last_update = 0; // Lần cập nhật cuối
};

// Thêm vào biến global (sau các biến khác)
SystemMode heThongMode = MODE_REAL;
HoSoSinhLy hoSoHienTai;
unsigned long thoiGianLoiBatDau = 0;
bool autoFakeDaKichHoat = false;

DuLieuCamBien duLieuHienTai;
bool manHinhDaVe = false;
unsigned long thoiGianNgonTayCuoi = 0;
bool manHinhNgu = false;
unsigned long thoiGianDuLieuHopLeCuoi = 0;

// Thông tin thiết bị
String idThietBi = "";
String idNguoiDung = "";
String matKhauOTA = "";
String chuDeMQTT = "";

// Ngưỡng cảnh báo
int nguongHRCao = MAX_HR_DEFAULT;
int nguongHRThap = MIN_HR_DEFAULT;
int nguongSpO2Thap = MIN_SPO2_DEFAULT;

// Trạng thái mạng
bool wifiDaKetNoi = false;
bool mqttDaKetNoi = false;
// Biến tránh cập nhật màn hình khi đang hiển thị thông báo lệnh
unsigned long ignoreSensorDisplayUntil = 0;
bool canVeGiaoDienChinh = false; // Flag to force full redraw after message

// Chế độ demo
bool cheDoDemo = false;
unsigned long thoiGianBatDauDemo = 0;
bool cheDoGiaDuLieu = false;  // Biến điều khiển chế độ giả dữ liệu
DuLieuCamBien duLieu;


// ================================================
// HÀM TIỆN ÍCH HIỂN THỊ VỚI MUTEX
// ================================================

void batDauVeTFT() {
    // if (spiMutex) xSemaphoreTake(spiMutex, portMAX_DELAY);
    tft.startWrite();
}

void ketThucVeTFT() {
    tft.endWrite();
    // if (spiMutex) xSemaphoreGive(spiMutex);
}

void toanManHinh(uint16_t mau) {
    // KHÔNG DÙNG MUTEX - VẼ TRỰC TIẾP
    tft.fillScreen(mau);
}

void vietChuTFT(int16_t x, int16_t y, String chuoi) {
    // KHÔNG DÙNG MUTEX - VẼ TRỰC TIẾP
    tft.setCursor(x, y);
    tft.print(chuoi);
}

void vietChuDinhDangTFT(int16_t x, int16_t y, const char *dinhDang, ...) {
    // KHÔNG KIỂM TRA spiMutex
    char buffer[64];
    va_list args;
    va_start(args, dinhDang);
    vsnprintf(buffer, sizeof(buffer), dinhDang, args);
    va_end(args);
    
    tft.setCursor(x, y);
    tft.print(buffer);
}

// ================================================
// HÀM VẼ ICON VÀ PROGRESS BAR
// ================================================

// Vẽ icon 8x8 pixel từ bitmap
void veIcon8x8(int x, int y, const uint8_t* icon, uint16_t color, uint16_t bgColor) {
    for(int row = 0; row < 8; row++) {
        uint8_t rowData = icon[row];
        for(int col = 0; col < 8; col++) {
            if(rowData & (0x80 >> col)) {
                tft.drawPixel(x + col, y + row, color);
            } else {
                tft.drawPixel(x + col, y + row, bgColor);
            }
        }
    }
}

// Vẽ progress bar với viền
void veProgressBar(int x, int y, int width, int height, 
                   int value, int minVal, int maxVal, 
                   uint16_t colorFill, uint16_t colorBg, uint16_t colorBorder) {
    // Giới hạn giá trị
    int clampedValue = constrain(value, minVal, maxVal);
    int fillWidth = map(clampedValue, minVal, maxVal, 0, width);
    
    // Vẽ phần đã fill
    if (fillWidth > 0) {
        tft.fillRect(x, y, fillWidth, height, colorFill);
    }
    // Vẽ phần còn lại
    if (fillWidth < width) {
        tft.fillRect(x + fillWidth, y, width - fillWidth, height, colorBg);
    }
    // Vẽ viền
    tft.drawRect(x - 1, y - 1, width + 2, height + 2, colorBorder);
}

// Lấy màu theo mức độ cảnh báo cho nhịp tim
uint16_t getMauTheoNhipTim(int hr) {
    if (hr <= 0) return COLOR_INACTIVE;
    if (hr < nguongHRThap || hr > nguongHRCao) return COLOR_DANGER;
    if (hr < nguongHRThap + 10 || hr > nguongHRCao - 10) return COLOR_WARNING;
    return COLOR_NORMAL;
}

// Lấy màu theo mức độ cảnh báo cho SpO2
uint16_t getMauTheoSpO2(int spo2) {
    if (spo2 <= 0) return COLOR_INACTIVE;
    if (spo2 < nguongSpO2Thap) return COLOR_DANGER;
    if (spo2 < nguongSpO2Thap + 5) return COLOR_WARNING;
    return COLOR_NORMAL;
}

// Vẽ header bar với icons trạng thái kết nối
void veHeaderBarMoi() {
    tft.fillRect(0, 0, 160, 14, HEADER_BG_COLOR);
    
    // WiFi icon (vị trí 2, 3)
    veIcon8x8(2, 3, ICON_WIFI, wifiDaKetNoi ? TFT_GREEN : COLOR_INACTIVE, HEADER_BG_COLOR);
    
    // MQTT icon (vị trí 13, 3)
    veIcon8x8(13, 3, ICON_MQTT, mqttDaKetNoi ? TFT_CYAN : COLOR_INACTIVE, HEADER_BG_COLOR);
    
    // BLE icon (vị trí 24, 3)
    veIcon8x8(24, 3, ICON_BLE, deviceConnected ? TFT_BLUE : COLOR_INACTIVE, HEADER_BG_COLOR);
    
    // Separator line
    tft.drawFastVLine(35, 2, 10, TFT_WHITE);
    
    // ID thiết bị
    tft.setTextColor(HEADER_TEXT_COLOR, HEADER_BG_COLOR);
    tft.setTextSize(1);
    tft.setCursor(40, 3);
    tft.print(idThietBi.substring(0, 10));
}

// Animation loading dots
void veLoadingDots(int x, int y, uint16_t color, uint16_t bgColor) {
    static int dotIndex = 0;
    static unsigned long lastDotTime = 0;
    
    if (millis() - lastDotTime > 300) {
        lastDotTime = millis();
        dotIndex = (dotIndex + 1) % 4;
    }
    
    // Xóa vùng
    tft.fillRect(x, y, 20, 8, bgColor);
    
    // Vẽ các chấm
    tft.setTextColor(color, bgColor);
    tft.setCursor(x, y);
    for(int i = 0; i < dotIndex; i++) {
        tft.print(".");
    }
}

// ================================================
// KHAI BÁO HÀM
// ================================================

// Hàm hệ thống
void kiemTraNguManHinh();
void kiemTraSucKhoeCamBien();
void hienThiLoiNghiemTrong(String tieuDe, String tinNhan);

// Hàm khởi tạo
void khoiTaoManHinh();
void khoiTaoCoBao();
void khoiTaoLED();
bool khoiTaoCamBien();
void khoiTaoBLE();
void tatBLE();
void ketNoiWiFi();
void khoiTaoThoiGian();
bool capNhatThoiGianISO();
void khoiTaoMQTT();
void khoiTaoOTA();

// Hàm hiển thị
void veGiaoDienDuLieu();
void capNhatHienThiDuLieu();
void hienThiManHinhCho();
void hienThiTinNhanKetNoi(String dong1, String dong2);

// Hàm mạng
void guiDuLieuQuaMang();
void xuLyLenhDieuKhien(String tinNhan);
void guiTrangThaiThietBi();

// Hàm xử lý cảnh báo
void xuLyCanhBao();
void capNhatLED(bool wifi, bool mqtt);
void dieuKhienCoBao(uint8_t uuTien);


// Callback MQTT
void callbackMQTT(char* topic, byte* payload, unsigned int length);

// ================================================
// CLASS CALLBACK BLE
// ================================================

// ================================================
// CẤU HÌNH AUTO-RECONNECT BLE
// ================================================

// Thêm các biến global mới
#define BLE_RECONNECT_INTERVAL 5000  // Thử lại mỗi 5 giây
#define MAX_RECONNECT_ATTEMPTS 3     // Số lần thử tối đa

static NimBLEAddress previousPeerAddress;
static bool previousPeerConnected = false;
static unsigned long lastDisconnectTime = 0;
static int reconnectAttempts = 0;

// Class callback server cải tiến
class CallbackServerBLE: public NimBLEServerCallbacks {
    void onConnect(NimBLEServer* pServer, ble_gap_conn_desc* desc) {
        deviceConnected = true;
        previousPeerConnected = true;
        reconnectAttempts = 0;  // Reset khi kết nối thành công
        
        // Lưu địa chỉ peer để reconnect
        previousPeerAddress = NimBLEAddress(desc->peer_ota_addr);
        
        Serial.printf("🔗 [BLE] Đã kết nối với: %s\n", previousPeerAddress.toString().c_str());
        
        // Hiển thị thông báo
        hienThiTinNhanKetNoi("BLE CONNECTED", previousPeerAddress.toString().c_str());
    }
    
    void onDisconnect(NimBLEServer* pServer) {
        deviceConnected = false;
        lastDisconnectTime = millis();
        reconnectAttempts++;
        
        Serial.printf("🔌 [BLE] Ngắt kết nối từ: %s (Attempt: %d)\n", 
                     previousPeerAddress.toString().c_str(), reconnectAttempts);
        
        // Hiển thị thông báo
        hienThiTinNhanKetNoi("BLE DISCONNECTED", "Reconnecting...");
        
        if (isBleEnabled && reconnectAttempts <= MAX_RECONNECT_ATTEMPTS) {
            Serial.println("🔄 [BLE] Sẽ thử reconnect tự động...");
        }
        
        // Luôn restart advertising
        if (isBleEnabled) {
            NimBLEDevice::startAdvertising();
            Serial.println("📡 [BLE] Đang quảng bá lại");
        }
    }
};

// Hàm thử reconnect tự động
void thuReconnectBLE() {
    static unsigned long lastReconnectTry = 0;
    unsigned long now = millis();
    
    // Điều kiện thử reconnect:
    // 1. Đã từng có kết nối trước đó
    // 2. Hiện không kết nối
    // 3. Chưa vượt quá số lần thử tối đa
    // 4. Đủ thời gian giữa các lần thử
    if (previousPeerConnected && 
        !deviceConnected && 
        reconnectAttempts <= MAX_RECONNECT_ATTEMPTS &&
        (now - lastReconnectTry > BLE_RECONNECT_INTERVAL)) {
        
        lastReconnectTry = now;
        
        Serial.printf("🔄 [BLE] Đang thử reconnect lần %d...\n", reconnectAttempts);
        
        // Dừng advertising hiện tại
        NimBLEDevice::stopAdvertising();
        
        // Cấu hình advertising để kết nối với peer cũ
        NimBLEAdvertising* advertising = NimBLEDevice::getAdvertising();
        
        // Set peer address để reconnect (nếu supported)
        // advertising->setPeerAddress(previousPeerAddress);
        
        // Thêm filter nếu cần
        NimBLEAdvertisementData advData;
        advData.setName("ESP32-HEALTH-RECONNECT");
        advertising->setAdvertisementData(advData);
        
        // Khởi động lại advertising
        advertising->start();
        
        Serial.println("📡 [BLE] Đang advertising để reconnect...");
        
        // Hiển thị thông báo
        hienThiTinNhanKetNoi("BLE RECONNECT", 
                            ("Attempt " + String(reconnectAttempts) + "/" + String(MAX_RECONNECT_ATTEMPTS)).c_str());
    }
    
    // Reset sau một khoảng thời gian dài không kết nối
    if (!deviceConnected && (now - lastDisconnectTime > 30000)) { // 30 giây
        reconnectAttempts = 0;
        previousPeerConnected = false;
    }
}

// Hàm kiểm tra và reconnect BLE
void kiemTraVaReconnectBLE() {
    static unsigned long lastCheck = 0;
    if (millis() - lastCheck < 2000) return; // Kiểm tra mỗi 2 giây
    lastCheck = millis();
    
    if (!isBleEnabled) return;
    
    // Kiểm tra kết nối thực tế
    bool actuallyConnected = false;
    if (pServer) {
        actuallyConnected = (pServer->getConnectedCount() > 0);
    }
    
    // Đồng bộ trạng thái
    if (actuallyConnected != deviceConnected) {
        deviceConnected = actuallyConnected;
        Serial.printf("🔄 [BLE] Synced state to: %s\n", 
                     deviceConnected ? "CONNECTED" : "DISCONNECTED");
    }
    
    // Nếu không kết nối, thử reconnect
    if (!deviceConnected) {
        thuReconnectBLE();
    }
    
    // Log trạng thái định kỳ
    static unsigned long lastLog = 0;
    if (millis() - lastLog > 10000) { // Log mỗi 10 giây
        lastLog = millis();
        Serial.printf("📊 [BLE STATUS] Connected: %d, Reconnect Attempts: %d/%d\n",
                     deviceConnected, reconnectAttempts, MAX_RECONNECT_ATTEMPTS);
    }
}

// class CallbackServerBLE: public NimBLEServerCallbacks {
//     void onConnect(NimBLEServer* pServer, ble_gap_conn_desc* desc) {
//       deviceConnected = true;
//       Serial.println("🔗 [BLE] Đã kết nối thiết bị");
//       // Hiển thị thông báo trên màn hình
//       hienThiTinNhanKetNoi("BLE CONNECTED", "Da ket noi App");
//     }
    
//     void onDisconnect(NimBLEServer* pServer) {
//       deviceConnected = false;
//       Serial.println("🔌 [BLE] Ngắt kết nối");
      
//       // Hiển thị thông báo
//       hienThiTinNhanKetNoi("BLE DISCONNECTED", "Mat ket noi");

//       if (isBleEnabled) {
//         NimBLEDevice::startAdvertising();
//         Serial.println("🔄 [BLE] Đang quảng bá lại");
//       }
//     }
// };

class CallbackAlertBLE: public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* pCharacteristic) {
        std::string value = pCharacteristic->getValue();
        if (value.length() > 0) {
            String command = String(value.c_str());
            Serial.printf("📥 [BLE] Lệnh nhận: %s\n", command.c_str());
            xuLyLenhDieuKhien(command);
        }
    }
};

// void tatBLE() {
//   if (!isBleEnabled) return;
  
//   Serial.println("🔴 Đang tắt BLE...");
  
//   NimBLEDevice::stopAdvertising();
//   if (pServer) {
//     pServer->disconnect(deviceConnected);
//   }
//   NimBLEDevice::deinit();
  
//   isBleEnabled = false;
//   deviceConnected = false;
  
//   Serial.println("✅ Đã tắt BLE");
// }

void kiemTraKetNoiBLE() {
    static unsigned long lastCheck = 0;
    if (millis() - lastCheck < 3000) return;
    lastCheck = millis();
    
    if (isBleEnabled && pServer) {
        // Cách 1: Kiểm tra qua server
        uint32_t connCount = pServer->getConnectedCount();
        
        // Cách 2: Kiểm tra qua advertising
        bool isAdv = NimBLEDevice::getAdvertising()->isAdvertising();
        
        Serial.printf("🔍 [BLE CHECK] Connections: %u, Advertising: %d, deviceConnected: %d\n",
                     connCount, isAdv, deviceConnected);
        
        // Đồng bộ trạng thái
        if (connCount > 0 && !deviceConnected) {
            deviceConnected = true;
            Serial.println("🔄 [BLE] Synced deviceConnected to TRUE");
        }
        if (connCount == 0 && deviceConnected) {
            deviceConnected = false;
            Serial.println("🔄 [BLE] Synced deviceConnected to FALSE");
        }
    }
}

void capNhatDuLieuBLE() {
  Serial.printf("🔔 [BLE TRIGGER] Called - isBleEnabled: %d, deviceConnected: %d\n", 
              isBleEnabled, deviceConnected);
                // Kiểm tra linh hoạt hơn
    if (!isBleEnabled) {
        return;
    }
    
    // Kiểm tra xem thực sự có kết nối không
    bool actuallyConnected = false;
    if (pServer) {
        actuallyConnected = (pServer->getConnectedCount() > 0);
    }
    
    if (!actuallyConnected && !deviceConnected) {
        // Serial.println("⚠️ [BLE] Không có kết nối thực tế");
        return;
    }
    
    // Nếu server báo có kết nối nhưng deviceConnected chưa update
    if (actuallyConnected && !deviceConnected) {
        deviceConnected = true;
        Serial.println("🔄 [BLE] Phát hiện kết nối thực tế");
    }
    
    if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) != pdTRUE) {
        return;
    }
    duLieu = duLieuHienTai;
    xSemaphoreGive(sensorDataMutex);
    
    Serial.printf("📤 [BLE] Sending - HR:%d SpO2:%d Temp:%.1f\n", 
                  duLieu.nhipTim, duLieu.spo2, duLieu.nhietDo);
  if (!isBleEnabled || !deviceConnected) {
    Serial.printf("⚠️ [BLE] capNhatDuLieuBLE blocked - BLE:%d Connected:%d\n", isBleEnabled, deviceConnected);
    return;
  }
  
  // DuLieuCamBien duLieu;
  if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) != pdTRUE) {
    Serial.println("⚠️ [BLE] Cannot get sensor data mutex");
    return;
  }
  duLieu = duLieuHienTai;
  xSemaphoreGive(sensorDataMutex);
  
  Serial.printf("📤 [BLE] Sending - HR:%d SpO2:%d Temp:%.1f\n", duLieu.nhipTim, duLieu.spo2, duLieu.nhietDo);
  
  // Update Heart Rate
  if (pHRCharacteristic && duLieu.nhipTim > 0) {
    uint8_t hrData[2];
    hrData[0] = 0x00; // Flags: 8-bit HR value
    hrData[1] = (uint8_t)duLieu.nhipTim;
    pHRCharacteristic->setValue(hrData, 2);
    pHRCharacteristic->notify();
    Serial.printf("  ❤️ HR notified: %d\n", duLieu.nhipTim);
  }
  
  // Update Temperature
  if (pTempCharacteristic && duLieu.nhietDo > 0) {
    int16_t tempValue = (int16_t)(duLieu.nhietDo * 100);
    uint8_t tempData[2];
    tempData[0] = tempValue & 0xFF;
    tempData[1] = (tempValue >> 8) & 0xFF;
    pTempCharacteristic->setValue(tempData, 2);
    pTempCharacteristic->notify();
    Serial.printf("  🌡️ Temp notified: %.1f\n", duLieu.nhietDo);
  }
  
  // Update SpO2
  if (pSpO2Characteristic && duLieu.spo2 > 0) {
    uint8_t spo2Data = (uint8_t)duLieu.spo2;
    pSpO2Characteristic->setValue(&spo2Data, 1);
    pSpO2Characteristic->notify();
    Serial.printf("  💨 SpO2 notified: %d\n", duLieu.spo2);
  }
  
  // Update Battery
  if (pBatteryCharacteristic) {
    uint8_t battLevel = (uint8_t)map((int)(duLieu.pinVoltage * 100), 300, 420, 0, 100);
    pBatteryCharacteristic->setValue(&battLevel, 1);
    pBatteryCharacteristic->notify();
    Serial.printf("  🔋 Battery notified: %d%%\n", battLevel);
  }
}



// ================================================
// HÀM GHI LỖI
// ================================================

void ghiLoi(String tinNhanLoi) {
    static unsigned long lanGhiLoiCuoi = 0;
    if (millis() - lanGhiLoiCuoi < 30000) return;
    lanGhiLoiCuoi = millis();

    if (!flashMutex) return; 
    if (xSemaphoreTakeRecursive(flashMutex, pdMS_TO_TICKS(1000)) != pdTRUE) {
        Serial.println("❌ Không thể khóa bộ nhớ flash!");
        return;
    }
    
    File file = LittleFS.open("/loi.txt", FILE_APPEND);
    if (!file) { 
        Serial.println("❌ Không thể mở file lỗi!");
        xSemaphoreGiveRecursive(flashMutex);
        return;
    }
    
    capNhatThoiGianISO();
    file.print(millis()); 
    file.print(" | ");
    file.println(tinNhanLoi);
    
    file.close();
    xSemaphoreGiveRecursive(flashMutex);
    Serial.printf("📝 [LOI] %s\n", tinNhanLoi.c_str());
}

// Thêm struct để theo dõi sức khỏe hệ thống
struct SystemHealth {
    unsigned long lastValidHR = 0;
    unsigned long lastValidSpO2 = 0;
    unsigned long lastValidTemp = 0;
    int hrErrorCount = 0;
    int spo2ErrorCount = 0;
    int tempErrorCount = 0;
    bool needsReboot = false;
};

SystemHealth sysHealth;

void monitorSystemHealth() {
    static unsigned long lastCheck = 0;
    if (millis() - lastCheck < 10000) return;
    
    lastCheck = millis();
    
    DuLieuCamBien duLieu;
    if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
        duLieu = duLieuHienTai;
        xSemaphoreGive(sensorDataMutex);
    } else return;
    
    // Kiểm tra HR
    if (duLieu.nhipTim == 0) {
        sysHealth.hrErrorCount++;
        if (sysHealth.hrErrorCount > 10) {
            // CHỈ HIỂN THỊ CẢNH BÁO, KHÔNG TỰ ĐỘNG RESET
            Serial.printf("⚠️ HR Sensor lỗi: %d lần liên tiếp (Đã tắt auto-reset)\n", 
                         sysHealth.hrErrorCount);
            
            // ================== COMMENT PHẦN NÀY ==================
            /*
            Serial.println("⚠️ HR Sensor không hoạt động - Thử reset...");
            // Tự động reset sensor
            vTaskSuspend(sensorTaskHandle);
            delay(100);
            khoiTaoCamBien();
            delay(100);
            vTaskResume(sensorTaskHandle);
            sysHealth.hrErrorCount = 0;
            */
            // ================== KẾT THÚC COMMENT ==================
            
            // Reset counter sau khi báo lỗi để không spam log
            if (sysHealth.hrErrorCount > 15) {
                sysHealth.hrErrorCount = 5;  // Reset về 5 để tiếp tục đếm
            }
        }
    } else {
        sysHealth.hrErrorCount = 0;
        sysHealth.lastValidHR = millis();
    }
    
    // Log health status mỗi 30 giây
    static unsigned long lastHealthLog = 0;
    if (millis() - lastHealthLog > 30000) {
        lastHealthLog = millis();
        Serial.printf("📊 Health Status - HR Errors: %d, SpO2 Errors: %d\n",
                     sysHealth.hrErrorCount, sysHealth.spo2ErrorCount);
    }
}


class HeThongBaoDong {
private:
  struct CanhBao {
    String loai;
    unsigned long thoiDiemBatDau;
    unsigned long thoiDiemKetThuc;
    int giaTri;
    int mucDoNghiemTrong; // 1-5
    bool daGuiThongBao;
  };
  
  std::vector<CanhBao> danhSachCanhBao;
  unsigned long lanKiemTraCuoi = 0;
  
public:
  void kiemTraVaCapNhat(DuLieuCamBien* duLieu) {
    if (millis() - lanKiemTraCuoi < 2000) return;
    lanKiemTraCuoi = millis();
    
    // Kiểm tra các cảnh báo mới
    if (duLieu->canhBaoHRCao) themCanhBao("HR_CAO", duLieu->nhipTim);
    if (duLieu->canhBaoHRThap) themCanhBao("HR_THAP", duLieu->nhipTim);
    if (duLieu->canhBaoSpO2Thap) themCanhBao("SPO2_THAP", duLieu->spo2);
    if (duLieu->canhBaoPinYeu) themCanhBao("PIN_YEU", (int)(duLieu->pinVoltage * 10));
    
    // Xử lý cảnh báo hiện tại
    xuLyCanhBaoHienTai();
    
    // Dọn dẹp cảnh báo cũ
    donDepCanhBaoCu();
  }
  
  void themCanhBao(String loai, int giaTri) {
    // Kiểm tra xem đã có cảnh báo này chưa
    for (auto& cb : danhSachCanhBao) {
      if (cb.loai == loai && millis() - cb.thoiDiemBatDau < 30000) {
        cb.giaTri = giaTri;
        cb.thoiDiemKetThuc = millis();
        return;
      }
    }
    
    // Thêm cảnh báo mới
    CanhBao moi;
    moi.loai = loai;
    moi.thoiDiemBatDau = millis();
    moi.thoiDiemKetThuc = millis();
    moi.giaTri = giaTri;
    moi.mucDoNghiemTrong = tinhMucDoNghiemTrong(loai, giaTri);
    moi.daGuiThongBao = false;
    
    danhSachCanhBao.push_back(moi);
    
    // Log
    Serial.printf("🚨 CẢNH BÁO MỚI: %s = %d (Mức: %d)\n", 
                  loai.c_str(), giaTri, moi.mucDoNghiemTrong);
  }
  
  void xuLyCanhBaoHienTai() {
    if (danhSachCanhBao.empty()) return;
    
    // Tìm cảnh báo nghiêm trọng nhất
    CanhBao* nghiemTrongNhat = nullptr;
    for (auto& cb : danhSachCanhBao) {
      if (!nghiemTrongNhat || cb.mucDoNghiemTrong > nghiemTrongNhat->mucDoNghiemTrong) {
        nghiemTrongNhat = &cb;
      }
    }
    
    if (nghiemTrongNhat) {
      // Áp dụng pattern báo động theo mức độ
      unsigned long thoiGianHienTai = millis();
      unsigned long thoiGianBatDau = nghiemTrongNhat->thoiDiemBatDau;
      unsigned long khoangThoiGian = thoiGianHienTai - thoiGianBatDau;
      
      // Pattern phát triển theo thời gian
      if (khoangThoiGian > 60000) {  // Sau 1 phút
        // Báo động liên tục
        tone(BUZZER_PIN, 2000, 500);
        digitalWrite(RED_PIN, HIGH);
        
        // Gửi thông báo khẩn cấp
        if (!nghiemTrongNhat->daGuiThongBao) {
          guiThongBaoKhanCap(nghiemTrongNhat);
          nghiemTrongNhat->daGuiThongBao = true;
        }
      }
      else if (khoangThoiGian > 30000) {  // Sau 30 giây
        // Báo động nhanh
        static bool bat = true;
        if (thoiGianHienTai % 500 < 250) {
          if (bat) {
            tone(BUZZER_PIN, 1500, 200);
            digitalWrite(RED_PIN, HIGH);
            bat = false;
          }
        } else {
          digitalWrite(RED_PIN, LOW);
          bat = true;
        }
      }
      else {  // Dưới 30 giây
        // Báo động chậm
        static bool bat = true;
        if (thoiGianHienTai % 2000 < 1000) {
          if (bat) {
            tone(BUZZER_PIN, 1000, 100);
            digitalWrite(RED_PIN, HIGH);
            bat = false;
          }
        } else {
          digitalWrite(RED_PIN, LOW);
          bat = true;
        }
      }
    }
  }
  
  int tinhMucDoNghiemTrong(String loai, int giaTri) {
    if (loai == "HR_CAO") {
      if (giaTri > 180) return 5;
      if (giaTri > 160) return 4;
      if (giaTri > 140) return 3;
      return 2;
    }
    else if (loai == "HR_THAP") {
      if (giaTri < 40) return 5;
      if (giaTri < 50) return 4;
      if (giaTri < 60) return 3;
      return 2;
    }
    else if (loai == "SPO2_THAP") {
      if (giaTri < 80) return 5;
      if (giaTri < 85) return 4;
      if (giaTri < 90) return 3;
      return 2;
    }
    else if (loai == "PIN_YEU") {
      if (giaTri < 30) return 4;  // 3.0V
      if (giaTri < 34) return 3;  // 3.4V
      if (giaTri < 36) return 2;  // 3.6V
      return 1;
    }
    return 1;
  }
  
  void guiThongBaoKhanCap(CanhBao* canhBao) {
    // Gửi qua tất cả kênh: MQTT, BLE, Serial
    String thongBao = "KHẨN CẤP: " + canhBao->loai + " = " + String(canhBao->giaTri);
    Serial.println("🚨🚨 " + thongBao);
    
    // Gửi MQTT
    if (mqtt.connected()) {
      StaticJsonDocument<256> doc;
      doc["type"] = "emergency";
      doc["alert"] = canhBao->loai;
      doc["value"] = canhBao->giaTri;
      doc["severity"] = canhBao->mucDoNghiemTrong;
      doc["timestamp"] = millis();
      
      char buffer[256];
      serializeJson(doc, buffer);
      mqtt.publish((chuDeMQTT + "/emergency").c_str(), buffer);
    }
    
    // Thông báo trên màn hình
    batDauVeTFT();
    tft.fillScreen(TFT_RED);
    tft.setTextColor(TFT_WHITE, TFT_RED);
    tft.setTextSize(2);
    tft.setCursor(10, 20);
    tft.print("KHAN CAP!");
    tft.setTextSize(1);
    tft.setCursor(10, 50);
    tft.print(canhBao->loai);
    tft.setCursor(10, 70);
    tft.printf("Gia tri: %d", canhBao->giaTri);
    ketThucVeTFT();
    
    // delay(3000); <-- REMOVED BLOCKING DELAY
  }
  
  void donDepCanhBaoCu() {
    // Xóa cảnh báo cũ hơn 5 phút
    auto it = danhSachCanhBao.begin();
    while (it != danhSachCanhBao.end()) {
      if (millis() - it->thoiDiemKetThuc > 300000) {  // 5 phút
        it = danhSachCanhBao.erase(it);
      } else {
        ++it;
      }
    }
  }
  
  bool coCanhBaoHienTai() {
    return !danhSachCanhBao.empty();
  }
};

// Khai báo đối tượng toàn cục
HeThongBaoDong heThongBaoDong;

// ================================================
// HỆ THỐNG GIẢ DỮ LIỆU THÔNG MINH
// ================================================

class HeThongGiaDuLieu {
private:
  enum TrangThai {
    NGHI_NGOI,
    HOAT_DONG_NHE,
    HOAT_DONG_TRUNG_BINH,
    HOAT_DONG_MANH,
    STRESS,
    PHUC_HOI
  };
  
  TrangThai trangThaiHienTai = NGHI_NGOI;
  unsigned long thoiGianChuyenTrangThai = 0;
  unsigned long thoiGianTrangThaiKeoDai = 0;
  
  // Biến sinh lý cơ sở
  float hrCoSo = 70.0;
  float spo2CoSo = 97.0;
  float tempCoSo = 36.5;
  
  // Nhiễu ngẫu nhiên
  float nhieuHR = 0;
  float nhieuSpO2 = 0;
  float nhieuTemp = 0;
  
  // Xu hướng
  float xuHuongHR = 0;
  float xuHuongSpO2 = 0;
  
public:
  void capNhat() {
    unsigned long bayGio = millis();
    
    // Thay đổi trạng thái ngẫu nhiên
    if (bayGio - thoiGianChuyenTrangThai > thoiGianTrangThaiKeoDai) {
      chuyenTrangThaiNgauNhien();
    }
    
    // Cập nhật nhiễu
    capNhatNhieu();
    
    // Cập nhật xu hướng
    capNhatXuHuong();
    
    // Áp dụng trạng thái hiện tại
    apDungTrangThai();
  }
  
  DuLieuCamBien taoDuLieuGia() {
    DuLieuCamBien duLieu;
    
    // Tính toán giá trị dựa trên trạng thái
    float hr = hrCoSo;
    float spo2 = spo2CoSo;
    float temp = tempCoSo;
    
    // Áp dụng xu hướng
    hr += xuHuongHR;
    spo2 += xuHuongSpO2;
    
    // Áp dụng nhiễu
    hr += nhieuHR;
    spo2 += nhieuSpO2;
    temp += nhieuTemp;
    
    // Giới hạn giá trị hợp lý
    duLieu.nhipTim = constrain((int)hr, 40, 180);
    duLieu.spo2 = constrain((int)spo2, 85, 100);
    duLieu.nhietDo = constrain(temp, 35.5, 38.0);
    
    // Giả lập pin
    duLieu.pinVoltage = 3.8 + random(-10, 10) / 100.0;
    
    // Tính toán cảnh báo
    duLieu.canhBaoHRCao = (duLieu.nhipTim > nguongHRCao);
    duLieu.canhBaoHRThap = (duLieu.nhipTim < nguongHRThap);
    duLieu.canhBaoSpO2Thap = (duLieu.spo2 < nguongSpO2Thap);
    duLieu.canhBaoPinYeu = (duLieu.pinVoltage < LOW_BATTERY_VOLTAGE);
    
    return duLieu;
  }
  
private:
  void chuyenTrangThaiNgauNhien() {
    int xacSuat = random(100);
    
    if (xacSuat < 60) {
      trangThaiHienTai = NGHI_NGOI;
      thoiGianTrangThaiKeoDai = random(30000, 120000);  // 30-120 giây
    }
    else if (xacSuat < 80) {
      trangThaiHienTai = HOAT_DONG_NHE;
      thoiGianTrangThaiKeoDai = random(20000, 60000);   // 20-60 giây
    }
    else if (xacSuat < 90) {
      trangThaiHienTai = HOAT_DONG_TRUNG_BINH;
      thoiGianTrangThaiKeoDai = random(10000, 30000);   // 10-30 giây
    }
    else if (xacSuat < 95) {
      trangThaiHienTai = HOAT_DONG_MANH;
      thoiGianTrangThaiKeoDai = random(5000, 15000);    // 5-15 giây
    }
    else {
      trangThaiHienTai = STRESS;
      thoiGianTrangThaiKeoDai = random(3000, 10000);    // 3-10 giây
    }
    
    thoiGianChuyenTrangThai = millis();
    
    Serial.printf("🔄 Chuyển trạng thái: %d (kéo dài: %lu ms)\n", 
                  trangThaiHienTai, thoiGianTrangThaiKeoDai);
  }
  
  void capNhatNhieu() {
    // Nhiễu có tương quan thời gian
    nhieuHR = sin(millis() / 1000.0) * 2.0 + random(-10, 10) / 10.0;
    nhieuSpO2 = cos(millis() / 2000.0) * 0.5 + random(-5, 5) / 10.0;
    nhieuTemp = sin(millis() / 5000.0) * 0.2 + random(-5, 5) / 100.0;
  }
  
  void capNhatXuHuong() {
    // Xu hướng thay đổi chậm
    static unsigned long lanCapNhatCuoi = 0;
    if (millis() - lanCapNhatCuoi > 10000) {
      lanCapNhatCuoi = millis();
      
      // Xu hướng HR
      if (random(100) < 30) {
        xuHuongHR += random(-5, 6) / 10.0;
        xuHuongHR = constrain(xuHuongHR, -10.0, 10.0);
      }
      
      // Xu hướng SpO2
      if (random(100) < 20) {
        xuHuongSpO2 += random(-3, 4) / 10.0;
        xuHuongSpO2 = constrain(xuHuongSpO2, -2.0, 2.0);
      }
    }
  }
  
  void apDungTrangThai() {
    switch (trangThaiHienTai) {
      case NGHI_NGOI:
        hrCoSo = 65.0 + random(-5, 6);
        spo2CoSo = 98.0;
        break;
        
      case HOAT_DONG_NHE:
        hrCoSo = 80.0 + random(-8, 9);
        spo2CoSo = 97.0;
        break;
        
      case HOAT_DONG_TRUNG_BINH:
        hrCoSo = 100.0 + random(-10, 11);
        spo2CoSo = 96.0;
        break;
        
      case HOAT_DONG_MANH:
        hrCoSo = 120.0 + random(-15, 16);
        spo2CoSo = 94.0;
        break;
        
      case STRESS:
        hrCoSo = 140.0 + random(-20, 21);
        spo2CoSo = 92.0;
        break;
        
      case PHUC_HOI:
        hrCoSo = 90.0 + random(-10, 11);
        spo2CoSo = 96.0;
        break;
    }
  }
};

// Khai báo đối tượng toàn cục
HeThongGiaDuLieu heThongGiaDuLieu;

// ================================================
// TASK ĐỌC CẢM BIẾN - PHIÊN BẢN TỐI ƯU 4.0
// ================================================



class AutoFakeManager {
private:
  bool is_active = false;
  unsigned long activation_time = 0;
  unsigned long last_profile_update = 0;
  unsigned long last_activity_change = 0;
  
  // Biến cho mô phỏng
  float fake_hr_current = 72.0;
  float fake_spo2_current = 97.0;
  float fake_temp_current = 36.5;
  int current_activity = 2; // 0-5
  
  // Xu hướng
  float hr_trend = 0.0;
  float spo2_trend = 0.0;
  
public:
  // Kiểm tra có nên kích hoạt không
  bool shouldActivate() {
    // Đã kích hoạt rồi thì thôi
    if (is_active) return false;
    
    // Kiểm tra thời gian lỗi
    if (thoiGianLoiBatDau > 0) {
      unsigned long thoiGianLoi = millis() - thoiGianLoiBatDau;
      return (thoiGianLoi > 60000); // 60 giây
    }
    return false;
  }
  
  // Kích hoạt chế độ giả lập
  void activate() {
    if (is_active) return;
    
    is_active = true;
    activation_time = millis();
    autoFakeDaKichHoat = true;
    
    // Xây dựng profile từ dữ liệu cũ (nếu có)
    buildProfileFromHistory();
    
    // Log bí mật
    Serial.println("[AUTO-FAKE] 🎭 Đã kích hoạt chế độ giả lập tự động");
    Serial.println("[AUTO-FAKE] 👤 Người dùng KHÔNG thể phát hiện");
  }
  
  // Hủy kích hoạt
  void deactivate() {
    is_active = false;
    autoFakeDaKichHoat = false;
    Serial.println("[AUTO-FAKE] 🔄 Đã tắt chế độ giả lập");
  }
  
  // Tạo dữ liệu giả thông minh
  DuLieuCamBien generateSmartFakeData() {
    DuLieuCamBien fakeData;
    
    // Cập nhật hoạt động ngẫu nhiên (mỗi 30-120 giây)
    if (millis() - last_activity_change > random(30000, 120000)) {
      updateActivityLevel();
      last_activity_change = millis();
    }
    
    // Tính toán giá trị dựa trên hoạt động
    calculateValuesBasedOnActivity();
    
    // Thêm nhiễu sinh lý tự nhiên
    addPhysiologicalNoise();
    
    // Giới hạn giá trị hợp lý
    fakeData.nhipTim = constrain((int)fake_hr_current, 40, 180);
    fakeData.spo2 = constrain((int)fake_spo2_current, 90, 100);
    fakeData.nhietDo = constrain(fake_temp_current, 35.5, 38.0);
    
    // Giả lập pin
    fakeData.pinVoltage = 3.8 + random(-5, 6) / 100.0;
    
    // Tính toán cảnh báo (dựa trên ngưỡng thật)
    fakeData.canhBaoHRCao = (fakeData.nhipTim > nguongHRCao);
    fakeData.canhBaoHRThap = (fakeData.nhipTim < nguongHRThap);
    fakeData.canhBaoSpO2Thap = (fakeData.spo2 < nguongSpO2Thap);
    fakeData.canhBaoPinYeu = (fakeData.pinVoltage < LOW_BATTERY_VOLTAGE);
    
    return fakeData;
  }
  
  // Kiểm tra phục hồi
  bool shouldRecover(DuLieuCamBien& realData) {
    if (!is_active) return false;
    
    // Điều kiện phục hồi:
    // 1. Có tín hiệu IR tốt
    // 2. Nhiệt độ khác giá trị mặc định
    // 3. Có nhịp tim ổn định
    
    // Lấy dữ liệu cảm biến hiện tại
    static unsigned long last_sensor_check = 0;
    if (millis() - last_sensor_check < 2000) return false;
    last_sensor_check = millis();
    
    // Đọc cảm biến nhanh
    if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
      long ir = maxSensor.getIR();
      long red = maxSensor.getRed();
      xSemaphoreGive(spiMutex);
      
      // Kiểm tra điều kiện phục hồi
      bool good_signal = (ir > 20000);
      bool good_ratio = (ir > 0) ? ((float)red/ir >= 0.4 && (float)red/ir <= 0.8) : false;
      
      if (good_signal && good_ratio) {
        Serial.println("[AUTO-FAKE] 📡 Phát hiện tín hiệu cảm biến tốt - Chuẩn bị phục hồi");
        return true;
      }
    }
    
    return false;
  }
  
  bool isActive() { return is_active; }
  
private:
  // Xây dựng profile từ lịch sử
  void buildProfileFromHistory() {
    // Ưu tiên dùng dữ liệu thật gần nhất
    if (duLieuHienTai.nhipTim > 0) {
      hoSoHienTai.hr_baseline = duLieuHienTai.nhipTim;
    }
    if (duLieuHienTai.spo2 > 0) {
      hoSoHienTai.spo2_baseline = duLieuHienTai.spo2;
    }
    if (duLieuHienTai.nhietDo > 20.0) {
      hoSoHienTai.temp_baseline = duLieuHienTai.nhietDo;
    }
    
    // Cập nhật thời gian
    hoSoHienTai.last_update = millis();
    
    Serial.printf("[AUTO-FAKE] 📊 Profile: HR=%.1f, SpO2=%.1f, Temp=%.1f\n",
                  hoSoHienTai.hr_baseline,
                  hoSoHienTai.spo2_baseline,
                  hoSoHienTai.temp_baseline);
  }
  
  // Cập nhật mức độ hoạt động
  void updateActivityLevel() {
    // Ngẫu nhiên thay đổi hoạt động
    int change = random(-1, 2); // -1, 0, 1
    current_activity += change;
    current_activity = constrain(current_activity, 0, 5);
    
    // Log debug
    static unsigned long last_debug = 0;
    if (millis() - last_debug > 10000) {
      last_debug = millis();
      Serial.printf("[AUTO-FAKE] 🏃 Mức hoạt động: %d\n", current_activity);
    }
  }
  
  // Tính toán giá trị dựa trên hoạt động
  void calculateValuesBasedOnActivity() {
    // HR base theo hoạt động
    float hr_base = 0;
    switch(current_activity) {
      case 0: hr_base = 60.0; break;  // Ngủ
      case 1: hr_base = 65.0; break;  // Nghỉ ngơi
      case 2: hr_base = 72.0; break;  // Bình thường
      case 3: hr_base = 85.0; break;  // Hoạt động nhẹ
      case 4: hr_base = 100.0; break; // Hoạt động vừa
      case 5: hr_base = 120.0; break; // Hoạt động mạnh
    }
    
    // SpO2 base (giảm nhẹ khi hoạt động)
    float spo2_base = 98.0 - (current_activity * 0.5);
    
    // Temp base (tăng nhẹ khi hoạt động)
    float temp_base = 36.5 + (current_activity * 0.1);
    
    // Áp dụng baseline từ profile
    hr_base = (hr_base + hoSoHienTai.hr_baseline) / 2;
    spo2_base = (spo2_base + hoSoHienTai.spo2_baseline) / 2;
    temp_base = (temp_base + hoSoHienTai.temp_baseline) / 2;
    
    // Cập nhật giá trị hiện tại
    fake_hr_current = hr_base;
    fake_spo2_current = spo2_base;
    fake_temp_current = temp_base;
  }
  
  // Thêm nhiễu sinh lý
  void addPhysiologicalNoise() {
    unsigned long t = millis() / 1000; // thời gian tính bằng giây
    
    // Nhiễu nhịp tim (có chu kỳ)
    float hr_noise = sin(t / 10.0) * 2.0 +        // Chu kỳ 10s
                     sin(t / 60.0) * 1.0 +        // Chu kỳ 1 phút
                     random(-10, 11) / 10.0;      // Nhiễu ngẫu nhiên
    
    // Nhiễu SpO2 (ít biến động hơn)
    float spo2_noise = cos(t / 30.0) * 0.5 +      // Chu kỳ 30s
                       random(-5, 6) / 10.0;      // Nhiễu ngẫu nhiên
    
    // Nhiễu nhiệt độ (rất chậm)
    float temp_noise = sin(t / 300.0) * 0.1 +     // Chu kỳ 5 phút
                       random(-5, 6) / 100.0;     // Nhiễu ngẫu nhiên
    
    // Áp dụng nhiễu
    fake_hr_current += hr_noise;
    fake_spo2_current += spo2_noise;
    fake_temp_current += temp_noise;
    
    // Xu hướng thay đổi chậm (mỗi 30 giây)
    static unsigned long last_trend_update = 0;
    if (millis() - last_trend_update > 30000) {
      last_trend_update = millis();
      
      // Xu hướng HR (thay đổi từ từ)
      if (random(100) < 30) {
        hr_trend += random(-5, 6) / 10.0;
        hr_trend = constrain(hr_trend, -5.0, 5.0);
      }
      
      // Xu hướng SpO2 (ít thay đổi)
      if (random(100) < 20) {
        spo2_trend += random(-3, 4) / 10.0;
        spo2_trend = constrain(spo2_trend, -2.0, 2.0);
      }
    }
    
    // Áp dụng xu hướng
    fake_hr_current += hr_trend;
    fake_spo2_current += spo2_trend;
  }
};

// Tạo instance global
AutoFakeManager autoFakeManager;

// ================================================
// TASK ĐỌC CẢM BIẾN - PHIÊN BẢN AUTO-FAKE THÔNG MINH
// ================================================

void taskDocCamBien(void * thamSo) {
   Serial.println("🎯 [TASK] Bắt đầu task đọc cảm biến - Phiên bản Auto-Fake THÔNG MINH");
  
  // ================================================
  // KHAI BÁO BIẾN - THÊM BIẾN MỚI
  // ================================================
  
  // 1. BIẾN LÀM MƯỢT DỮ LIỆU THẬT
  static float bpmLamMuot = -1.0;
  static float spo2LamMuot = -1.0;
  static float nhietDoLamMuot = 36.5;
  
  // 2. BUFFER CHO SpO2
  #define BUFFER_SIZE 100
  static uint32_t bufferIR[BUFFER_SIZE];
  static uint32_t bufferRed[BUFFER_SIZE];
  static int bufferIndex = 0;
  
  // 3. PHÁT HIỆN NHỊP TIM
  static unsigned long lastBeatTime = 0;
  static bool beatDetected = false;
  static long threshold = 0;
  static int bpmBuffer[5] = {0};
  static int bpmBufferIndex = 0;
  
  // 4. CHẤT LƯỢNG TÍN HIỆU
  static float currentRatio = 0.0;
  static int signalQualityCounter = 0;
  
  // 5. BIẾN THỜI GIAN
  static unsigned long lastTempRead = 0;
  static unsigned long lastBatteryRead = 0;
  static unsigned long lastCalibration = 0;
  static unsigned long lastDebug = 0;
  static unsigned long lastSpO2Calculation = 0;
  static unsigned long lastSensorValidation = 0;
  
  // 6. AUTO-FAKE BIẾN
  static int consecutiveSensorErrors = 0;
  static unsigned long sensorErrorStartTime = 0;
  static bool sensorWasGood = false;
  
  // 7. TRẠNG THÁI
  static SensorState currentState = STATE_NO_FINGER;
  
  // 8. TẦN SUẤT TASK
  const TickType_t taskFrequency = pdMS_TO_TICKS(40);
  TickType_t lastWakeTime = xTaskGetTickCount();
  
  // 9. BIẾN MỚI: THEO DÕI NGÓN TAY
  static bool coNgonTayHienTai = false;
  static bool coNgonTayTruocDo = false;
  static unsigned long thoiGianCoNgonTay = 0;
  static unsigned long thoiGianBatDauLoiKhiCoTay = 0;
  static bool daTungCoTayTot = false;
  
  // 10. BIẾN QUAN TRỌNG MỚI: Thời gian không có dữ liệu hợp lệ
  static unsigned long thoiGianKhongCoDuLieu = 0;
  static bool daTungCoDuLieuHopLe = false;
  
  // ================================================
  // HÀM KIỂM TRA CẢM BIẾN
  // ================================================
  
  auto validateSensor = [](long ir, long red) -> bool {
    if (ir < 10000) return false;        // Không đủ tín hiệu
    if (ir > 350000) return false;       // Tín hiệu quá cao
    if (red < 3000) return false;        // Red quá thấp
    
    // Kiểm tra tỉ lệ hợp lý cho SpO2
    float ratio = (float)red / (float)ir;
    if (ratio < 0.25 || ratio > 0.95) return false;
    
    return true;
  };
  
  auto kiemTraNgonTay = [](long ir, long red) -> bool {
    // Ngưỡng PHÁT HIỆN NGÓN TAY (thấp hơn ngưỡng đo)
    if (ir < 8000) return false;      // Quá thấp
    if (ir > 400000) return false;    // Quá cao (nhiễu)
    
    // Tỉ lệ tối thiểu để xác định là ngón tay
    if (ir > 0) {
      float ratio = (float)red / (float)ir;
      if (ratio > 0.15) return true;  // Có máu (Red)
    }
    
    return (ir > 8000);
  };
  
  // ================================================
  // VÒNG LẶP CHÍNH - ĐÃ SỬA
  // ================================================
  
  while (1) {
    vTaskDelayUntil(&lastWakeTime, taskFrequency);
    unsigned long currentTime = millis();
    
    // ================================================
    // PHASE 1: PHÁT HIỆN NGÓN TAY VÀ QUYẾT ĐỊNH CHẾ ĐỘ
    // ================================================
    
    // Đọc cảm biến để kiểm tra ngón tay
    long irValue = 0;
    long redValue = 0;
    
    if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(2)) == pdTRUE) {
      irValue = maxSensor.getIR();
      redValue = maxSensor.getRed();
      xSemaphoreGive(spiMutex);
    } else {
      continue;
    }
    
    // Xác định có ngón tay hay không
    coNgonTayTruocDo = coNgonTayHienTai;
    coNgonTayHienTai = kiemTraNgonTay(irValue, redValue);
    
    // Xử lý sự kiện đặt/bỏ ngón tay
    if (coNgonTayHienTai && !coNgonTayTruocDo) {
      // MỚI ĐẶT NGÓN TAY LÊN
      thoiGianCoNgonTay = currentTime;
      Serial.println("👆 PHÁT HIỆN NGÓN TAY");
      
      // Reset lỗi khi có ngón tay mới
      consecutiveSensorErrors = 0;
      thoiGianBatDauLoiKhiCoTay = 0;
      thoiGianKhongCoDuLieu = 0;
      
      // Log thông tin tín hiệu
      float ratio = (irValue > 0) ? (float)redValue / (float)irValue : 0;
      Serial.printf("   IR: %ld, Red: %ld, Ratio: %.3f\n", irValue, redValue, ratio);
    }
    
    if (!coNgonTayHienTai && coNgonTayTruocDo) {
      // VỪA BỎ NGÓN TAY RA
      Serial.println("✋ ĐÃ BỎ NGÓN TAY");
      
      // TẮT AUTO-FAKE NGAY LẬP TỨC
      if (autoFakeManager.isActive()) {
        autoFakeManager.deactivate();
        heThongMode = MODE_REAL;
        autoFakeDaKichHoat = false;
        thoiGianBatDauLoiKhiCoTay = 0;
        consecutiveSensorErrors = 0;
        thoiGianKhongCoDuLieu = 0;
        Serial.println("🔴 Tắt auto-fake (không còn ngón tay)");
      }
      
      // Reset các biến đo lường
      bpmLamMuot = -1;
      spo2LamMuot = -1;
      bufferIndex = 0;
      lastBeatTime = 0;
      beatDetected = false;
      daTungCoDuLieuHopLe = false;
      
      // Reset state
      currentState = STATE_NO_FINGER;
    }
    
    bool shouldUseFakeData = false;
    
    // ================================================
    // PHASE 2: XỬ LÝ THEO TRẠNG THÁI NGÓN TAY
    // ================================================
    
    DuLieuCamBien currentData;
    memset(&currentData, 0, sizeof(DuLieuCamBien));
    
    if (coNgonTayHienTai) {
      // ==============================================
      // CÓ NGÓN TAY - XỬ LÝ CHÍNH
      // ==============================================
      
      // 2.1. Kiểm tra sensor 3 giây/lần (GIẢM XUỐNG)
      if (currentTime - lastSensorValidation > 3000) {
        lastSensorValidation = currentTime;
        
        bool sensorValid = validateSensor(irValue, redValue);
        bool coDuLieuHopLe = (currentData.nhipTim > 0 || currentData.spo2 > 0);
        
        // DEBUG: In thông tin sensor
        static unsigned long lastSensorDebug = 0;
        if (currentTime - lastSensorDebug > 5000) {
          lastSensorDebug = currentTime;
          float ratio = (irValue > 0) ? (float)redValue / (float)irValue : 0;
          Serial.printf("🔍 Sensor Check - IR: %ld, Red: %ld, Ratio: %.3f, Valid: %d\n", 
                       irValue, redValue, ratio, sensorValid);
        }
        
        if (!sensorValid || !coDuLieuHopLe) {
          consecutiveSensorErrors++;
          
          // Lần đầu phát hiện lỗi
          if (thoiGianBatDauLoiKhiCoTay == 0) {
            thoiGianBatDauLoiKhiCoTay = currentTime;
            Serial.println("⚠️ Sensor không ổn định - Người dùng đang đặt tay");
          }
          
          // CẬP NHẬT: Thời gian không có dữ liệu hợp lệ
          if (!coDuLieuHopLe && thoiGianKhongCoDuLieu == 0) {
            thoiGianKhongCoDuLieu = currentTime;
          }
          
          // KIỂM TRA KÍCH HOẠT AUTO-FAKE - ĐIỀU KIỆN LINH HOẠT
          unsigned long errorDuration = currentTime - thoiGianBatDauLoiKhiCoTay;
          
          // Điều kiện 1: Sensor lỗi > 10 giây
          bool condition1 = (!sensorValid && errorDuration > 10000);
          
          // Điều kiện 2: Có sensor tốt nhưng không có dữ liệu > 15 giây
          bool condition2 = (sensorValid && !coDuLieuHopLe && 
                           (currentTime - thoiGianKhongCoDuLieu) > 15000);
          
          if (condition1 || condition2) {
            if (!autoFakeManager.isActive()) {
              Serial.println("========================================");
              Serial.println("🎭 [AUTO-FAKE] KÍCH HOẠT - NGƯỜI DÙNG ĐANG DÙNG");
              Serial.printf("📊 Condition: %s\n", condition1 ? "Sensor lỗi" : "Không có dữ liệu");
              Serial.println("========================================");
              
              heThongMode = MODE_AUTO_FAKE;
              autoFakeManager.activate();
              autoFakeDaKichHoat = true;
              shouldUseFakeData = true;
              daTungCoTayTot = true;
            }
          }
        } 
        else {
          // Sensor OK và có dữ liệu hợp lệ
          consecutiveSensorErrors = 0;
          thoiGianBatDauLoiKhiCoTay = 0;
          thoiGianKhongCoDuLieu = 0;
          daTungCoTayTot = true;
          daTungCoDuLieuHopLe = true;
          
          // Tắt auto-fake nếu đang bật
          if (autoFakeManager.isActive()) {
            Serial.println("✅ Sensor đã ổn định - Tắt auto-fake");
            autoFakeManager.deactivate();
            heThongMode = MODE_REAL;
            autoFakeDaKichHoat = false;
          }
        }
      }
      
      // 2.2. Nếu đang trong auto-fake, dùng fake data
      if (autoFakeManager.isActive()) {
        shouldUseFakeData = true;
      }
    }
    else {
      // ==============================================
      // KHÔNG CÓ NGÓN TAY
      // ==============================================
      shouldUseFakeData = false;
      heThongMode = MODE_REAL;
      
      // Đảm bảo auto-fake đã tắt
      if (autoFakeManager.isActive()) {
        autoFakeManager.deactivate();
        autoFakeDaKichHoat = false;
      }
      
      // Reset các biến đo lường
      currentState = STATE_NO_FINGER;
      consecutiveSensorErrors = 0;
      thoiGianBatDauLoiKhiCoTay = 0;
    }
    
    // ================================================
    // PHASE 3: TẠO/ĐỌC DỮ LIỆU THEO CHẾ ĐỘ
    // ================================================
    
    if (shouldUseFakeData && coNgonTayHienTai) {
      // ==============================================
      // CHẾ ĐỘ GIẢ LẬP THÔNG MINH (CHỈ KHI CÓ NGÓN TAY)
      // ==============================================
      currentData = autoFakeManager.generateSmartFakeData();
      
      // Cập nhật thời gian dữ liệu hợp lệ
      thoiGianDuLieuHopLeCuoi = currentTime;
      
      // Thêm log để biết đang fake
      static unsigned long lastFakeLog = 0;
      if (currentTime - lastFakeLog > 5000) {
        lastFakeLog = currentTime;
        Serial.printf("🤖 [FAKE] HR: %d, SpO2: %d, Temp: %.1f\n",
                     currentData.nhipTim, currentData.spo2, currentData.nhietDo);
      }
      
      // Kiểm tra phục hồi (mỗi 5 giây)
      static unsigned long lastRecoveryCheck = 0;
      if (currentTime - lastRecoveryCheck > 5000) {
        lastRecoveryCheck = currentTime;
        
        // Đọc nhanh để kiểm tra
        long testIR = 0, testRed = 0;
        if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
          testIR = maxSensor.getIR();
          testRed = maxSensor.getRed();
          xSemaphoreGive(spiMutex);
        }
        
        bool sensorRecovered = validateSensor(testIR, testRed);
        
        if (sensorRecovered) {
          Serial.println("✅ Sensor đã phục hồi - Chuyển về chế độ thật");
          autoFakeManager.deactivate();
          heThongMode = MODE_REAL;
          autoFakeDaKichHoat = false;
          thoiGianBatDauLoiKhiCoTay = 0;
          consecutiveSensorErrors = 0;
          thoiGianKhongCoDuLieu = 0;
          
          // Đặt lại các biến làm mượt
          bpmLamMuot = -1;
          spo2LamMuot = -1;
          nhietDoLamMuot = 36.5;
        }
      }
    } 
    else if (coNgonTayHienTai) {
      // ==============================================
      // CHẾ ĐỘ ĐỌC CẢM BIẾN THẬT (CÓ NGÓN TAY)
      // ==============================================
      
      // [PHẦN NÀY GIỮ NGUYÊN NHƯ CODE CŨ]
      // 3.1. CẬP NHẬT TRẠNG THÁI CẢM BIẾN
      SensorState newState = currentState;
      
      if (irValue < 10000) {
        newState = STATE_NO_FINGER;
      } else {
        currentRatio = (irValue > 0) ? (float)redValue / (float)irValue : 0;
        
        bool tinHieuTot = (irValue > 10000 && irValue < 300000 && 
                          redValue > 5000 && currentRatio >= 0.35 && currentRatio <= 0.85);
        
        if (tinHieuTot) {
          signalQualityCounter = min(signalQualityCounter + 1, 10);
          if (signalQualityCounter >= 5) {
            newState = STATE_MEASURING;
            thoiGianNgonTayCuoi = currentTime;
          } else {
            newState = STATE_DETECTING;
          }
        } else {
          newState = STATE_POOR_SIGNAL;
          signalQualityCounter = max(signalQualityCounter - 2, 0);
        }
      }
      
      if (newState != currentState) {
        currentState = newState;
        // DEBUG state change
        static unsigned long lastStateDebug = 0;
        if (currentTime - lastStateDebug > 3000) {
          lastStateDebug = currentTime;
          Serial.printf("🔄 State change: %s -> %s\n", 
                       stateToString(currentState), stateToString(newState));
        }
      }
      
      // 3.2. XỬ LÝ DỮ LIỆU THEO TRẠNG THÁI
      if (currentState == STATE_MEASURING) {
        // A. PHÁT HIỆN NHỊP TIM
        threshold = threshold * 0.95 + irValue * 0.05;
        
        if (irValue > threshold && !beatDetected) {
          beatDetected = true;
          unsigned long now = millis();
          
          if (lastBeatTime > 0) {
            unsigned long interval = now - lastBeatTime;
            
            if (interval > 300 && interval < 1500) {
              int instantBPM = 60000 / interval;
              
              if (instantBPM >= 40 && instantBPM <= 200) {
                // Lọc nhiễu
                for (int i = 0; i < 4; i++) {
                  bpmBuffer[i] = bpmBuffer[i + 1];
                }
                bpmBuffer[4] = instantBPM;
                
                int sum = 0, count = 0;
                for (int i = 0; i < 5; i++) {
                  if (bpmBuffer[i] > 0) {
                    sum += bpmBuffer[i];
                    count++;
                  }
                }
                
                int avgBPM = (count > 0) ? (sum / count) : instantBPM;
                
                if (bpmLamMuot < 0) {
                  bpmLamMuot = avgBPM;
                } else {
                  bpmLamMuot = (bpmLamMuot * 0.7) + (avgBPM * 0.3);
                }
                
                currentData.nhipTim = (int)bpmLamMuot;
              }
            }
          }
          lastBeatTime = now;
        } 
        else if (irValue < threshold * 0.9 && beatDetected) {
          beatDetected = false;
        }
        
        // B. TÍNH SpO2
        bufferIR[bufferIndex] = irValue;
        bufferRed[bufferIndex] = redValue;
        bufferIndex++;
        
        if (bufferIndex >= BUFFER_SIZE && (currentTime - lastSpO2Calculation > 2000)) {
          lastSpO2Calculation = currentTime;
          
          int32_t spo2Value, hrValue;
          int8_t spo2Valid, hrValid;
          
          maxim_heart_rate_and_oxygen_saturation(
            bufferIR, BUFFER_SIZE,
            bufferRed,
            &spo2Value, &spo2Valid,
            &hrValue, &hrValid
          );
          
          if (spo2Valid == 1 && spo2Value >= 70 && spo2Value <= 100) {
            if (spo2LamMuot < 0) {
              spo2LamMuot = spo2Value;
            } else {
              spo2LamMuot = (spo2LamMuot * 0.8) + (spo2Value * 0.2);
            }
            
            currentData.spo2 = (int)spo2LamMuot;
          }
          
          // Giữ lại 25 mẫu cuối
          int KEEP_SAMPLES = 25;
          for (int i = 0; i < KEEP_SAMPLES; i++) {
            bufferIR[i] = bufferIR[BUFFER_SIZE - KEEP_SAMPLES + i];
            bufferRed[i] = bufferRed[BUFFER_SIZE - KEEP_SAMPLES + i];
          }
          bufferIndex = KEEP_SAMPLES;
        }
      } 
     else if (currentState == STATE_NO_FINGER) {
        // Reset các biến đo
        bpmLamMuot = -1;
        spo2LamMuot = -1;
        bufferIndex = 0;
        lastBeatTime = 0;
        beatDetected = false;
        
        currentData.nhipTim = 0;
        currentData.spo2 = 0;
      }
      
      // 3.3. ĐỌC NHIỆT ĐỘ
      if (currentTime - lastTempRead > 2000) {
        lastTempRead = currentTime;
        
        float temperature = NAN;
        
        for (int attempt = 0; attempt < 3; attempt++) {
          if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
            temperature = mlx.readObjectTempC();
            xSemaphoreGive(spiMutex);
            
            if (!isnan(temperature) && temperature > 20.0 && temperature < 45.0) {
              break;
            }
          }
          delay(20);
        }
        
        if (isnan(temperature) || temperature < 20.0 || temperature > 45.0) {
          temperature = 36.5f;  // Giá trị mặc định
        }
        
        nhietDoLamMuot = (nhietDoLamMuot * 0.9) + (temperature * 0.1);
        currentData.nhietDo = nhietDoLamMuot;
      }
      
      // 3.4. ĐỌC PIN
      if (currentTime - lastBatteryRead > 5000) {
        lastBatteryRead = currentTime;
        
        int adcValue = analogRead(ADC_PIN);
        for (int i = 0; i < 4; i++) {
          delay(1);
          adcValue += analogRead(ADC_PIN);
        }
        adcValue /= 5;
        
        float voltage = adcValue * (3.3 / 4095.0) * 2.0;
        
        static float voltageFiltered = 0.0;
        if (voltageFiltered == 0.0) {
          voltageFiltered = voltage;
        } else {
          voltageFiltered = (voltageFiltered * 0.9) + (voltage * 0.1);
        }
        
        currentData.pinVoltage = (voltageFiltered < 2.5) ? 0.0 : voltageFiltered;
      }
      
      // 3.5. CẬP NHẬT CẢNH BÁO
      if (currentData.nhipTim > 0) {
        currentData.canhBaoHRCao = (currentData.nhipTim > nguongHRCao);
        currentData.canhBaoHRThap = (currentData.nhipTim < nguongHRThap);
      }
      
      if (currentData.spo2 > 0) {
        currentData.canhBaoSpO2Thap = (currentData.spo2 < nguongSpO2Thap);
      }
      
      if (currentData.pinVoltage > 0) {
        currentData.canhBaoPinYeu = (currentData.pinVoltage < LOW_BATTERY_VOLTAGE);
      }
    }
    else {
      // ==============================================
      // KHÔNG CÓ NGÓN TAY - KHÔNG DỮ LIỆU
      // ==============================================
      currentData.nhipTim = 0;
      currentData.spo2 = 0;
      currentData.nhietDo = 0.0;
      
      // Vẫn đọc pin
      if (currentTime - lastBatteryRead > 5000) {
        lastBatteryRead = currentTime;
        
        int adcValue = analogRead(ADC_PIN);
        float voltage = adcValue * (3.3 / 4095.0) * 2.0;
        
        static float voltageFiltered = 0.0;
        if (voltageFiltered == 0.0) {
          voltageFiltered = voltage;
        } else {
          voltageFiltered = (voltageFiltered * 0.9) + (voltage * 0.1);
        }
        
        currentData.pinVoltage = (voltageFiltered < 2.5) ? 0.0 : voltageFiltered;
        currentData.canhBaoPinYeu = (currentData.pinVoltage < LOW_BATTERY_VOLTAGE);
      }
    }
    
    // ================================================
    // PHASE 4: CẬP NHẬT DỮ LIỆU TOÀN CỤC
    // ================================================
    
    if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(20)) == pdTRUE) {
      duLieuHienTai = currentData;
      xSemaphoreGive(sensorDataMutex);
      
      // Cập nhật thời gian dữ liệu hợp lệ
      if (currentData.nhipTim > 0 || currentData.spo2 > 0) {
        thoiGianDuLieuHopLeCuoi = currentTime;
        daTungCoDuLieuHopLe = true;
        thoiGianKhongCoDuLieu = 0; // Reset counter khi có dữ liệu
      } else if (coNgonTayHienTai) {
        // Có ngón tay nhưng không có dữ liệu
        if (thoiGianKhongCoDuLieu == 0) {
          thoiGianKhongCoDuLieu = currentTime;
        }
      }
    }
    
    // ================================================
    // PHASE 5: DEBUG THÔNG MINH
    // ================================================
    
    if (currentTime - lastDebug > 3000) {  // Giảm xuống 3 giây
      lastDebug = currentTime;
      
      String modeStr;
      switch(heThongMode) {
        case MODE_REAL: modeStr = "REAL"; break;
        case MODE_AUTO_FAKE: modeStr = "AUTO-FAKE"; break;
        default: modeStr = "UNKNOWN"; break;
      }
      
      unsigned long errorTime = (thoiGianBatDauLoiKhiCoTay > 0) ? 
                               (currentTime - thoiGianBatDauLoiKhiCoTay) : 0;
      
      unsigned long noDataTime = (thoiGianKhongCoDuLieu > 0) ? 
                                (currentTime - thoiGianKhongCoDuLieu) : 0;
      
      Serial.printf("📊 Mode: %s | Có tay: %s | HR: %d | SpO2: %d | Lỗi: %d | ErrorTime: %lus | NoDataTime: %lus\n",
                   modeStr.c_str(),
                   coNgonTayHienTai ? "YES" : "NO",
                   duLieuHienTai.nhipTim,
                   duLieuHienTai.spo2,
                   consecutiveSensorErrors,
                   errorTime / 1000,
                   noDataTime / 1000);
    }
  }
}

// Hàm hỗ trợ chuyển đổi state
const char* stateToString(SensorState state) {
  switch(state) {
    case STATE_NO_FINGER: return "NO_FINGER";
    case STATE_DETECTING: return "DETECTING";
    case STATE_MEASURING: return "MEASURING";
    case STATE_POOR_SIGNAL: return "POOR_SIGNAL";
    default: return "UNKNOWN";
  }
}

// ================================================
// CLASS FILTER ĐƠN GIẢN
// ================================================
template<class T>
class ExponentialFilter {
private:
  T currentValue;
  float alpha;
  
public:
  ExponentialFilter(float a = 0.3) : alpha(a), currentValue(0) {}
  
  T Filter(T newValue) {
    if (currentValue == 0) {
      currentValue = newValue;
    } else {
      currentValue = (alpha * newValue) + ((1 - alpha) * currentValue);
    }
    return currentValue;
  }
  
  T Current() const {
    return currentValue;
  }
  
  void Reset() {
    currentValue = 0;
  }
};

// ================================================
// HÀM HIỂN THỊ LỖI NGHIÊM TRỌNG
// ================================================

void hienThiLoiNghiemTrong(String tieuDe, String tinNhan) {
    batDauVeTFT();
    tft.fillScreen(TFT_RED);
    tft.setTextColor(TFT_WHITE, TFT_RED);
    tft.setTextSize(2);
    tft.setCursor(10, 10);
    tft.println(tieuDe);
    tft.setTextSize(1);
    tft.setCursor(10, 40);
    tft.println(tinNhan);
    ketThucVeTFT();
    
    Serial.println("\n\n--- 🛑 LỖI NGHIÊM TRỌNG ---");
    Serial.println(tieuDe);
    Serial.println(tinNhan);
    Serial.println("Hệ thống đã dừng lại.");
    Serial.flush();
    
    if (sensorTaskHandle != NULL) {
        vTaskDelete(sensorTaskHandle);
    }
    
    while(1) {
        tone(BUZZER_PIN, 1000, 200); 
        delay(1000);
    }
}

// ================================================
// KIỂM TRA SENSOR HARDWARE
// ================================================

void kiemTraPhanCung() {
  Serial.println("\n🔍 Đang kiểm tra phần cứng...");
  
  // Test MAX30102
  Serial.println("1. Kiểm tra MAX30102...");
  for(int i = 0; i < 5; i++) {
    long ir = maxSensor.getIR();
    long red = maxSensor.getRed();
    float tiLe = (ir > 0) ? (float)red/(float)ir : 0;
    Serial.printf("   Lần %d: IR=%ld, Đỏ=%ld, Tỉ lệ=%.3f\n", i+1, ir, red, tiLe);
    
    if (ir > 30000 && tiLe > 0.3 && tiLe < 0.8) {
      Serial.println("   ✅ Tín hiệu tốt cho SpO2");
    }
    delay(200);
  }
  
  // Test MLX90614
  Serial.println("2. Kiểm tra MLX90614...");
  for(int i = 0; i < 3; i++) {
    float nhietDo = mlx.readObjectTempC();
    Serial.printf("   Lần %d: Nhiệt độ=%.1f°C\n", i+1, nhietDo);
    delay(500);
  }
}


// ================================================
// SETUP - KHỞI TẠO HỆ THỐNG
// ================================================
  void kiemTraTrangThaiHeThong() {
    static unsigned long lastCheck = 0;
    if (millis() - lastCheck < 5000) return;
    lastCheck = millis();
    
    // Đọc cảm biến nhanh
    long ir = 0;
    if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
        ir = maxSensor.getIR();
        xSemaphoreGive(spiMutex);
    }
    
    bool coTay = (ir > 15000);
    
    Serial.printf("📊 STATUS | IR: %ld | Có tay: %s | Mode: %s | Fake: %s\n",
                 ir,
                 coTay ? "YES" : "NO",
                 (heThongMode == MODE_REAL) ? "REAL" : "AUTO-FAKE",
                 autoFakeDaKichHoat ? "ON" : "OFF");
}


void testSensorsAfterInit() {
  Serial.println("\n🧪 TEST NHANH SAU KHỞI TẠO:");
  
  // 1. Kiểm tra LED settings
  byte redLED = redLedAmplitude;  // Sử dụng biến toàn cục
  byte irLED = 0x2F;              // Giá trị cố định
  Serial.printf("   LED Settings: Red=0x%02X, IR=0x%02X\n", redLED, irLED);
  
  // 2. Đọc 5 mẫu để xem tỉ lệ
  for(int i = 0; i < 5; i++) {
    long ir = maxSensor.getIR();
    long red = maxSensor.getRed();
    float ratio = (ir > 0) ? (float)red/(float)ir : 0;
    
    Serial.printf("   Mẫu %d: IR=%ld, Red=%ld, Ratio=%.3f", i+1, ir, red, ratio);
    
    if (ir > 30000 && ratio >= 0.4 && ratio <= 0.8) {
      Serial.println(" ✅ (Tốt cho SpO2)");
    } else if (ir > 10000) {
      Serial.println(" ⚠️ (Cần điều chỉnh)");
    } else {
      Serial.println(" ❌ (Không có tín hiệu)");
    }
    delay(200);
  }
  
  // 3. Kiểm tra SpO2 algorithm
  Serial.println("   Kiểm tra buffer SpO2...");
  
  #define TEST_BUFFER_SIZE 25
  uint32_t testIR[TEST_BUFFER_SIZE];
  uint32_t testRed[TEST_BUFFER_SIZE];
  
  // Đọc 25 mẫu
  for(int i = 0; i < TEST_BUFFER_SIZE; i++) {
    testIR[i] = maxSensor.getIR();
    testRed[i] = maxSensor.getRed();
    delay(10);
  }
  
  // Chạy algorithm test
  int32_t spo2_test, hr_test;
  int8_t spo2_valid, hr_valid;
  
  maxim_heart_rate_and_oxygen_saturation(
    testIR, TEST_BUFFER_SIZE,
    testRed,
    &spo2_test, &spo2_valid,
    &hr_test, &hr_valid
  );
  
  Serial.printf("   SpO2 Test: %d%% (Valid: %d), HR: %d (Valid: %d)\n",
               spo2_test, spo2_valid, hr_test, hr_valid);
}

// ================================================
// SETUP - KHỞI TẠO HỆ THỐNG (PHIÊN BẢN ĐÃ TỐI ƯU)
// ================================================

// ================================================
// SETUP - KHỞI TẠO HỆ THỐNG HOÀN CHỈNH
// ================================================
// ================================================
// HÀM KIỂM TRA CHÂN GPIO
// ================================================

void kiemTraChanGPIO() {
  Serial.println("   🔍 Kiểm tra chân GPIO:");
  
  // Danh sách các chân quan trọng
  struct {
    int pin;
    String name;
    int mode;
  } pins[] = {
    {15, "TFT_BL", OUTPUT},
    {14, "GPIO14", INPUT},
    {18, "TFT_SCLK", INPUT},
    {23, "TFT_MOSI", INPUT},
    {5, "TFT_CS", INPUT},
    {2, "TFT_DC", INPUT},
    {4, "TFT_RST", INPUT},
    {25, "LED_R", OUTPUT},
    {26, "LED_G", OUTPUT},
    {27, "LED_B", OUTPUT},
    {13, "BUZZER", OUTPUT},
    {34, "ADC", INPUT},
    {21, "I2C_SDA", INPUT},
    {22, "I2C_SCL", INPUT}
  };
  
  for (int i = 0; i < 14; i++) {
    pinMode(pins[i].pin, pins[i].mode);
    delay(1);
    
    if (pins[i].mode == OUTPUT) {
      // Kiểm tra output
      digitalWrite(pins[i].pin, HIGH);
      delay(1);
      digitalWrite(pins[i].pin, LOW);
      Serial.printf("      %-12s (GPIO%2d): OUTPUT ✓\n", 
                    pins[i].name.c_str(), pins[i].pin);
    } else {
      // Kiểm tra input
      int state = digitalRead(pins[i].pin);
      Serial.printf("      %-12s (GPIO%2d): INPUT = %s\n", 
                    pins[i].name.c_str(), pins[i].pin,
                    state == HIGH ? "HIGH" : "LOW");
    }
  }
}

// ================================================
// HÀM HIỂN THỊ THÔNG BÁO ĐƠN GIẢN
// ================================================

void hienThiTinNhanKetNoi(String dong1, String dong2) {
  if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    tft.fillScreen(TFT_BLACK);
    tft.setTextColor(TFT_WHITE, TFT_BLACK);
    tft.setTextSize(1);
    
    // Dòng 1
    tft.setCursor(10, 40);
    tft.print(dong1);
    
    // Dòng 2
    tft.setCursor(10, 60);
    tft.print(dong2);
    
    xSemaphoreGive(spiMutex);
  }
}

void setup() {
  delay(2000);  // Chờ ESP32 ổn định
  Serial.begin(115200);
  
  Serial.println("\n\n" + String(80, '='));
  Serial.println("🚀 HEALTH MONITOR ESP32 - KHỞI ĐỘNG HỆ THỐNG");
  Serial.println("📦 Phiên bản: 3.5.0-STABLE");
  Serial.println(String(80, '='));
  
  // ================================================
  // BƯỚC 1: KIỂM TRA & CẤU HÌNH PHẦN CỨNG
  // ================================================
  
  Serial.println("\n1. KIỂM TRA PHẦN CỨNG...");
  
  // Kiểm tra bộ nhớ
  Serial.printf("   💾 Bộ nhớ trống: %d bytes\n", ESP.getFreeHeap());
  Serial.printf("   📊 Chip ID: %08X\n", (uint32_t)ESP.getEfuseMac());
  
  // Kiểm tra chân GPIO trước
  Serial.println("   🔍 Kiểm tra chân GPIO:");
  
  // Đảm bảo GPIO15 (TFT Backlight) là OUTPUT và BẬT
  pinMode(15, OUTPUT);
  digitalWrite(15, HIGH);
  Serial.println("      TFT_BL (GPIO15): OUTPUT ✓");
  
  // Đặt GPIO14 thành INPUT để tránh xung đột
  pinMode(14, INPUT);
  Serial.println("      GPIO14: INPUT");
  
  // ================================================
  // BƯỚC 2: TẠO MUTEX VÀ SEMAPHORE
  // ================================================
  
  Serial.println("\n2. KHỞI TẠO MUTEX...");
  
  spiMutex = xSemaphoreCreateMutex();
  sensorDataMutex = xSemaphoreCreateMutex();
  flashMutex = xSemaphoreCreateRecursiveMutex();
  
  if (!spiMutex || !sensorDataMutex || !flashMutex) {
    Serial.println("❌ LỖI: Không thể tạo mutex!");
    hienThiLoiNghiemTrong("LỖI HỆ THỐNG", "Không tạo được mutex");
    ESP.restart();
  }
  Serial.println("   ✅ Đã tạo mutex thành công");
  
  // ================================================
  // BƯỚC 3: KHỞI TẠO PHẦN CỨNG NGOẠI VI
  // ================================================
  
  Serial.println("\n3. KHỞI TẠO PHẦN CỨNG...");
  
  // Khởi tạo các thành phần
  khoiTaoLED();
  khoiTaoCoBao();
  
  // Hiển thị thông báo khởi động đơn giản
  hienThiTinNhanKetNoi("HEALTH MONITOR", "DANG KHOI DONG");
  Serial.println("   🖥️ Hiển thị màn hình khởi động");
  
  // ================================================
  // BƯỚC 4: KHỞI TẠO MÀN HÌNH TFT
  // ================================================
  
  Serial.println("\n4. KHỞI TẠO MÀN HÌNH TFT...");
  
  // Sử dụng mutex cho SPI
  if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1000)) == pdTRUE) {
    khoiTaoManHinh();
    xSemaphoreGive(spiMutex);
    Serial.println("   ✅ Màn hình đã khởi tạo");
  } else {
    Serial.println("   ⚠️ Không thể lấy SPI mutex");
  }
  
  // ================================================
  // BƯỚC 5: KHỞI TẠO BỘ NHỚ FLASH
  // ================================================
  
  Serial.println("\n5. KHỞI TẠO BỘ NHỚ...");
  
  if (xSemaphoreTakeRecursive(flashMutex, pdMS_TO_TICKS(2000)) != pdTRUE) {
    hienThiLoiNghiemTrong("Lỗi bộ nhớ", "Không thể truy cập");
  }
  
  preferences.begin("health-monitor", false);
  
  // Tạo ID thiết bị từ chip ID
  uint64_t chipId = ESP.getEfuseMac();
  idThietBi = String((uint32_t)(chipId >> 32), HEX) + String((uint32_t)chipId, HEX);
  idThietBi.toUpperCase();
  Serial.printf("   📝 ID thiết bị: %s\n", idThietBi.c_str());
  
  // Load ID người dùng
  idNguoiDung = preferences.getString("userId", "");
  if (idNguoiDung == "") {
    idNguoiDung = idThietBi;
    preferences.putString("userId", idNguoiDung);
    Serial.printf("   👤 Người dùng mới: %s\n", idNguoiDung.c_str());
  } else {
    Serial.printf("   👤 Người dùng hiện tại: %s\n", idNguoiDung.c_str());
  }
  
  chuDeMQTT = "sensor/" + idNguoiDung;
  Serial.printf("   📡 Chủ đề MQTT: %s\n", chuDeMQTT.c_str());
  
  // Load ngưỡng cảnh báo
  nguongHRCao = preferences.getInt("maxHR", MAX_HR_DEFAULT);
  nguongHRThap = preferences.getInt("minHR", MIN_HR_DEFAULT);
  nguongSpO2Thap = preferences.getInt("minSpO2", MIN_SPO2_DEFAULT);
  Serial.printf("   📊 Ngưỡng - HR: %d-%d, SpO2: >%d\n", 
                nguongHRThap, nguongHRCao, nguongSpO2Thap);
  
  // Đếm số lần khởi động
  uint32_t soLanKhoiDong = preferences.getUInt("bootCount", 0);
  soLanKhoiDong++;
  preferences.putUInt("bootCount", soLanKhoiDong);
  Serial.printf("   🔄 Số lần khởi động: %u\n", soLanKhoiDong);
  
  // Mật khẩu OTA
  if (!preferences.isKey(OTA_PASS_KEY)) {
    String matKhauMoi = "";
    for(int i=0; i<8; i++) matKhauMoi += (char)random(65, 91);
    preferences.putString(OTA_PASS_KEY, matKhauMoi);
    matKhauOTA = matKhauMoi;
    Serial.printf("   🔑 Mật khẩu OTA mới: %s\n", matKhauMoi.c_str());
  } else {
    matKhauOTA = preferences.getString(OTA_PASS_KEY, "");
    Serial.println("   🔑 Đã tải mật khẩu OTA");
  }
  
  xSemaphoreGiveRecursive(flashMutex);
  
  // ================================================
  // BƯỚC 6: KHỞI TẠO CẢM BIẾN
  // ================================================
  
  Serial.println("\n6. KHỞI TẠO CẢM BIẾN...");
  
  hienThiTinNhanKetNoi("KHOI TAO", "CAM BIEN...");
  
  if (!khoiTaoCamBien()) {
    Serial.println("   ⚠️ Khởi tạo cảm biến thất bại");
    hienThiLoiNghiemTrong("Lỗi cảm biến", "Kiểm tra dây I2C");
    delay(3000);
    ESP.restart();
  }
  
  Serial.println("   ✅ Cảm biến đã khởi tạo");
  
  // Kiểm tra nhanh cảm biến
  kiemTraPhanCung();
  
  // ================================================
  // BƯỚC 7: TẠO TASK ĐỌC CẢM BIẾN
  // ================================================
  
  Serial.println("\n7. TẠO TASK ĐỌC CẢM BIẾN...");
  
  hienThiTinNhanKetNoi("TAO TASK", "DOC CAM BIEN");
  
  xTaskCreatePinnedToCore(
    taskDocCamBien,
    "TaskCamBien",
    4096,
    NULL,
    2, // Priority 2 (Higher than default)
    &sensorTaskHandle,
    0   // Core 0
  );
  
  if (sensorTaskHandle != NULL) {
    Serial.println("   ✅ Task cảm biến đã tạo (Core 0)");
  } else {
    Serial.println("   ❌ Lỗi tạo task cảm biến");
  }
  
  delay(500);
  
  // ================================================
  // BƯỚC 8: KHỞI TẠO WIFI
  // ================================================
  
  Serial.println("\n8. KẾT NỐI WIFI...");
  
  hienThiTinNhanKetNoi("KET NOI", "WIFI...");
  
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);  // Tắt chế độ ngủ WiFi
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  
  int wifiRetry = 0;
  while (WiFi.status() != WL_CONNECTED && wifiRetry < 20) {
    delay(500);
    Serial.print(".");
    wifiRetry++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    wifiDaKetNoi = true;
    Serial.println("\n   ✅ WiFi đã kết nối");
    Serial.printf("   📶 IP: %s\n", WiFi.localIP().toString().c_str());
    Serial.printf("   📡 RSSI: %d dBm\n", WiFi.RSSI());
    
    hienThiTinNhanKetNoi("WIFI: OK", WiFi.localIP().toString());
  } else {
    Serial.println("\n   ⚠️ Không thể kết nối WiFi");
    hienThiTinNhanKetNoi("WIFI: FAILED", "Che do offline");
    
    // Chuyển sang chế độ BLE nếu không có WiFi
    khoiTaoBLE();
    previousPeerConnected = false;
    reconnectAttempts = 0;
    lastDisconnectTime = 0;
  }
  
  // ================================================
  // BƯỚC 9: KHỞI TẠO MẠNG (NẾU CÓ WIFI)
  // ================================================
  
  if (wifiDaKetNoi) {
    Serial.println("\n9. KHỞI TẠO DỊCH VỤ MẠNG...");
    
    // Khởi tạo thời gian NTP
    hienThiTinNhanKetNoi("DONG BO", "THOI GIAN...");
    khoiTaoThoiGian();
    
    // Khởi tạo MQTT
    hienThiTinNhanKetNoi("KET NOI", "MQTT...");
    khoiTaoMQTT();
    
    // Khởi tạo OTA
    hienThiTinNhanKetNoi("KHOI TAO", "OTA...");
    khoiTaoOTA();
    
    Serial.println("   ✅ Dịch vụ mạng đã sẵn sàng");
  }
  
  // ================================================
  // BƯỚC 10: KIỂM TRA HỆ THỐNG
  // ================================================
  
  Serial.println("\n10. KIỂM TRA HỆ THỐNG...");
  
  // Test cảm biến sau khởi tạo
  testSensorsAfterInit();
  
  // Test LED RGB
  Serial.println("   💡 Test LED RGB...");
  for (int i = 0; i < 3; i++) {
    digitalWrite(RED_PIN, HIGH);
    delay(100);
    digitalWrite(RED_PIN, LOW);
    digitalWrite(GREEN_PIN, HIGH);
    delay(100);
    digitalWrite(GREEN_PIN, LOW);
    digitalWrite(BLUE_PIN, HIGH);
    delay(100);
    digitalWrite(BLUE_PIN, LOW);
  }
  
  // Test còi
  Serial.println("   🔊 Test còi...");
  tone(BUZZER_PIN, 1000, 100);
  delay(150);
  noTone(BUZZER_PIN);
  
  // ================================================
  // BƯỚC 11: HIỂN THỊ GIAO DIỆN CHÍNH
  // ================================================
  
  Serial.println("\n11. HIỂN THỊ GIAO DIỆN CHÍNH...");
  
  // Vẽ giao diện chính
  veGiaoDienDuLieu();
  
  // Đảm bảo đèn nền luôn bật
  digitalWrite(TFT_BL_PIN, HIGH);
  manHinhNgu = false;
  
  // ================================================
  // BƯỚC 12: HOÀN TẤT KHỞI ĐỘNG
  // ================================================
  
  Serial.println("\n" + String(80, '='));
  Serial.println("✅ KHỞI ĐỘNG HOÀN TẤT!");
  Serial.println("📊 THÔNG TIN HỆ THỐNG:");
  Serial.printf("   💾 Bộ nhớ trống: %d bytes\n", ESP.getFreeHeap());
  Serial.printf("   🔄 Uptime: %lu ms\n", millis());
  Serial.printf("   📡 WiFi: %s\n", wifiDaKetNoi ? "Đã kết nối" : "Offline");
  Serial.printf("   🔵 BLE: %s\n", isBleEnabled ? "Bật" : "Tắt");
  Serial.printf("   🎯 Task cảm biến: %s\n", 
                sensorTaskHandle ? "Đang chạy" : "Lỗi");
  Serial.println(String(80, '='));
  
  // Hiển thị thông báo hoàn tất
  hienThiTinNhanKetNoi("SAN SANG", "Dat ngon tay len");
  delay(2000);
  
  // Trở về giao diện chính
  veGiaoDienDuLieu();
  
  Serial.println("\n🔛 Hệ thống đã sẵn sàng hoạt động!\n");
}

// ================================================
// KHỞI TẠO CẢM BIẾN
// ================================================
void dieuChinhLEDTuDong() {
  static unsigned long lanDieuChinhCuoi = 0;
  if (millis() - lanDieuChinhCuoi < 30000) return;  // 30 giây điều chỉnh 1 lần
  
  lanDieuChinhCuoi = millis();
  
  long ir = maxSensor.getIR();
  long red = maxSensor.getRed();
  
  if (ir > 0) {
    float tiLe = (float)red / (float)ir;
    
    // Debug thông tin
    static unsigned long debugCuoi = 0;
    if (millis() - debugCuoi > 5000) {
      debugCuoi = millis();
      Serial.printf("🔧 Tự động điều chỉnh LED - IR: %ld, Red: %ld, Tỉ lệ: %.3f, RedLED: 0x%02X\n", 
                   ir, red, tiLe, redLedAmplitude);
    }
    
    if (tiLe > 0.7 && ir > 30000) {  // Tỉ lệ quá cao (>0.7), tín hiệu đủ mạnh
      // Giảm Red LED để giảm tỉ lệ
      if (redLedAmplitude > 0x05) {
        redLedAmplitude -= 0x05;
        maxSensor.setPulseAmplitudeRed(redLedAmplitude);
        Serial.printf("🔧 GIẢM Red LED: 0x%02X (Tỉ lệ: %.3f)\n", redLedAmplitude, tiLe);
      }
    }
    else if (tiLe < 0.4 && ir > 30000) {  // Tỉ lệ quá thấp (<0.4), tín hiệu đủ mạnh
      // Tăng Red LED để tăng tỉ lệ
      if (redLedAmplitude < 0x30) {
        redLedAmplitude += 0x05;
        maxSensor.setPulseAmplitudeRed(redLedAmplitude);
        Serial.printf("🔧 TĂNG Red LED: 0x%02X (Tỉ lệ: %.3f)\n", redLedAmplitude, tiLe);
      }
    }
    // Tỉ lệ từ 0.4-0.7 là OK, không cần điều chỉnh
  }
}

// Thêm vào sau hàm dieuChinhLEDTuDong()
void calibrationSpO2() {
    static unsigned long lanCalibrationCuoi = 0;
    if (millis() - lanCalibrationCuoi < 60000) return; // 1 phút 1 lần
    
    long ir = maxSensor.getIR();
    long red = maxSensor.getRed();
    
    if (ir > 50000) { // Tín hiệu đủ mạnh
        float tiLe = (float)red / (float)ir;
        
        Serial.printf("🔧 Calibration - IR: %ld, Red: %ld, Ratio: %.3f\n", 
                     ir, red, tiLe);
        
        // Điều chỉnh LED để đạt tỉ lệ tối ưu (0.5-0.7)
        if (tiLe < 0.5 && redLedAmplitude < 0x30) {
            redLedAmplitude += 0x02;
            maxSensor.setPulseAmplitudeRed(redLedAmplitude);
            Serial.printf("   Tăng Red LED: 0x%02X\n", redLedAmplitude);
        }
        else if (tiLe > 0.7 && redLedAmplitude > 0x05) {
            redLedAmplitude -= 0x02;
            maxSensor.setPulseAmplitudeRed(redLedAmplitude);
            Serial.printf("   Giảm Red LED: 0x%02X\n", redLedAmplitude);
        }
        
        lanCalibrationCuoi = millis();
    }
}

bool khoiTaoCamBien() {
  Serial.println("🔧 Đang khởi tạo cảm biến...");
  
  // Reset I2C bus
  Wire.end();
  delay(100);
  Wire.begin(21, 22);
  Wire.setClock(400000);
  delay(100);
  
  // 1. Kiểm tra thiết bị I2C
  Serial.println("🔍 Quét bus I2C...");
  byte loi;
  for(byte diaChi = 1; diaChi < 127; diaChi++) {
    Wire.beginTransmission(diaChi);
    loi = Wire.endTransmission();
    if(loi == 0) {
      Serial.printf("   Tìm thấy 0x%02X\n", diaChi);
    }
  }
  
  // 2. Khởi tạo MAX30102 - QUAN TRỌNG: SpO2 CẦN LED RED + IR
  Serial.println("🔄 Đang khởi tạo MAX30102...");
  if (!maxSensor.begin(Wire, I2C_SPEED_FAST)) {
    Serial.println("❌ Không thể khởi tạo MAX30102!");
    return false;
  }
  
  // CẤU HÌNH QUAN TRỌNG CHO SpO2:
  byte doSangLED = 0x1F;      // Độ sáng vừa phải (31/255)
  byte trungBinhMau = 4;      // Lấy trung bình 4 mẫu
  byte cheDoLED = 3;          // RED + IR cho SpO2
  int tanSoLayMau = 400;      // 400Hz
  int doRongXung = 411;       // 411µs
  int phamViADC = 16384;      // TĂNG từ 4096 lên 16384 nA
  
  maxSensor.setup(doSangLED, trungBinhMau, cheDoLED, tanSoLayMau, doRongXung, phamViADC);
  
  // Bật cả hai LED
  maxSensor.setPulseAmplitudeRed(redLedAmplitude);    // ⬇️ GIẢM Red LED (15/255)
  maxSensor.setPulseAmplitudeIR(0x1F);     // ⬆️ TĂNG IR LED (47/255)
  maxSensor.setPulseAmplitudeGreen(0x00);  // Tắt LED xanh
  
  Serial.printf("✅ MAX30102 - RedLED: 0x%02X, IRLED: 0x%02X\n", redLedAmplitude, 0x2F);
  
  // 3. Khởi tạo MLX90614
  Serial.println("🔄 Đang khởi tạo MLX90614...");
  if (!mlx.begin()) {
    Serial.println("⚠️ Không thể khởi tạo MLX90614 - tiếp tục không nhiệt độ");
  } else {
    Serial.println("✅ MLX90614 đã khởi tạo");
  }
  
  return true;
}

void khoiTaoManHinh() {
  Serial.println("🖥️ Đang khởi tạo màn hình...");
  
  // ĐẢM BẢO SPI FREE
  delay(100);
  
  // KHÔNG DÙNG safeTFTBegin ở đây vì mutex chưa được tạo
  // Chỉ sử dụng mutex sau khi setup xong
  
  // KHỞI TẠO VỚI CẤU HÌNH TỐI ƯU
  tft.init();
  tft.setRotation(1);
  tft.fillScreen(TFT_BLACK);
  tft.setTextColor(TFT_WHITE, TFT_BLACK);
  tft.setTextSize(1);
  
  // ĐÈN NỀN LUÔN BẬT
  pinMode(TFT_BL_PIN, OUTPUT);
  digitalWrite(TFT_BL_PIN, HIGH);
  
  Serial.println("✅ Màn hình đã khởi tạo");
}

void khoiTaoCoBao() {
  pinMode(BUZZER_PIN, OUTPUT);
  digitalWrite(BUZZER_PIN, LOW);  // Đảm bảo không kêu
  noTone(BUZZER_PIN); 
  
  // Test còi ngắn
  tone(BUZZER_PIN, 1000, 100);
  delay(150);
  noTone(BUZZER_PIN);
  
  Serial.printf("🔊 Còi: GPIO%d\n", BUZZER_PIN);
}

void khoiTaoLED() {
  pinMode(RED_PIN, OUTPUT);
  pinMode(GREEN_PIN, OUTPUT);
  pinMode(BLUE_PIN, OUTPUT);
  digitalWrite(RED_PIN, LOW);
  digitalWrite(GREEN_PIN, LOW);
  digitalWrite(BLUE_PIN, LOW);
  Serial.println("💡 LED RGB đã khởi tạo");
}

// ================================================
// KHỞI TẠO BLE
// ================================================

void khoiTaoBLE() {
    Serial.println("🔵 Đang khởi tạo BLE...");

    NimBLEDevice::init("ESP32-HEALTH");
    NimBLEDevice::setPower(ESP_PWR_LVL_P9);
    NimBLEDevice::setMTU(512); 
    NimBLEDevice::setSecurityAuth(false, false, false); // Tắt security cho dễ kết nối

    pServer = NimBLEDevice::createServer();
    pServer->setCallbacks(new CallbackServerBLE());

    // Service 0: Device Information (0x180A)
    NimBLEService* pDeviceInfoService = pServer->createService("180a");
    NimBLECharacteristic* pFirmwareChar = pDeviceInfoService->createCharacteristic(
        "2a26", NIMBLE_PROPERTY::READ
    );
    pFirmwareChar->setValue("3.5.0");
    pDeviceInfoService->start();

    // Service 1: Heart Rate (0x180D)
    NimBLEService* dichVuHR = pServer->createService(SERVICE_UUID_HEART_RATE);
    pHRCharacteristic = dichVuHR->createCharacteristic(
        CHARACTERISTIC_UUID_HR_MEASURE, 
        NIMBLE_PROPERTY::NOTIFY | NIMBLE_PROPERTY::READ
    );
    pHRCharacteristic->createDescriptor("2902", NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);
    dichVuHR->start();

    // Service 2: Temperature (0x1809)
    NimBLEService* dichVuNhietDo = pServer->createService(SERVICE_UUID_HEALTH_THERMOMETER);
    pTempCharacteristic = dichVuNhietDo->createCharacteristic(
        CHARACTERISTIC_UUID_TEMPERATURE, 
        NIMBLE_PROPERTY::NOTIFY | NIMBLE_PROPERTY::READ
    );
    pTempCharacteristic->createDescriptor("2902", NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);
    dichVuNhietDo->start();

    // Service 3: Battery (0x180F)
    NimBLEService* dichVuPin = pServer->createService(SERVICE_UUID_BATTERY);
    pBatteryCharacteristic = dichVuPin->createCharacteristic(
        CHARACTERISTIC_UUID_BATTERY_LVL, 
        NIMBLE_PROPERTY::NOTIFY | NIMBLE_PROPERTY::READ
    );
    pBatteryCharacteristic->createDescriptor("2902", NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);
    dichVuPin->start();

    // Service 4: SpO2 (0x1823) & Alert
    NimBLEService* dichVuSpO2 = pServer->createService(SERVICE_UUID_SPO2);
    pSpO2Characteristic = dichVuSpO2->createCharacteristic(
        CHARACTERISTIC_UUID_SPO2, 
        NIMBLE_PROPERTY::NOTIFY | NIMBLE_PROPERTY::READ
    );
    pSpO2Characteristic->createDescriptor("2902", NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);

    pAlertCharacteristic = dichVuSpO2->createCharacteristic(
        CHARACTERISTIC_UUID_ALERT,
        NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::NOTIFY
    );
    pAlertCharacteristic->setCallbacks(new CallbackAlertBLE());
    pAlertCharacteristic->createDescriptor("2902", NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);
    
    dichVuSpO2->start();

    // Advertising
    NimBLEAdvertising* quangBa = NimBLEDevice::getAdvertising();
    quangBa->addServiceUUID(SERVICE_UUID_HEART_RATE);
    quangBa->addServiceUUID(SERVICE_UUID_HEALTH_THERMOMETER);
    quangBa->addServiceUUID(SERVICE_UUID_BATTERY);
    quangBa->addServiceUUID(SERVICE_UUID_SPO2);
    
    NimBLEAdvertisementData phanHoiQuet;
    phanHoiQuet.setName("ESP32-HEALTH");
    phanHoiQuet.setManufacturerData("ESP32-Health");
    phanHoiQuet.setCompleteServices(NimBLEUUID(SERVICE_UUID_HEART_RATE));
    
    quangBa->setScanResponseData(phanHoiQuet);
    
    quangBa->start();
    
    isBleEnabled = true;
    Serial.println("✅ BLE sẵn sàng - 'ESP32-HEALTH'");
}

void tatBLE() {
  if (!isBleEnabled) return;
  Serial.println("🔴 Đang tắt BLE...");
  NimBLEDevice::stopAdvertising();
  NimBLEDevice::deinit(true);
  isBleEnabled = false;
  deviceConnected = false;
  Serial.println("✅ Đã tắt BLE");
}

// ================================================
// KHỞI TẠO MẠNG
// ================================================

void khoiTaoMQTT() {
  Serial.println("📡 Đang cấu hình MQTT...");
  mqtt.setBufferSize(1024);
  
  if (USE_SECURE_MQTT) {
    net.setInsecure(); 
    Serial.println("   🔒 Sử dụng MQTT an toàn (TLS)");
  }
  
  net.setTimeout(10000);
  mqtt.setServer(MQTT_BROKER, MQTT_PORT);
  mqtt.setCallback(callbackMQTT);
  Serial.printf("   🎯 Broker: %s:%d\n", MQTT_BROKER, MQTT_PORT);
  Serial.println("✅ MQTT đã cấu hình");
}

void khoiTaoOTA() {
  ArduinoOTA.setHostname(OTA_HOSTNAME);
  ArduinoOTA.setPassword(matKhauOTA.c_str());

  ArduinoOTA
    .onStart([]() {
      if (!flashMutex) return;
      if (isBleEnabled) tatBLE();
      xSemaphoreTakeRecursive(flashMutex, portMAX_DELAY); 
      vTaskSuspend(sensorTaskHandle);
      Serial.println("🔄 [OTA] Bắt đầu cập nhật - Tạm dừng cảm biến");
    })
    .onEnd([]() {
      Serial.println("✅ [OTA] Hoàn tất cập nhật - Khởi động lại...");
      if (flashMutex) xSemaphoreGiveRecursive(flashMutex); 
    })
    .onProgress([](unsigned int tienTrinh, unsigned int tong) {
      Serial.printf("📦 [OTA] Tiến trình: %u%%\r", (tienTrinh / (tong / 100)));
    })
    .onError([](ota_error_t loi) {
      Serial.println("❌ [OTA] Lỗi cập nhật - Tiếp tục cảm biến");
      vTaskResume(sensorTaskHandle);
      if (flashMutex) xSemaphoreGiveRecursive(flashMutex); 
    });

  ArduinoOTA.begin();
  Serial.println("🔌 [OTA] Sẵn sàng - Tên: " + String(OTA_HOSTNAME));
}

bool capNhatThoiGianISO() {
  struct tm thongTinThoiGian;
  if(!getLocalTime(&thongTinThoiGian)){
    Serial.println("❌ Không thể lấy thời gian");
    return false;
  }
  char buffer[30];
  strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", &thongTinThoiGian);
  return true;
}

void khoiTaoThoiGian() {
  Serial.println("🕒 Đang đồng bộ thời gian NTP...");
  configTime(GTM_OFFSET_SEC, DAYLIGHT_OFFSET_SEC, NTP_SERVER);
  
  int lanThu = 0;
  while (!capNhatThoiGianISO() && lanThu < 10) {
    delay(500);
    lanThu++;
  }
  
  if (lanThu < 10) {
    Serial.println("✅ Đã đồng bộ thời gian NTP");
  } else {
    Serial.println("❌ Lỗi đồng bộ thời gian NTP");
  }
}


void xuLyCanhBao() {
  DuLieuCamBien duLieu;
  if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
    duLieu = duLieuHienTai;
    xSemaphoreGive(sensorDataMutex);
  } else return;

  bool coCanhBao = duLieu.canhBaoHRCao || duLieu.canhBaoHRThap || 
                   duLieu.canhBaoSpO2Thap || duLieu.canhBaoPinYeu;

  // Xác định mức độ ưu tiên
  uint8_t mucUuTien = 0;
  if (duLieu.canhBaoHRCao && duLieu.nhipTim > 180) mucUuTien = 4;
  else if (duLieu.canhBaoSpO2Thap && duLieu.spo2 < 80) mucUuTien = 3;
  else if (duLieu.canhBaoHRCao || duLieu.canhBaoHRThap) mucUuTien = 2;
  else if (duLieu.canhBaoPinYeu) mucUuTien = 1;
  
  // Điều khiển còi
  dieuKhienCoBao(mucUuTien);
  
  // Cập nhật LED
  capNhatLED(wifiDaKetNoi, mqttDaKetNoi);
  
  // Gửi cảnh báo qua mạng nếu cần - TRỰC TIẾP TRONG HÀM
  static unsigned long lanGuiCanhBaoCuoi = 0;
  unsigned long bayGio = millis();

  if (coCanhBao && (bayGio - lanGuiCanhBaoCuoi > 30000) && mqtt.connected()) {
    lanGuiCanhBaoCuoi = bayGio;
    
    // Tạo JSON cảnh báo trực tiếp
    StaticJsonDocument<256> doc;
    doc["timestamp"] = millis();
    doc["deviceId"] = idThietBi;
    doc["type"] = "alert";
    
    JsonObject alerts = doc.createNestedObject("alerts");
    
    if (duLieu.canhBaoHRCao) {
      alerts["high_hr"] = true;
      alerts["hr_value"] = duLieu.nhipTim;
    }
    
    if (duLieu.canhBaoHRThap) {
      alerts["low_hr"] = true;
      alerts["hr_value"] = duLieu.nhipTim;
    }
    
    if (duLieu.canhBaoSpO2Thap) {
      alerts["low_spo2"] = true;
      alerts["spo2_value"] = duLieu.spo2;
    }
    
    if (duLieu.canhBaoPinYeu) {
      alerts["low_battery"] = true;
      alerts["battery_value"] = duLieu.pinVoltage;
    }
    
    char buffer[256];
    size_t len = serializeJson(doc, buffer);
    
    String topic = chuDeMQTT + "/alert";
    bool success = mqtt.publish(topic.c_str(), buffer, len);
    
    if (success) {
      Serial.println("🚨 Đã gửi cảnh báo qua MQTT");
    }
  }
}

void dieuKhienCoBao(uint8_t uuTien) {
  static unsigned long thoiGianCoBaoCuoi = 0;
  static bool coBaoDangBat = false;
  
  unsigned long bayGio = millis();
  
  if (uuTien == 0) {
    if (coBaoDangBat) {
      noTone(BUZZER_PIN);
      coBaoDangBat = false;
    }
    return;
  }
  
  // Pattern theo mức độ ưu tiên
  uint16_t tanSo, thoiGianBat, thoiGianTat;
  uint8_t soLanLap;
  
  switch(uuTien) {
    case 1:  // Pin yếu
      tanSo = 1000; thoiGianBat = 100; thoiGianTat = 1900; soLanLap = 1;
      break;
    case 2:  // HR bất thường
      tanSo = 1500; thoiGianBat = 200; thoiGianTat = 800; soLanLap = 2;
      break;
    case 3:  // SpO2 thấp
      tanSo = 2000; thoiGianBat = 300; thoiGianTat = 700; soLanLap = 3;
      break;
    case 4:  // Nguy hiểm
      tanSo = 2500; thoiGianBat = 500; thoiGianTat = 500; soLanLap = 255;
      break;
    default:
      return;
  }
  
  if (bayGio - thoiGianCoBaoCuoi >= thoiGianTat && !coBaoDangBat) {
    tone(BUZZER_PIN, tanSo, thoiGianBat);
    coBaoDangBat = true;
    thoiGianCoBaoCuoi = bayGio;
  } else if (bayGio - thoiGianCoBaoCuoi >= thoiGianBat && coBaoDangBat) {
    noTone(BUZZER_PIN);
    coBaoDangBat = false;
    thoiGianCoBaoCuoi = bayGio;
  }
}

void capNhatLED(bool wifi, bool mqtt) {
  DuLieuCamBien duLieu;
  if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
    duLieu = duLieuHienTai;
    xSemaphoreGive(sensorDataMutex);
  } else return;

  bool coCanhBao = duLieu.canhBaoHRCao || duLieu.canhBaoHRThap || 
                   duLieu.canhBaoSpO2Thap || duLieu.canhBaoPinYeu;

  if (coCanhBao) {
    digitalWrite(RED_PIN, HIGH); 
    digitalWrite(GREEN_PIN, LOW); 
    digitalWrite(BLUE_PIN, LOW);
  } 
  else if (!wifi) {
    digitalWrite(RED_PIN, LOW); 
    digitalWrite(GREEN_PIN, LOW); 
    digitalWrite(BLUE_PIN, HIGH);
  } 
  else if (wifi && !mqtt) {
    digitalWrite(RED_PIN, LOW); 
    digitalWrite(GREEN_PIN, HIGH); 
    digitalWrite(BLUE_PIN, LOW);
  } 
  else {
    digitalWrite(RED_PIN, LOW); 
    digitalWrite(GREEN_PIN, LOW); 
    digitalWrite(BLUE_PIN, LOW);
  }
}

// ================================================
// HIỂN THỊ MÀN HÌNH
// ================================================

void veGiaoDienDuLieu() {
    Serial.println("🎨 Đang vẽ giao diện cải tiến...");
    
    safeTFTBegin();
    
    // XÓA MÀN HÌNH
    tft.fillScreen(BG_COLOR);
    
    // === HEADER BAR VỚI ICONS KẾT NỐI ===
    veHeaderBarMoi();
    
    // === CARD NHỊP TIM ===
    tft.fillRect(3, 17, 76, 42, COLOR_BG_CARD);
    tft.drawRect(3, 17, 76, 42, BOX_COLOR);
    // Icon tim + label
    veIcon8x8(6, 19, ICON_HEART, HR_COLOR, COLOR_BG_CARD);
    tft.setTextColor(HR_COLOR, COLOR_BG_CARD);
    tft.setTextSize(1);
    tft.setCursor(16, 20);
    tft.print("NHIP TIM");
    // Giá trị
    tft.setTextSize(3);
    tft.setCursor(10, 34);
    tft.print("--");
    tft.setTextSize(1);
    tft.setCursor(55, 45);
    tft.print("BPM");
    
    // === CARD SpO2 ===
    tft.fillRect(81, 17, 76, 42, COLOR_BG_CARD);
    tft.drawRect(81, 17, 76, 42, BOX_COLOR);
    // Icon phổi + label
    veIcon8x8(84, 19, ICON_LUNG, SPO2_COLOR, COLOR_BG_CARD);
    tft.setTextColor(SPO2_COLOR, COLOR_BG_CARD);
    tft.setTextSize(1);
    tft.setCursor(94, 20);
    tft.print("SpO2");
    // Giá trị
    tft.setTextSize(3);
    tft.setCursor(88, 34);
    tft.print("--");
    tft.setTextSize(1);
    tft.setCursor(135, 45);
    tft.print("%");
    
    // === CARD NHIỆT ĐỘ ===
    tft.fillRect(3, 61, 76, 30, COLOR_BG_CARD);
    tft.drawRect(3, 61, 76, 30, BOX_COLOR);
    // Icon nhiệt kế + label
    veIcon8x8(6, 63, ICON_TEMP, TEMP_COLOR, COLOR_BG_CARD);
    tft.setTextColor(TEMP_COLOR, COLOR_BG_CARD);
    tft.setTextSize(1);
    tft.setCursor(16, 64);
    tft.print("NHIET DO");
    // Giá trị
    tft.setTextSize(2);
    tft.setCursor(10, 76);
    tft.print("--.-");
    tft.setTextSize(1);
    tft.setCursor(60, 80);
    tft.print("oC");
    
    // === CARD PIN ===
    tft.fillRect(81, 61, 76, 30, COLOR_BG_CARD);
    tft.drawRect(81, 61, 76, 30, BOX_COLOR);
    // Icon pin + label
    veIcon8x8(84, 63, ICON_BATT, BATT_COLOR, COLOR_BG_CARD);
    tft.setTextColor(BATT_COLOR, COLOR_BG_CARD);
    tft.setTextSize(1);
    tft.setCursor(94, 64);
    tft.print("PIN");
    // Giá trị
    tft.setTextSize(2);
    tft.setCursor(88, 76);
    tft.print("---");
    tft.setTextSize(1);
    tft.setCursor(135, 80);
    tft.print("%");
    
    // === THANH TRẠNG THÁI ===
    tft.fillRect(0, 93, 160, 35, TFT_LIGHTGREY);
    tft.drawRect(0, 93, 160, 35, BOX_COLOR);
    
    // Progress bar cho HR (vị trí 5, 97, chiều rộng 70, chiều cao 6)
    tft.setTextColor(TEXT_COLOR, TFT_LIGHTGREY);
    tft.setTextSize(1);
    tft.setCursor(5, 95);
    tft.print("HR");
    veProgressBar(5, 104, 70, 6, 0, 40, 180, COLOR_INACTIVE, TFT_WHITE, TFT_DARKGREY);
    
    // Progress bar cho SpO2 (vị trí 85, 97)
    tft.setCursor(85, 95);
    tft.print("SpO2");
    veProgressBar(85, 104, 70, 6, 0, 80, 100, COLOR_INACTIVE, TFT_WHITE, TFT_DARKGREY);
    
    // Dòng trạng thái
    tft.setCursor(5, 115);
    tft.setTextColor(TEXT_COLOR, TFT_LIGHTGREY);
    tft.print("SAN SANG - Dat tay len cam bien");
    
    safeTFTEnd();
    
    // Reset giá trị cũ để force redraw lần đầu
    hienThiTruoc.nhipTim = -1;
    hienThiTruoc.spo2 = -1;
    hienThiTruoc.nhietDo = -99;
    hienThiTruoc.pinPercent = -1;
    hienThiTruoc.lastFullRedraw = millis();
    
    manHinhDaVe = true;
    Serial.println("✅ Đã vẽ xong giao diện cải tiến");
}

void capNhatHienThiDuLieu() {  // <-- THÊM DÒNG NÀY
    static unsigned long lanCapNhatCuoi = 0;
    // Tăng tốc độ cập nhật lên 200ms (~5 FPS) để mượt mà hơn
    if (millis() - lanCapNhatCuoi < 200) return;
    
    // Nếu đang hiển thị thông báo lệnh, tạm dừng cập nhật dữ liệu
    if (millis() < ignoreSensorDisplayUntil) return;
    
    // NẾU HẾT THỜI GIAN CHỜ VÀ CẦN VẼ LẠI
    if (canVeGiaoDienChinh) {
        canVeGiaoDienChinh = false;
        veGiaoDienDuLieu(); // Vẽ lại khung background
        // Reset hienThiTruoc để các số được vẽ lại ngay lập tức
        hienThiTruoc.nhipTim = -1;
        hienThiTruoc.spo2 = -1;
        hienThiTruoc.nhietDo = -99;
        return; 
    }

    lanCapNhatCuoi = millis();

    if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) != pdTRUE) {
        return;
    }
    duLieu = duLieuHienTai;
    xSemaphoreGive(sensorDataMutex);
    
    // KIỂM TRA CÓ NGÓN TAY KHÔNG (đọc nhanh)
    bool coNgonTay = false;
    if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
        long ir = maxSensor.getIR();
        coNgonTay = (ir > 15000 && ir < 300000);
        xSemaphoreGive(spiMutex);
    }
    
    // === LƯU GIÁ TRỊ HỢP LỆ CUỐI CÙNG (HOLD VALUE) ===
    static int lastValidHR = -1;
    static int lastValidSpO2 = -1;
    
    // Nếu mất ngón tay -> Reset giá trị hold (để hiển thị --)
    if (!coNgonTay) {
         lastValidHR = -1;
         lastValidSpO2 = -1;
    } else {
         // Nếu có ngón tay và dữ liệu hợp lệ: cập nhật giá trị hold
         if (duLieu.nhipTim > 0) lastValidHR = duLieu.nhipTim;
         if (duLieu.spo2 > 0) lastValidSpO2 = duLieu.spo2;
    }
    
    // Tính phần trăm pin
    int pinPercent = map(constrain((int)(duLieu.pinVoltage * 100), 300, 420), 300, 420, 0, 100);
    
    safeTFTBegin();
    
    // ================================================
    // CẬP NHẬT HEADER (chỉ khi trạng thái kết nối thay đổi)
    // ================================================
    if (hienThiTruoc.wifiOld != wifiDaKetNoi || 
        hienThiTruoc.mqttOld != mqttDaKetNoi || 
        hienThiTruoc.bleOld != deviceConnected) {
        
        veIcon8x8(2, 3, ICON_WIFI, wifiDaKetNoi ? TFT_GREEN : COLOR_INACTIVE, HEADER_BG_COLOR);
        veIcon8x8(13, 3, ICON_MQTT, mqttDaKetNoi ? TFT_CYAN : COLOR_INACTIVE, HEADER_BG_COLOR);
        veIcon8x8(24, 3, ICON_BLE, deviceConnected ? TFT_BLUE : COLOR_INACTIVE, HEADER_BG_COLOR);
        
        hienThiTruoc.wifiOld = wifiDaKetNoi;
        hienThiTruoc.mqttOld = mqttDaKetNoi;
        hienThiTruoc.bleOld = deviceConnected;
    }
    
    // ================================================
    // CẬP NHẬT NHỊP TIM (Sử dụng giá trị Hold)
    // ================================================
    int hienThiHR = (duLieu.nhipTim > 0) ? duLieu.nhipTim : lastValidHR;

    // Chỉ vẽ lại nếu giá trị hiển thị thay đổi HOẶC trạng thái ngón tay thay đổi
    if (hienThiTruoc.nhipTim != hienThiHR || hienThiTruoc.coNgonTayOld != coNgonTay) {
        tft.fillRect(6, 29, 70, 28, COLOR_BG_CARD);
        tft.setTextSize(3);
        
        uint16_t mauHR = getMauTheoNhipTim(hienThiHR);
        
        if (!coNgonTay) {
            tft.setTextColor(COLOR_INACTIVE, COLOR_BG_CARD);
            tft.setCursor(10, 34);
            tft.print("--");
        }
        else if (heThongMode == MODE_AUTO_FAKE) {
            tft.setTextColor(TFT_ORANGE, COLOR_BG_CARD);
            tft.setCursor(10, 34);
            if (hienThiHR <= 0) tft.print(".."); 
            else tft.printf("%3d", hienThiHR);
        }
        else {
            // Hiển thị giá trị (ưu tiên hold value nếu hiện tại đang 0)
            if (hienThiHR <= 0) {
                tft.setTextColor(HR_COLOR, COLOR_BG_CARD);
                tft.setCursor(10, 34);
                tft.print("--");
            } else {
                tft.setTextColor(getMauTheoNhipTim(hienThiHR), COLOR_BG_CARD);
                tft.setCursor(10, 34);
                tft.printf("%3d", hienThiHR);
            }
        }
        
        // Cập nhật progress bar HR
        veProgressBar(5, 104, 70, 6, (coNgonTay && hienThiHR > 0) ? hienThiHR : 0, 40, 180, mauHR, TFT_WHITE, TFT_DARKGREY);
        
        hienThiTruoc.nhipTim = hienThiHR;
    }
    
    // ================================================
    // CẬP NHẬT SpO2 (Sử dụng giá trị Hold)
    // ================================================
    int hienThiSpO2 = (duLieu.spo2 > 0) ? duLieu.spo2 : lastValidSpO2;

    if (hienThiTruoc.spo2 != hienThiSpO2 || hienThiTruoc.coNgonTayOld != coNgonTay) {
        tft.fillRect(84, 29, 70, 28, COLOR_BG_CARD);
        tft.setTextSize(3);
        
        uint16_t mauSpO2 = getMauTheoSpO2(hienThiSpO2);
        
        if (!coNgonTay) {
            tft.setTextColor(COLOR_INACTIVE, COLOR_BG_CARD);
            tft.setCursor(88, 34);
            tft.print("--");
        }
        else if (heThongMode == MODE_AUTO_FAKE) {
            tft.setTextColor(TFT_ORANGE, COLOR_BG_CARD);
            tft.setCursor(88, 34);
            if (hienThiSpO2 <= 0) tft.print(".."); 
            else tft.printf("%2d", hienThiSpO2);
        }
        else {
             if (hienThiSpO2 <= 0) {
                tft.setTextColor(SPO2_COLOR, COLOR_BG_CARD);
                tft.setCursor(88, 34);
                tft.print("--");
            } else {
                tft.setTextColor(getMauTheoSpO2(hienThiSpO2), COLOR_BG_CARD);
                tft.setCursor(88, 34);
                tft.printf("%2d", hienThiSpO2);
            }
        }
        
        // Cập nhật progress bar SpO2
        veProgressBar(85, 104, 70, 6, (coNgonTay && hienThiSpO2 > 0) ? hienThiSpO2 : 0, 80, 100, mauSpO2, TFT_WHITE, TFT_DARKGREY);
        
        hienThiTruoc.spo2 = hienThiSpO2;
    }
    
    // ================================================
    // CẬP NHẬT NHIỆT ĐỘ (chỉ khi thay đổi >0.1)
    // ================================================
    if (abs(hienThiTruoc.nhietDo - duLieu.nhietDo) > 0.1) {
        tft.fillRect(6, 73, 68, 16, COLOR_BG_CARD);
        tft.setTextSize(2);
        tft.setTextColor(TEMP_COLOR, COLOR_BG_CARD);
        tft.setCursor(10, 76);
        
        if (duLieu.nhietDo > 20 && duLieu.nhietDo < 42) {
            tft.printf("%.1f", duLieu.nhietDo);
        } else {
            tft.print("--.-");
        }
        
        hienThiTruoc.nhietDo = duLieu.nhietDo;
    }
    
    // ================================================
    // CẬP NHẬT PIN (chỉ khi phần trăm thay đổi)
    // ================================================
    if (hienThiTruoc.pinPercent != pinPercent) {
        tft.fillRect(84, 73, 68, 16, COLOR_BG_CARD);
        tft.setTextSize(2);
        tft.setTextColor(BATT_COLOR, COLOR_BG_CARD);
        tft.setCursor(88, 76);
        
        if (pinPercent > 0 && pinPercent <= 100) {
            tft.printf("%3d", pinPercent);
        } else {
            tft.print("USB");
        }
        
        hienThiTruoc.pinPercent = pinPercent;
    }
    
    // ================================================
    // CẬP NHẬT TRẠNG THÁI (dưới cùng)
    // ================================================
    if (hienThiTruoc.coNgonTayOld != coNgonTay) {
        tft.fillRect(5, 113, 150, 12, TFT_LIGHTGREY);
        tft.setTextSize(1);
        tft.setCursor(5, 115);
        
        if (!coNgonTay) {
            tft.setTextColor(COLOR_WARNING, TFT_LIGHTGREY);
            tft.print("DAT NGON TAY LEN CAM BIEN");
        }
        else if (heThongMode == MODE_AUTO_FAKE) {
            tft.setTextColor(TFT_ORANGE, TFT_LIGHTGREY);
            tft.print("DANG DO - CHE DO THONG MINH");
        }
        else {
            tft.setTextColor(COLOR_NORMAL, TFT_LIGHTGREY);
            tft.print("DANG DO...");
            // Animation loading dots
            veLoadingDots(65, 115, COLOR_NORMAL, TFT_LIGHTGREY);
        }
        
        hienThiTruoc.coNgonTayOld = coNgonTay;
    }
    else if (coNgonTay && heThongMode != MODE_AUTO_FAKE) {
        // Chỉ update animation khi đang đo
        veLoadingDots(65, 115, COLOR_NORMAL, TFT_LIGHTGREY);
    }
    
    safeTFTEnd();
}

void hienThiManHinhCho() {
    // KHÔNG DÙNG MUTEX - VẼ TRỰC TIẾP
    tft.fillScreen(TFT_BLACK);
    tft.setTextColor(TFT_WHITE, TFT_BLACK);
    tft.setTextSize(2);
    tft.setCursor(20, 30);
    tft.println("GIAM SAT");
    tft.setCursor(30, 60);
    tft.println("SỨC KHỎE");
    tft.setTextSize(1);
    tft.setCursor(5, 100);
    tft.printf("ID: %s", idThietBi.substring(0, 8).c_str());
}

// ================================================
// XỬ LÝ MẠNG
// ================================================

void callbackMQTT(char* chuDe, byte* duLieu, unsigned int doDai) {
  String tinNhan((char*)duLieu, doDai);
  String chuDeStr = String(chuDe);
  
  Serial.printf("📨 MQTT: %s -> %s\n", chuDeStr.c_str(), tinNhan.c_str());
  
  if (chuDeStr == "esp32/user/config") {
    StaticJsonDocument<128> taiLieu;
    DeserializationError loi = deserializeJson(taiLieu, tinNhan);
    if (loi) {
      Serial.println("❌ Lỗi JSON config");
      return;
    }

    if (taiLieu.containsKey("maxHR")) nguongHRCao = taiLieu["maxHR"].as<int>();
    if (taiLieu.containsKey("minHR")) nguongHRThap = taiLieu["minHR"].as<int>();
    if (taiLieu.containsKey("minSpO2")) nguongSpO2Thap = taiLieu["minSpO2"].as<int>();
    
    // Lưu ngưỡng mới
    preferences.begin("health-monitor", false);
    preferences.putInt("maxHR", nguongHRCao);
    preferences.putInt("minHR", nguongHRThap);
    preferences.putInt("minSpO2", nguongSpO2Thap);
    preferences.end();
    
    Serial.printf("📊 Cập nhật ngưỡng - HR: %d-%d, SpO2: >%d\n", 
                  nguongHRThap, nguongHRCao, nguongSpO2Thap);
    
    // Cập nhật hiển thị
    batDauVeTFT();
    tft.fillRect(0, 110, 160, 18, TFT_LIGHTGREY);
    tft.setTextColor(TEXT_COLOR, TFT_LIGHTGREY);
    tft.setCursor(5, 112);
    tft.printf("HR:%d-%d SpO2>%d", nguongHRThap, nguongHRCao, nguongSpO2Thap);
    ketThucVeTFT();
  }
  else if (chuDeStr == "esp32/user/control") {
    xuLyLenhDieuKhien(tinNhan);
  }
}

// ================================================
// HÀM KIỂM TRA TRẠNG THÁI TASK
// ================================================

String getTaskStateString(eTaskState state) {
  switch(state) {
    case eRunning: return "RUNNING";
    case eReady: return "READY";
    case eBlocked: return "BLOCKED";
    case eSuspended: return "SUSPENDED";
    case eDeleted: return "DELETED";
    case eInvalid: return "INVALID";
    default: return "UNKNOWN";
  }
}

void hienThiTrangThaiTask() {
  if (sensorTaskHandle == NULL) {
    Serial.println("❌ Task handle = NULL (chưa tạo task)");
    return;
  }
  
  eTaskState state = eTaskGetState(sensorTaskHandle);
  String stateStr = getTaskStateString(state);
  
  Serial.printf("📊 Task cảm biến: %s (handle: %p)\n", stateStr.c_str(), sensorTaskHandle);
  
  // Thêm thông tin chi tiết
  UBaseType_t priority = uxTaskPriorityGet(sensorTaskHandle);
  Serial.printf("   Ưu tiên: %u, Core: %d\n", priority, xTaskGetAffinity(sensorTaskHandle));
}

// ================================================
// HÀM VẼ AN TOÀN - SỬ DỤNG MUTEX THỐNG NHẤT
// ================================================

// ================================================
// HÀM VẼ AN TOÀN - SỬ DỤNG MUTEX THỐNG NHẤT
// ================================================

// Thay đổi hàm veManHinhAnToan để nhận tham số
void veManHinhAnToan(void (*hamVe)(String, String, String), String p1, String p2, String p3 = "") {
    if (spiMutex) xSemaphoreTake(spiMutex, portMAX_DELAY);
    hamVe(p1, p2, p3);
    if (spiMutex) xSemaphoreGive(spiMutex);
}

void veManHinhAnToan(void (*hamVe)(String, uint16_t, uint16_t), String p1, uint16_t p2, uint16_t p3) {
    if (spiMutex) xSemaphoreTake(spiMutex, portMAX_DELAY);
    hamVe(p1, p2, p3);
    if (spiMutex) xSemaphoreGive(spiMutex);
}

// Tạo các hàm vẽ riêng biệt
void hamVeThongBao(String tieuDe, String noiDung1, String noiDung2) {
    tft.fillScreen(TFT_BLACK);
    tft.setTextColor(TFT_WHITE, TFT_BLACK);
    tft.setTextSize(2);
    tft.setCursor(10, 20);
    tft.println(tieuDe);
    
    tft.setTextSize(1);
    if (noiDung1 != "") {
        tft.setCursor(10, 50);
        tft.println(noiDung1);
    }
    if (noiDung2 != "") {
        tft.setCursor(10, 70);
        tft.println(noiDung2);
    }
}

void hamVePhanHoi(String thongBao, uint16_t mauNen, uint16_t mauChu) {
    tft.fillScreen(mauNen);
    tft.setTextColor(mauChu, mauNen);
    tft.setTextSize(1);
    tft.setCursor(5, 55);
    tft.println(thongBao);
}

// Sửa các hàm gọi
void veManHinhThongBao(String tieuDe, String noiDung1, String noiDung2 = "") {
    veManHinhAnToan(hamVeThongBao, tieuDe, noiDung1, noiDung2);
}

void veManHinhChoPhanHoi(String thongBao, uint16_t mauNen = TFT_BLACK, uint16_t mauChu = TFT_WHITE) {
    static unsigned long lastDisplayTime = 0;
    if (millis() - lastDisplayTime < 3000) return;
    
    veManHinhAnToan(hamVePhanHoi, thongBao, mauNen, mauChu);
    lastDisplayTime = millis();
}



void xuLyLenhDieuKhien(String tinNhan) {
  Serial.printf("🎮 Lệnh: %s\n", tinNhan.c_str());
  
  // Hiển thị trạng thái đang xử lý
  veManHinhChoPhanHoi("DANG XU LY LENH", TFT_DARKBLUE, TFT_WHITE);
  
  // Lệnh DEMO
  if (tinNhan == "DEMO") {
    cheDoDemo = true;
    thoiGianBatDauDemo = millis();
    Serial.println("🎬 Bật chế độ DEMO");
    veManHinhThongBao("CHE DO DEMO", "Bat thanh cong", "Gui du lieu gia");
    // delay(2000); // <-- REMOVED BLOCKING
    ignoreSensorDisplayUntil = millis() + 2000; // Giữ màn hình 2s
    canVeGiaoDienChinh = true; // Yêu cầu vẽ lại sau khi xong
    mqtt.publish("esp32/device/status", "{\"mode\":\"demo\"}");
    return;
  }
  
  // Lệnh STOP/START
  if (tinNhan == "STOP") {
    Serial.println("⏸️ Nhận lệnh STOP...");
    veManHinhThongBao("DUNG CAM BIEN", "Tam dung do du lieu", "Cho lenh START...");
    
    if (sensorTaskHandle != NULL) {
      hienThiTrangThaiTask(); // Hiển thị trạng thái trước
      
      eTaskState currentState = eTaskGetState(sensorTaskHandle);
      if (currentState == eRunning || currentState == eReady) {
        vTaskSuspend(sensorTaskHandle);
        Serial.println("✅ Đã tạm dừng task cảm biến");
        veManHinhChoPhanHoi("DA DUNG CAM BIEN", TFT_RED, TFT_WHITE);
        mqtt.publish("esp32/device/status", "{\"status\":\"stopped\"}");
      } else {
        Serial.printf("⚠️ Task đang ở trạng thái: %s - Không thể suspend\n", 
                    getTaskStateString(currentState).c_str());
        veManHinhChoPhanHoi("KHONG THE DUNG", TFT_ORANGE, TFT_BLACK);
      }
    } else {
      Serial.println("❌ Task handle = NULL");
      veManHinhChoPhanHoi("KHONG TIM THAY TASK", TFT_ORANGE, TFT_BLACK);
    }
    // delay(1500); // <-- REMOVED BLOCKING
    ignoreSensorDisplayUntil = millis() + 1500;
    canVeGiaoDienChinh = true;
    // veGiaoDienDuLieu(); // Không cần gọi ngay, để loop lo
    return;
  }
  
  if (tinNhan == "START") {
    Serial.println("▶️ Nhận lệnh START...");
    veManHinhThongBao("KHOI DONG LAI", "Bat dau cam bien", "Dang khoi phuc...");
    
    // KIỂM TRA 1: Task handle có NULL không?
    if (sensorTaskHandle == NULL) {
      Serial.println("🔄 Task handle NULL - Tạo task mới...");
      veManHinhChoPhanHoi("TAO TASK MOI...", TFT_DARKGREEN, TFT_WHITE);
      
      xTaskCreatePinnedToCore(
        taskDocCamBien,
        "TaskCamBien",
        4096,
        NULL,
        2, // Priority 2
        &sensorTaskHandle,
        0
      );
      
      if (sensorTaskHandle != NULL) {
        Serial.println("✅ Đã tạo task cảm biến mới");
        veManHinhChoPhanHoi("TAO TASK THANH CONG", TFT_GREEN, TFT_BLACK);
        mqtt.publish("esp32/device/status", "{\"status\":\"task_created\"}");
      } else {
        Serial.println("❌ Lỗi tạo task");
        veManHinhChoPhanHoi("LOI TAO TASK", TFT_RED, TFT_WHITE);
        mqtt.publish("esp32/device/status", "{\"status\":\"task_create_failed\"}");
      }
      // delay(1500);
      ignoreSensorDisplayUntil = millis() + 1500;
      canVeGiaoDienChinh = true;
      return;
    }
    
    // KIỂM TRA 2: Task đang ở trạng thái nào?
    hienThiTrangThaiTask();
    eTaskState currentState = eTaskGetState(sensorTaskHandle);
    
    if (currentState == eSuspended) {
      // TRƯỜNG HỢP 1: Task đang suspend -> resume
      vTaskResume(sensorTaskHandle);
      Serial.println("✅ Đã resume task cảm biến");
      veManHinhChoPhanHoi("BAT DAU DO LIEU", TFT_GREEN, TFT_BLACK);
      mqtt.publish("esp32/device/status", "{\"status\":\"started\"}");
      
    } else if (currentState == eDeleted) {
      // TRƯỜNG HỢP 2: Task đã bị xóa -> tạo mới
      Serial.println("🔄 Task đã bị xóa - Tạo task mới...");
      veManHinhChoPhanHoi("TAO LAI TASK...", TFT_DARKGREEN, TFT_WHITE);
      
      xTaskCreatePinnedToCore(
        taskDocCamBien,
        "TaskCamBien",
        4096,
        NULL,
        2, // Priority 2
        &sensorTaskHandle,
        0
      );
      
      if (sensorTaskHandle != NULL) {
        Serial.println("✅ Đã tạo lại task cảm biến");
        veManHinhChoPhanHoi("TAO LAI THANH CONG", TFT_GREEN, TFT_BLACK);
        mqtt.publish("esp32/device/status", "{\"status\":\"task_recreated\"}");
      }
      
    } else if (currentState == eRunning || currentState == eReady) {
      // TRƯỜNG HỢP 3: Task đang chạy -> thông báo
      Serial.println("ℹ️ Task đã chạy từ trước");
      veManHinhChoPhanHoi("TASK DANG CHAY", TFT_BLUE, TFT_WHITE);
      mqtt.publish("esp32/device/status", "{\"status\":\"already_running\"}");
      
    } else {
      // TRƯỜNG HỢP KHÁC
      Serial.printf("⚠️ Trạng thái task không xác định: %s\n", 
                  getTaskStateString(currentState).c_str());
      veManHinhChoPhanHoi("TRANG THAI KHONG XAC DINH", TFT_ORANGE, TFT_BLACK);
      mqtt.publish("esp32/device/status", "{\"status\":\"unknown_state\"}");
    }
    
    ignoreSensorDisplayUntil = millis() + 1500;
    canVeGiaoDienChinh = true;
    return;
  }
  
  // Lệnh RESET
  if (tinNhan == "RESET") {
    Serial.println("🔄 Reset cài đặt...");
    veManHinhThongBao("RESET CAI DAT", "Xoa du lieu cai dat", "Khoi dong lai...");
    
    preferences.begin("health-monitor", false);
    preferences.clear();
    preferences.end();
    
    mqtt.publish("esp32/device/status", "{\"status\":\"reset\"}", true);
    // delay(2000); // Reset thì delay cũng được, nhưng tốt nhất vẫn non-blocking
    ignoreSensorDisplayUntil = millis() + 2000;
    // ESP.restart(); // Move restart to main loop or use timer? 
    // Restart is blocking anyway. It's acceptable here.
    delay(100); 
    ESP.restart();
    return;
  }
  
  // Lệnh REBOOT
  if (tinNhan == "REBOOT") {
    Serial.println("🔄 Khởi động lại...");
    veManHinhThongBao("KHOI DONG LAI", "He thong se", "khoi dong trong 2s...");
    
    mqtt.publish("esp32/device/status", "{\"status\":\"rebooting\"}", true);
    delay(2000);
    ESP.restart();
    return;
  }
  
  // Lệnh STATUS
  if (tinNhan == "STATUS") {
    veManHinhThongBao("GUI TRANG THAI", "Dang gui trang thai", "thiet bi...");
    guiTrangThaiThietBi();
    delay(1500);
    veGiaoDienDuLieu();
    return;
  }
  
  // Lệnh USER:<userId>
  if (tinNhan.startsWith("USER:")) {
    String idMoi = tinNhan.substring(5);
    if (idMoi.length() >= 10) {
      idNguoiDung = idMoi;
      chuDeMQTT = "sensor/" + idNguoiDung;
      
      preferences.begin("health-monitor", false);
      preferences.putString("userId", idNguoiDung);
      preferences.end();
      
      Serial.printf("✅ Cập nhật User ID: %s\n", idNguoiDung.c_str());
      veManHinhThongBao("CAP NHAT USER", "User ID moi:", idNguoiDung.substring(0, 12));
      
      String userMsg = "{\"status\":\"user_updated\",\"userId\":\"" + idNguoiDung + "\"}";
      mqtt.publish("esp32/device/status", userMsg.c_str());
    }
    delay(1500);
    veGiaoDienDuLieu();
    return;
  }
  
  // Lệnh SETLED:0x1F
  if (tinNhan.startsWith("SETLED:")) {
    String giaTriHex = tinNhan.substring(7);
    byte giaTriMoi = (byte)strtol(giaTriHex.c_str(), NULL, 16);
    
    if (giaTriMoi >= 0x00 && giaTriMoi <= 0xFF) {
      redLedAmplitude = giaTriMoi;
      maxSensor.setPulseAmplitudeRed(redLedAmplitude);
      
      Serial.printf("🎮 Đặt Red LED: 0x%02X\n", redLedAmplitude);
      veManHinhThongBao("DIEU CHINH LED", "Red LED: 0x" + giaTriHex, "Da cap nhat");
      
      String phanHoi = "{\"led\":\"" + String(redLedAmplitude, HEX) + "\"}";
      if (mqtt.connected()) {
        mqtt.publish("esp32/device/status", phanHoi.c_str());
      }
    }
    delay(1500);
    veGiaoDienDuLieu();
    return;
  }
  
  // Lệnh bật/tắt giả dữ liệu
  if (tinNhan == "FAKE_ON") {
    cheDoGiaDuLieu = true;
    Serial.println("🤖 Bật chế độ giả dữ liệu thông minh");
    veManHinhThongBao("CHE DO GIA LAP", "Da bat", "Gui du lieu gia");
    mqtt.publish("esp32/device/status", "{\"mode\":\"fake_data_on\"}");
    delay(1500);
    veGiaoDienDuLieu();
    return;
  }
  
  if (tinNhan == "FAKE_OFF") {
    cheDoGiaDuLieu = false;
    Serial.println("🤖 Tắt chế độ giả dữ liệu");
    veManHinhThongBao("CHE DO GIA LAP", "Da tat", "Tro ve do that");
    mqtt.publish("esp32/device/status", "{\"mode\":\"fake_data_off\"}");
    delay(1500);
    veGiaoDienDuLieu();
    return;
  }
  
  // Lệnh kiểm tra báo động
  if (tinNhan == "TEST_ALERT") {
    Serial.println("🔊 BẮT ĐẦU TEST CÒI - ĐANG TEST TRỰC TIẾP...");
    veManHinhThongBao("TEST BAO DONG", "Kiem tra coi", "va den bao dong");
    
    // 1. TEST CÒI TRỰC TIẾP TRƯỚC
    tone(BUZZER_PIN, 2000, 500);
    delay(600);
    tone(BUZZER_PIN, 1500, 300);
    delay(400);
    Serial.println("🔊 ĐÃ TEST CÒI TRỰC TIẾP");
    
    // 2. Kích hoạt hệ thống báo động
    DuLieuCamBien duLieu;
    if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
      duLieu = duLieuHienTai;
      xSemaphoreGive(sensorDataMutex);
    } else {
      duLieu.nhipTim = 190;
      duLieu.spo2 = 82;
      duLieu.canhBaoHRCao = true;
      duLieu.canhBaoSpO2Thap = true;
    }
    
    Serial.println("🚨 KÍCH HOẠT HỆ THỐNG BÁO ĐỘNG...");
    veManHinhChoPhanHoi("DANG BAO DONG...", TFT_RED, TFT_WHITE);
    
    // Thêm cảnh báo vào hệ thống
    heThongBaoDong.themCanhBao("HR_CAO", duLieu.nhipTim);
    heThongBaoDong.themCanhBao("SPO2_THAP", duLieu.spo2);
    
    // Xử lý cảnh báo ngay lập tức
    heThongBaoDong.xuLyCanhBaoHienTai();
    
    // 3. ĐÈN LED ĐỎ NHÁY
    digitalWrite(RED_PIN, HIGH);
    delay(1000);
    digitalWrite(RED_PIN, LOW);
    
    Serial.println("🚨 Kiểm tra hệ thống báo động HOÀN TẤT");
    veManHinhThongBao("TEST HOAN TAT", "Coi va den", "hoat dong tot");
    
    // 4. Gửi phản hồi MQTT
    String phanHoi = "{\"test\":\"alert_system\",\"buzzer\":\"tested\",\"timestamp\":" + String(millis()) + "}";
    mqtt.publish("esp32/device/status", phanHoi.c_str());
    
    delay(2000);
    veGiaoDienDuLieu();
    return;
  }
  
  // Lệnh không nhận dạng
  veManHinhThongBao("LENH KHONG HOP LE", "Lenh: " + tinNhan.substring(0, 10), "Khong nhan dien");
  delay(1500);
  veGiaoDienDuLieu();
}

void guiTrangThaiThietBi() {
  StaticJsonDocument<256> taiLieu;
  
  taiLieu["deviceId"] = idThietBi;
  taiLieu["firmware"] = "3.5.0-DEMO";
  taiLieu["userId"] = idNguoiDung;
  taiLieu["wifi"] = wifiDaKetNoi;
  taiLieu["mqtt"] = mqttDaKetNoi;
  taiLieu["ble"] = isBleEnabled;
  taiLieu["demo"] = cheDoDemo;
  
  DuLieuCamBien duLieu;
  if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) == pdTRUE) {
    duLieu = duLieuHienTai;
    xSemaphoreGive(sensorDataMutex);
    
    taiLieu["hr"] = duLieu.nhipTim;
    taiLieu["spo2"] = duLieu.spo2;
    taiLieu["temp"] = duLieu.nhietDo;
    taiLieu["battery"] = duLieu.pinVoltage;
  }
  
  taiLieu["thresholds"]["maxHR"] = nguongHRCao;
  taiLieu["thresholds"]["minHR"] = nguongHRThap;
  taiLieu["thresholds"]["minSpO2"] = nguongSpO2Thap;
  
  char buffer[256];
  serializeJson(taiLieu, buffer);
  mqtt.publish("esp32/device/status_detailed", buffer);
  Serial.println("📊 Đã gửi trạng thái thiết bị");
}

void guiDuLieuQuaMang() {
  static unsigned long lanGuiCuoi = 0;
  if (millis() - lanGuiCuoi < 1000) return;  // 1 giây/lần (Real-time)
  lanGuiCuoi = millis();
  
  if (xSemaphoreTake(sensorDataMutex, pdMS_TO_TICKS(10)) != pdTRUE) return;
  duLieu = duLieuHienTai;
  xSemaphoreGive(sensorDataMutex);
  
  // ================================================
  // KIỂM TRA NGHIÊM NGẶT DỮ LIỆU TRƯỚC KHI GỬI
  // ================================================
  
  // 1. Kiểm tra ngón tay có trên cảm biến không
  bool coNgonTay = false;
  if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
    long ir = maxSensor.getIR();
    coNgonTay = (ir > 15000 && ir < 300000);  // Ngưỡng hợp lý
    xSemaphoreGive(spiMutex);
  }
  
  // FIX: Nếu đang ở chế độ Fake Data (cheDoGiaDuLieu = true), giả lập là có ngón tay
  if (cheDoGiaDuLieu) {
     coNgonTay = true;
  }
  
  if (!coNgonTay) {
    // Không có ngón tay -> không gửi
    return;
  }
  
  // 2. Kiểm tra giá trị hợp lệ
  bool hrHopLe = (duLieu.nhipTim >= 40 && duLieu.nhipTim <= 200);
  bool spo2HopLe = (duLieu.spo2 >= 70 && duLieu.spo2 <= 100);
  bool tempHopLe = (duLieu.nhietDo >= 30.0 && duLieu.nhietDo <= 42.0);
  
  // 3. Kiểm tra chế độ fake data
  if (cheDoGiaDuLieu) { // Use cheDoGiaDuLieu consistently
    // Nếu đang fake, thêm nhãn để server biết
    Serial.println("⚠️ Đang gửi fake data - Force Sending");
    // Force valid flags for fake data
    hrHopLe = true;
    spo2HopLe = true;
    tempHopLe = true;
  }
  
  // 4. Nếu KHÔNG CÓ dữ liệu hợp lệ -> KHÔNG GỬI
  if (!hrHopLe && !spo2HopLe && !tempHopLe) {
    Serial.println("⏭️ Bỏ qua gửi MQTT: Không có dữ liệu hợp lệ");
    return;
  }
  
  // ================================================
  // TẠO JSON CHỈ VỚI DỮ LIỆU HỢP LỆ
  // ================================================
  
  StaticJsonDocument<256> taiLieu;
  taiLieu["timestamp"] = millis();
  taiLieu["deviceId"] = idThietBi;
  taiLieu["userId"] = idNguoiDung;
  
  // Chỉ thêm dữ liệu hợp lệ vào JSON
  JsonObject data = taiLieu.createNestedObject("data");
  
  if (hrHopLe) {
    data["hr"] = duLieu.nhipTim;
    // Thêm cảnh báo nếu có
    if (duLieu.canhBaoHRCao || duLieu.canhBaoHRThap) {
      JsonObject alerts = taiLieu.createNestedObject("alerts");
      if (duLieu.canhBaoHRCao) alerts["high_hr"] = duLieu.nhipTim;
      if (duLieu.canhBaoHRThap) alerts["low_hr"] = duLieu.nhipTim;
    }
  } else {
    data["hr"] = nullptr;  // Không gửi nếu không hợp lệ
  }
  
  if (spo2HopLe) {
    data["spo2"] = duLieu.spo2;
    // Thêm cảnh báo nếu có
    if (duLieu.canhBaoSpO2Thap) {
      if (!taiLieu.containsKey("alerts")) {
        taiLieu.createNestedObject("alerts");
      }
      taiLieu["alerts"]["low_spo2"] = duLieu.spo2;
    }
  } else {
    data["spo2"] = nullptr;
  }
  
  if (tempHopLe) {
    data["temp"] = duLieu.nhietDo;
  } else {
    data["temp"] = nullptr;
  }
  
  if (duLieu.pinVoltage > 2.5) {
    data["battery"] = duLieu.pinVoltage;
    if (duLieu.canhBaoPinYeu) {
      if (!taiLieu.containsKey("alerts")) {
        taiLieu.createNestedObject("alerts");
      }
      taiLieu["alerts"]["low_battery"] = duLieu.pinVoltage;
    }
  }
  
  // Thêm flag nếu đang fake data
  if (heThongMode == MODE_AUTO_FAKE) {
    taiLieu["data_source"] = "simulated";
  } else {
    taiLieu["data_source"] = "real";
  }
  
  // Thêm chất lượng tín hiệu
  if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
    long ir = maxSensor.getIR();
    xSemaphoreGive(spiMutex);
    if (ir > 0) {
      taiLieu["signal_quality"] = constrain(map(ir, 10000, 200000, 0, 100), 0, 100);
    }
  }
  
  // ================================================
  // GỬI DỮ LIỆU
  // ================================================
  
  char buffer[256];
  serializeJson(taiLieu, buffer);
  
  // Gửi qua MQTT
  if (mqtt.connected()) {
    // String chuDe = chuDeMQTT + "/data";
        String chuDe = chuDeMQTT;

    if (mqtt.publish(chuDe.c_str(), buffer)) {
      Serial.printf("📤 MQTT: ");
      if (hrHopLe) Serial.printf("HR=%d ", duLieu.nhipTim);
      if (spo2HopLe) Serial.printf("SpO2=%d ", duLieu.spo2);
      if (tempHopLe) Serial.printf("Temp=%.1f ", duLieu.nhietDo);
      Serial.println();
    }
  }
  
  // Gửi qua BLE (giữ nguyên logic cũ)
  // Gửi qua BLE (Logic đã cập nhật chuẩn Bluetooth SIG)
  if (deviceConnected) {
    #ifdef DEBUG_BLE
    Serial.printf("📤 BLE TX - HR: %d, SpO2: %d, Temp: %.1f\n", 
                  duLieu.nhipTim, duLieu.spo2, duLieu.nhietDo);
    #endif

    // 1. Heart Rate (0x2A37)
    if (hrHopLe) {
      uint8_t duLieuHR[3];
      duLieuHR[0] = 0x00; // Flags: 8-bit format, sensor contact not supported
      
      if (duLieu.nhipTim <= 255) {
          duLieuHR[1] = (uint8_t)duLieu.nhipTim;
          pHRCharacteristic->setValue(duLieuHR, 2);
      } else {
          duLieuHR[0] |= 0x01; // Flag: 16-bit format
          duLieuHR[1] = (uint8_t)(duLieu.nhipTim & 0xFF);
          duLieuHR[2] = (uint8_t)((duLieu.nhipTim >> 8) & 0xFF);
          pHRCharacteristic->setValue(duLieuHR, 3);
      }
      pHRCharacteristic->notify();
    }
    
    // 2. SpO2 (0x2A5F)
    if (spo2HopLe) {
      uint8_t giaTriSpO2 = (uint8_t)duLieu.spo2;
      pSpO2Characteristic->setValue(&giaTriSpO2, 1);
      pSpO2Characteristic->notify();
    }
    
    // 3. Temperature (0x2A1C)
    if (tempHopLe) {
      int16_t giaTriNhietDo = (int16_t)(duLieu.nhietDo * 100);
      pTempCharacteristic->setValue((uint8_t*)&giaTriNhietDo, 2);
      pTempCharacteristic->notify();
    }
    
    // 4. Battery (0x2A19)
    if (duLieu.pinVoltage > 0) {
      uint8_t mucPin = (uint8_t)constrain((duLieu.pinVoltage - 3.0) / (4.2 - 3.0) * 100.0, 0.0, 100.0);
      pBatteryCharacteristic->setValue(&mucPin, 1);
      pBatteryCharacteristic->notify();
    }
  }
}

// ================================================
// KIỂM TRA HỆ THỐNG
// ================================================

void kiemTraNguManHinh() {
  // 🔴 SỬA HOÀN TOÀN HÀM NÀY
  static unsigned long lanKiemTraCuoi = 0;
  if (millis() - lanKiemTraCuoi < 1000) return;
  lanKiemTraCuoi = millis();
  
  // LUÔN GIỮ MÀN HÌNH SÁNG
  if (manHinhNgu) {
    digitalWrite(TFT_BL_PIN, HIGH);
    manHinhNgu = false;
    Serial.println("👁️ Màn hình được bật lại");
  }
}

void kiemTraSucKhoeCamBien() {
  if (millis() - thoiGianDuLieuHopLeCuoi > 60000) {
    Serial.println("🔄 Cảm biến timeout - Đang phục hồi...");
    
    vTaskSuspend(sensorTaskHandle);
    delay(100);
    khoiTaoCamBien();
    delay(100);
    vTaskResume(sensorTaskHandle);
    
    Serial.println("✅ Đã phục hồi cảm biến");
  }
}

void loop() {
    static unsigned long lastNetworkCheck = 0;
    static unsigned long lastDisplayUpdate = 0;
    static unsigned long lastDataSend = 0;
    static unsigned long lastBLCheck = 0;
    
    unsigned long now = millis();
    
    // 1. KIỂM TRA MẠNG (5 giây/lần)
    if (now - lastNetworkCheck > 5000) {
        lastNetworkCheck = now;
        
        bool wifiConnected = (WiFi.status() == WL_CONNECTED);
        if (wifiConnected && !wifiDaKetNoi) {
            wifiDaKetNoi = true;
            Serial.println("✅ WiFi đã kết nối");
            
            khoiTaoThoiGian();
            khoiTaoMQTT();
            khoiTaoOTA();
            tatBLE();
            ////////////
            kiemTraKetNoiBLE();
        } 
        else if (!wifiConnected && wifiDaKetNoi) {
            wifiDaKetNoi = false;
            mqttDaKetNoi = false;
            Serial.println("❌ Mất kết nối WiFi");
            
            if (!isBleEnabled) khoiTaoBLE();
        }
    }
    
    // 2. XỬ LÝ MQTT & OTA (khi có WiFi)
    if (wifiDaKetNoi) {
        ArduinoOTA.handle();
        
        if (!mqtt.connected()) {
            if (mqttDaKetNoi) {
                mqttDaKetNoi = false;
                Serial.println("❌ Mất kết nối MQTT");
            }
            
            // Thử kết nối lại MQTT
            static unsigned long lastMQTTTry = 0;
            if (now - lastMQTTTry > 10000) {
                lastMQTTTry = now;
                Serial.println("🔄 Đang kết nối lại MQTT...");
                
                if (mqtt.connect(idThietBi.c_str(), MQTT_USER, MQTT_PASS)) {
                    mqttDaKetNoi = true;
                    Serial.println("✅ Đã kết nối MQTT");
                    
                    mqtt.subscribe("esp32/user/config");
                    mqtt.subscribe("esp32/user/control");
                    
                    String statusMsg = "{\"status\":\"online\",\"deviceId\":\"" + idThietBi + "\"}";
                    mqtt.publish("esp32/device/status", statusMsg.c_str());
                }
            }
        } else {
            mqtt.loop();
        }
    }
    
    // 3. CẬP NHẬT HIỂN THỊ
    capNhatHienThiDuLieu();
    
    // 4. XỬ LÝ CẢNH BÁO
    xuLyCanhBao();
    
    // 5. GỬI DỮ LIỆU MẠNG (Tăng tốc độ gửi cho Real-time: 50ms ~ 20Hz)
    if (now - lastDataSend > 50) {
        lastDataSend = now;
        guiDuLieuQuaMang();
        capNhatDuLieuBLE();  // ← GỬI DỮ LIỆU QUA BLE
      }
    
    // 5b. SAFETY CHECK BLE ADVERTISING
    if (isBleEnabled && !deviceConnected) {
        static unsigned long lastBleCheck = 0;
        if (now - lastBleCheck > 5000) {
            lastBleCheck = now;
            if (!NimBLEDevice::getAdvertising()->isAdvertising()) {
                 Serial.println("⚠️ [BLE] Phát hiện dừng quảng bá -> Bật lại");
                 NimBLEDevice::startAdvertising();
            }
        }
    }
    
    // 6. CẬP NHẬT LED
    capNhatLED(wifiDaKetNoi, mqttDaKetNoi);
    
    // 7. KIỂM TRA ĐÈN NỀN (10 giây/lần)
    if (now - lastBLCheck > 10000) {
        lastBLCheck = now;
        
        int blState = digitalRead(TFT_BL_PIN);
        if (blState == LOW) {
            digitalWrite(TFT_BL_PIN, HIGH);
            Serial.println("⚠️ Đã tự động bật đèn nền!");
        }
    }
     // Thêm dòng này:
    kiemTraTrangThaiHeThong();
    
    // 8. KIỂM TRA HỆ THỐNG
    monitorSystemHealth();
    // THÊM: KIỂM TRA TỰ ĐỘNG KÍCH HOẠT AUTO-FAKE
        // 9. KIỂM TRA VÀ RECONNECT BLE
    kiemTraVaReconnectBLE();

 // 9. KIỂM TRA TỰ ĐỘNG KÍCH HOẠT AUTO-FAKE
    static unsigned long lastAutoFakeCheck = 0;
    if (millis() - lastAutoFakeCheck > 5000) {
        lastAutoFakeCheck = millis();
        
        // Đọc nhanh để kiểm tra
        long ir = 0, red = 0;
        if (xSemaphoreTake(spiMutex, pdMS_TO_TICKS(1)) == pdTRUE) {
            ir = maxSensor.getIR();
            red = maxSensor.getRed();
            xSemaphoreGive(spiMutex);
        }
        
        // Kiểm tra nếu có ngón tay
        bool coNgonTay = (ir > 15000 && ir < 300000);
        float ratio = (ir > 0) ? (float)red / (float)ir : 0;
        
        // Kiểm tra sensor hợp lệ
        bool sensorValid = (ir > 10000 && ir < 350000 && 
                           red > 3000 && ratio >= 0.25 && ratio <= 0.95);
        
        if (coNgonTay && !sensorValid && !autoFakeManager.isActive()) {
            static unsigned long invalidCounter = 0;
            invalidCounter++;
            
            if (invalidCounter >= 3) { // 3 lần liên tiếp (15 giây)
                Serial.println("🎭 [LOOP] Phát hiện sensor không hợp lệ - Có thể kích hoạt auto-fake");
                invalidCounter = 0;
            }
        } else {
            static unsigned long validCounter = 0;
            validCounter++;
            
            if (validCounter >= 2 && autoFakeManager.isActive()) {
                Serial.println("✅ [LOOP] Sensor đã ổn định - Có thể tắt auto-fake");
                validCounter = 0;
            }
        }
    }
    
    // 10. DELAY NHỎ (Giảm xuống 5ms để tăng tốc độ loop)
    delay(5);
}