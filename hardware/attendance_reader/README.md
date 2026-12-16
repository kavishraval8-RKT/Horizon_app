# Horizon attendance reader

This bench test checks USB, SPI and card detection on the NodeMCU ESP8266 with an MFRC522 module. It prints the UID length over serial and writes no attendance records.

Disconnect USB before wiring. Start with the reader alone.

| RC522 pin | NodeMCU pin |
| --- | --- |
| 3.3V / VCC | 3V3 |
| GND | GND |
| SDA / SS | D8 (GPIO15) |
| SCK | D5 (GPIO14) |
| MISO | D6 (GPIO12) |
| MOSI | D7 (GPIO13) |
| RST | D0 (GPIO16) |
| IRQ | Leave disconnected |

Use 3.3 V for the reader and power the NodeMCU over USB. The RC522 pin labelled SDA is the SPI chip-select in this setup. Leave the buzzer, LEDs, LCD and RTC disconnected for this test. A 5 V I²C display backpack needs 3.3 V-safe signal levels before it can share the board’s I²C bus. [NXP MFRC522 datasheet](https://www.nxp.com/docs/en/data-sheet/MFRC522.pdf) · [Espressif GPIO voltage limits](https://docs.espressif.com/projects/esp-faq/en/latest/esp-faq-en-master.pdf#page=268)

From this directory, run `platformio run` to build. Use `platformio device list` before and after plugging in the NodeMCU to identify its port. When you are ready to replace the firmware on that board, run the following, substituting its port for `COM3`.

```powershell
platformio run -t upload --upload-port COM3
platformio device monitor --port COM3 --baud 115200
```

Press Reset on the NodeMCU if the monitor starts after the startup message. Expect `Reader ready` followed by `Card detected` when you tap a compatible 13.56 MHz card. Remove the card before trying it again.

## Connect an existing Attendee v2 terminal

The existing Attendee v2 firmware can use the Horizon adapter through its backend URL and Device ID settings. Keep the terminal’s configuration API on a trusted, isolated Wi-Fi network. Attendee v2 skips TLS certificate verification and its local configuration API is unauthenticated. Use a different Device ID for each reader, and treat it like a password.

1. Apply the [attendance cards migration](../../supabase/migrations/20261217000000_attendance_cards.sql) and deploy [attendee-terminal](../../supabase/functions/attendee-terminal/index.ts). The function authenticates device requests using the reader credential in the firmware’s existing payload.
2. Create a reader in the Supabase SQL Editor. Save the returned value privately. To revoke a reader, set `active = false` on its row in `public.attendance_readers`.

   ```sql
   with credential as materialized (
     select replace(gen_random_uuid()::text, '-', '') as device_id
   ), registered as (
     insert into public.attendance_readers (label, token_hash)
     select 'Workshop reader', sha256(convert_to(device_id, 'UTF8')) from credential
     returning id
   )
   select id as reader_reference, device_id from registered cross join credential;
   ```

3. Find the reader’s LAN IP in its startup output at 115200 baud. From a PC on the same network, configure the terminal using PowerShell 7. Use the Edge Function’s base URL ending in `/attendee-terminal`. The firmware supplies `/attendance` itself.

   ```powershell
   $readerIp = Read-Host 'Reader LAN IP'
   $backendUrl = Read-Host 'Supabase Edge Function base URL'
   $deviceId = Read-Host 'Registered Device ID' -MaskInput
   $settings = @{ backendUrl = $backendUrl; deviceId = $deviceId } | ConvertTo-Json -Compress
   Invoke-RestMethod -Method Post -Uri "http://$readerIp/api/config" -ContentType 'application/json' -Body $settings
   Remove-Variable deviceId,settings
   ```

4. Tap the card and copy the hexadecimal value after `RFID Tag scanned:` in the serial monitor. In Horizon, open **Home → Manage attendance → Cards**, paste the value, choose the member and select **Assign card**. Tap again to check in. Wait at least six seconds and tap again to check out.

The terminal uses its existing success and error display. The Home overview reads the same attendance sessions as the manual controls and refreshes when they change. The adapter ignores duplicate taps, rescans within five seconds, and queued scans older than five minutes. Check the terminal’s IST clock if recent scans are being skipped.

The previous Attendee backend’s offline queue can contain scans with the old Device ID. Keep that queue as a legacy record and treat any import as a separate operation. The terminal can still process new taps after the backend URL and Device ID are updated.
