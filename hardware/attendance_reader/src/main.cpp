#include <Arduino.h>
#include <SPI.h>
#include <MFRC522v2.h>
#include <MFRC522DriverSPI.h>
#include <MFRC522DriverPinSimple.h>

constexpr uint8_t readerSelectPin = D8;
constexpr uint8_t readerResetPin = D0;

MFRC522DriverPinSimple readerSelect(readerSelectPin);
MFRC522DriverSPI readerDriver(readerSelect);
MFRC522 reader(readerDriver);
bool readerReady = false;

void setup() {
  Serial.begin(115200);
  pinMode(readerResetPin, OUTPUT);
  digitalWrite(readerResetPin, LOW);
  delay(5);
  digitalWrite(readerResetPin, HIGH);
  delay(50);

  SPI.begin();
  if (!reader.PCD_Init()) {
    Serial.println("Reader initialization failed. Check the wiring and reset the board.");
    return;
  }

  const auto version = static_cast<uint8_t>(reader.PCD_GetVersion());
  readerReady = version != 0x00 && version != 0xff;
  if (readerReady) {
    Serial.println("Reader ready. Tap a 13.56 MHz card.");
  } else {
    Serial.println("Reader did not respond over SPI. Check power and SPI wiring.");
  }
}

void loop() {
  if (readerReady && reader.PICC_IsNewCardPresent() && reader.PICC_ReadCardSerial()) {
    Serial.printf("Card detected (%u UID bytes).\n", static_cast<unsigned>(reader.uid.size));
    reader.PICC_HaltA();
  }
  delay(50);
}
