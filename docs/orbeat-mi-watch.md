# OrBeat: Mi Watch XMWTCL02 (experimental)
This change adds discovery of the original Mi Watch by advertised name or Android's connected GATT list (including a watch already attached to Mi Fitness). Select it using the existing heart-rate sensor search. Standard Bluetooth Heart Rate Service 180D / Measurement 2A37 is the only supported Xiaomi measurement path. No proprietary commands are guessed; if this service is absent, the log reports discovered service UUIDs and the heart rate is not fabricated. The existing KW66 / GloryFit protocol is unchanged for non-Xiaomi devices.

On Galaxy A51 / Android 13: grant Nearby devices permission, open Mi Fitness and connect the watch, then open OrBeat, connect the orbitrek, tap the heart-rate tile to search and select the watch. Start a workout on the watch. Compare readings against the watch. If no reading arrives, inspect the OrBeat debug log locally for "Mi Watch GATT service". Do not publish unredacted logs with device identifiers or personal data.

Classic interface: home title uses the existing OrBeatLogo and OrBeat name. On Android the brand returns to the custom dashboard when tapped. Other page titles are unchanged.

Device testing and Android build are required before claiming compatibility.

## Follow-up after Galaxy S23 test
Keep the watch bound to Mi Fitness. OrBeat now prioritizes an already connected Android GATT device for selected Mi Watch names; it does not initiate a separate pairing when Mi Fitness is disconnected. The dashboard reads the selected sensor from settings rather than hard-coding KW66, and the blue indicator requires a fresh nonzero heart-rate measurement. A visible diagnostic distinguishes missing service 180D, missing measurement 2A37, and waiting for data. The Xiaomi vendor protocol is still not implemented. Health Connect can potentially import exercise heart rate from Mi Fitness, but it does not guarantee real-time delivery; test sample timestamps on-device before implementing it as a live source.

## Observed Bluetooth name
A Galaxy S23 user reported `Mi ColorS 38BA` for XMWTCL02. Recognize the case-insensitive `Mi ColorS` prefix (suffix varies per watch), include matching connected Android GATT watches directly in the device dropdown, and refresh that list on opening. Discovery is not evidence of live HR support; do not treat Xiaomi vendor payloads as standard heart rate.

## Experimental Color Sport session
Protocol reference: https://github.com/Freeyourgadget/Gadgetbridge (xiaomi.proto, XiaomiUuids, XiaomiAuthService, XiaomiCharacteristic, XiaomiHealthService). The minimal independent implementation uses service 1314f000, read 1314f005, write 1314f001, plaintext chunk framing, command 1/5 auth, 8/45 start, 8/46 stop, 8/47 live event. Account ID is provided in OrBeat dashboard and held only in process memory; do not use a password. Selection alone does not start Xiaomi measurement. Start a workout to attempt auth and live data, Stop to request measurement stop and release this app's GATT session. Android cannot force Mi Fitness to disconnect, and simultaneous authentication may conflict; do not unpair or reset. This is hardware-untested; standard HR and KW66 are retained. The ID is not included in debug command dumps.

After the first real sample, prefer continuous events; if no new result in eight seconds, request STOP, wait for the command ACK, then request START after a one-second quiet interval. Display sample age; existing ten-second expiry for training HR stays unchanged. Two retries for absent first sample after authenticated START. This is a conservative hardware test, not verified realtime support.
