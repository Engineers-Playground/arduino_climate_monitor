#include "GyverTM1637.h"
#include <Adafruit_SHT31.h>
#include <Wire.h>
#include <SPI.h>
#include <SD.h>
#include <RtcDS1302.h>

// ================= ПИНЫ ДИСПЛЕЕВ =================
#define DISP_AIR_DIO   3
#define DISP_AIR_CLK   2
#define DISP_HUM_DIO   5
#define DISP_HUM_CLK   4
#define DISP_WALL_DIO  7
#define DISP_WALL_CLK  6

// ================= ПИНЫ RTC DS1302 =================
#define DS1302_DAT_PIN A0
#define DS1302_CLK_PIN A1
#define DS1302_RST_PIN A2

// ================= ПИНЫ SD-КАРТЫ =================
const int SD_CHIP_SELECT = 10;

// ================= ПИН СВЕТОДИОДА =================
#define LED_PIN A3

// ================= ИНТЕРВАЛ ИЗМЕРЕНИЙ =================
const unsigned long MEASURE_INTERVAL = 1000UL; // 10 минут = 600 000 мс
unsigned long lastMeasureTime = 0;

// ================= ОБЪЕКТЫ =================
Adafruit_SHT31 sht30 = Adafruit_SHT31();
GyverTM1637 disp_air(DISP_AIR_CLK, DISP_AIR_DIO);
GyverTM1637 disp_hum(DISP_HUM_CLK, DISP_HUM_DIO);
GyverTM1637 disp_wall(DISP_WALL_CLK, DISP_WALL_DIO);

ThreeWire myWire(DS1302_DAT_PIN, DS1302_CLK_PIN, DS1302_RST_PIN);
RtcDS1302<ThreeWire> Rtc(myWire);

// ================= AIT1001 (НАПРЯМУЮ) =================
const uint8_t AIT1001_ADDR = 0x0A;
const uint8_t AIT1001_REG_TOBJ = 0x01;

float readAIT1001ObjectTemp() {
  Wire.beginTransmission(AIT1001_ADDR);
  Wire.write(AIT1001_REG_TOBJ);
  if (Wire.endTransmission() != 0) return NAN;

  if (Wire.requestFrom(AIT1001_ADDR, (uint8_t)2) != 2) return NAN;

  int16_t raw = (Wire.read() << 8) | Wire.read();
  return raw / 10.0;
}

// ================= РАСЧЁТ ТОЧКИ РОСЫ (Формула Магнуса) =================
float dewPointC(float t, float rh) {
  const float g = logf(rh / 100.0f) + 17.62f * t / (243.12f + t);
  return 243.12f * g / (17.62f - g);
}

void setup() {
  Serial.begin(9600);
  Serial.println("Hello");

  // --- Инициализация SHT31 ---
  if (!sht30.begin(0x44)) {
    Serial.println("SHT31 not found");
  
  }
    else{
      Serial.println("sht30 good");
    }

  // --- Инициализация дисплеев ---
  disp_air.brightness(1);   // 0..7
  disp_hum.brightness(1);
  disp_wall.brightness(1);
  
  disp_air.display(1, 1, 1, 1);
  disp_hum.display(2, 2, 2, 2);
  disp_wall.display(3, 3, 3, 3);

  // --- Инициализация RTC ---
  Rtc.Begin();
  Rtc.SetIsWriteProtected(false); // Снимаем защиту

 
  Serial.println(F("RTC lost time. Setting to compile time..."));
  RtcDateTime compiled = RtcDateTime(__DATE__, __TIME__);
  Rtc.SetDateTime(compiled);
  Rtc.SetIsRunning(true);
  if (!Rtc.GetIsRunning()) {
  Serial.println(F("RTC was not running. Starting..."));
  Rtc.SetIsRunning(true);
}

   
  Serial.println("inition SD card");
  if (!SD.begin(SD_CHIP_SELECT)) {
    Serial.println("eror. check card");
  } else {
    Serial.println("readi.");
  }
 
  // --- Настройка светодиода ---
  pinMode(LED_PIN, OUTPUT);
  digitalWrite(LED_PIN, LOW); // Изначально выключен

  // --- Первое измерение сразу при старте ---
  lastMeasureTime = millis() - MEASURE_INTERVAL; 

  
}

void loop() {
  unsigned long now = millis();

  // Неблокирующая проверка: прошло ли 10 минут?
  if (now - lastMeasureTime >= MEASURE_INTERVAL) {
    lastMeasureTime = now;

    // --- 1. Чтение данных ---
    float t = sht30.readTemperature();
    float h = sht30.readHumidity();
    float tWall = readAIT1001ObjectTemp();

    // Проверка на корректность данных (NAN)
    if (isnan(t) || isnan(h) || isnan(tWall)) {
      Serial.println("eror read date!");
      return; // Пропускаем цикл, ждём следующего
    }

    // --- 2. Расчёт точки росы ---
    float dewPoint = dewPointC(t, h);

    // --- 3. Вывод в Serial ---
    Serial.print(t); Serial.print(" C, ");
    Serial.print(h); Serial.print(" %, ");
    Serial.print(tWall); Serial.print(" C, ros point: ");
    Serial.println(dewPoint);

    // --- 4. Вывод на дисплеи ---
    // Предполагается, что в GyverTM1637 есть метод displayFloat.
    // Если его нет, используйте display((int)(t*10)) и управляйте точкой.
    disp_air.display((int)t);      // Температура воздуха, 1 знак после запятой
    disp_hum.display((int)h);          // Влажность, целое число
    disp_wall.display((int)tWall);  // Температура стены, 1 знак

    // --- 5. Управление светодиодом (сигнал о приближении к точке росы) ---
    // Порог: если температура стены выше точки росы менее чем на 1.0°C
    if ((tWall - dewPoint) < 3.0) {
      digitalWrite(LED_PIN, HIGH); // Опасность конденсации
    } else {
      digitalWrite(LED_PIN, LOW);
    }

    // --- 6. Запись на SD-карту ---
    RtcDateTime nowRtc = Rtc.GetDateTime();
    File dataFile = SD.open("fresco.csv", FILE_WRITE);
    if(!dataFile){
      Serial.println("big eror. can't open file");
    }
    if (dataFile) {
      // Формат: Дата, Время, T_воздуха, Влажность, T_стены, Точка_росы
      dataFile.print(nowRtc.Year()); dataFile.print("-");
      dataFile.print(nowRtc.Month()); dataFile.print("-");
      dataFile.print(nowRtc.Day()); dataFile.print(" ");
      dataFile.print(nowRtc.Hour()); dataFile.print(":");
      dataFile.print(nowRtc.Minute()); dataFile.print(":");
      dataFile.print(nowRtc.Second()); dataFile.print(",");
      
      dataFile.print(t); dataFile.print(",");
      dataFile.print(h); dataFile.print(",");
      dataFile.print(tWall); dataFile.print(",");
      dataFile.println(dewPoint);
      
      dataFile.close();
      Serial.println("date writed on SD.");
    } else {
      Serial.println("eror open file from SD!");
    }
  }

  // Здесь можно добавить другие неблокирующие задачи,
  // например, опрос кнопок или обновление времени на дисплее.
}