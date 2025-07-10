// File: esp32_health_monitor.ino (main file)
// Only contains setup() and loop()

#include "globals.h"
#include "sensor_reading.h"
#include "mqtt_handler.h"
#include "display_chart.h"
#include "alerts_logic.h"

void setup() {
  Serial.begin(115200);
  initRGBLed();
  initSensors();
  initDisplay();
  initWiFi();
  initMQTT();
}

void loop() {
  if (!client.connected()) reconnectMQTT();
  client.loop();

  if (!isMeasuring) return;

  readGPS();
  readMPU();
  readMLX();
  readMAX30102();

  updateBuffers();
  displayChart();
  alertLED();
  printSerial();
  publishMQTT();

  delay(200);
}
