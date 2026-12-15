# OrBeat: Mi Watch XMWTCL02 (experimental)
This change adds discovery of the original Mi Watch by advertised name or Android's connected GATT list (including a watch already attached to Mi Fitness). Select it using the existing heart-rate sensor search. Standard Bluetooth Heart Rate Service 180D / Measurement 2A37 is the only supported Xiaomi measurement path. No proprietary commands are guessed; if this service is absent, the log reports discovered service UUIDs and the heart rate is not fabricated. The existing KW66 / GloryFit protocol is unchanged for non-Xiaomi devices.

On Galaxy A51 / Android 13: grant Nearby devices permission, open Mi Fitness and connect the watch, then open OrBeat, connect the orbitrek, tap the heart-rate tile to search and select the watch. Start a workout on the watch. Compare readings against the watch. If no reading arrives, inspect the OrBeat debug log locally for "Mi Watch GATT service". Do not publish unredacted logs with device identifiers or personal data.

Classic interface: home title uses the existing OrBeatLogo and OrBeat name. On Android the brand returns to the custom dashboard when tapped. Other page titles are unchanged.

Device testing and Android build are required before claiming compatibility.
