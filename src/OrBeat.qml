import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import Qt.labs.settings 1.1

Rectangle {
    id: panel
    required property var backend
    signal showQz()
    readonly property color blue: "#2583ff"
    readonly property color yellow: "#ffda25"
    property var resistanceTrace: []
    readonly property real heartPercent: metrics.heart > 0 && preferences.age > 0
                                         ? 100 * metrics.heart / (208 - 0.7 * preferences.age) : 0
    readonly property int zone: heartPercent < 50 ? 0 : Math.min(5, Math.floor(heartPercent / 10) - 4)
    readonly property var zoneNames: [
        qsTr("Poniżej strefy treningowej"), qsTr("Bardzo niska intensywność"),
        qsTr("Niska intensywność"), qsTr("Umiarkowana intensywność"),
        qsTr("Wysoka intensywność"), qsTr("Bardzo wysoka intensywność")
    ]
    readonly property var zoneColors: ["#323b4a", "#075cfa", "#0ae253", "#ffda25", "#ff7919", "#ff1515"]
    Settings {
        id: preferences
        property int age: 35
        property int orBeatLastProgram: 0
        property bool orBeatLastDistance: false
        property string orBeatLastGoal: "30"
    }
    property var metrics: ({})
    property string phase: "dashboard"
    property var selection: null
    property int candidate: Math.max(0, Math.min(profiles.length - 1, preferences.orBeatLastProgram))
    property bool candidateDistance: preferences.orBeatLastDistance
    property int offset: 0
    property int step: -1
    property int previousResistance: 0
    property int expectedResistance: 0
    property double pendingUntil: 0
    property bool distanceGoal: false
    property real target: 0
    property real seconds: 0
    property real distance: 0
    property real calories: 0
    property real lastDistance: NaN
    property real lastCalories: NaN
    property real progress: 0
    property double lastTick: 0
    property double coolUntil: 0
    property int coolRemaining: 30
    property real coolProgress: 0
    property bool needsResume: false
    property bool isMoving: false
    property int exportStatus: 0
    property var summary: ({})
    property var samples: []
    property double lastSample: 0
    readonly property var profiles: [
        { name: "FIT1", levels: [2,4,6,4,4,6,4,2] },
        { name: "FIT2", levels: [2,4,6,8,8,6,4,2] },
        { name: "KCAL 01", levels: [2,4,4,4,2,4,4,4] },
        { name: "KCAL 02", levels: [2,6,2,6,2,6,2,6] },
        { name: "SOFT", levels: [2,2,2,2,2,2,2,2] },
        { name: "PERF 01", levels: [4,12,4,12,4,12,4,12] }
    ]
    color: "#040507"

    function clock(secondsValue) {
        const sec = Math.max(0, Math.floor(secondsValue))
        const h = Math.floor(sec / 3600)
        const m = Math.floor(sec / 60) % 60
        const mm = (m < 10 ? "0" : "") + m
        const ss = (sec % 60 < 10 ? "0" : "") + (sec % 60)
        return (h > 0 ? h + ":" : "") + mm + ":" + ss
    }

    function decimal(value) { return Number(value).toFixed(1).replace(".", ",") }
    function levelAt(i) { return Math.min(15, Math.max(1, selection.levels[i] + offset)) }

    function requestLevel(level) {
        if (level === Math.round(metrics.resistance || 0)) {
            expectedResistance = 0
            return
        }
        if (backend.orBeatResistance(level)) {
            expectedResistance = level
            pendingUntil = Date.now() + 2000
        }
    }

    function validGoal() {
        const goal = Number(amount.text.replace(",", "."))
        return isFinite(goal) && goal > 0 && (candidateDistance || (Number.isInteger(goal) && goal <= 999))
    }

    function begin() {
        const goal = Number(amount.text.replace(",", "."))
        if (!validGoal() || !metrics.connected || !metrics.supported)
            return
        selection = profiles[candidate]
        distanceGoal = candidateDistance
        preferences.orBeatLastProgram = candidate
        preferences.orBeatLastDistance = candidateDistance
        preferences.orBeatLastGoal = amount.text
        resistanceTrace = []
        target = distanceGoal ? goal : goal * 60
        backend.orBeatBegin()
        metrics = backend.orBeatMetrics()
        distance = 0
        calories = 0
        lastDistance = metrics.distance || 0
        lastCalories = metrics.calories || 0
        progress = 0
        seconds = 0
        step = 0
        offset = 0
        needsResume = false
        previousResistance = Math.round(metrics.resistance || 0)
        expectedResistance = 0
        lastTick = Date.now()
        isMoving = false
        lastSample = 0
        samples = []
        phase = "program"
        requestLevel(levelAt(step))
        profileDialog.close()
    }

    function freeze() {
        let hearts = 0, heartCount = 0, cadences = 0, cadenceCount = 0
        for (let i = 0; i < samples.length; ++i) {
            if (samples[i].heart > 0) { hearts += samples[i].heart; ++heartCount }
            if (samples[i].cadence > 0) { cadences += samples[i].cadence; ++cadenceCount }
        }
        summary = { name: selection ? selection.name : qsTr("Trening swobodny"),
                    time: seconds, km: distance, kcal: calories,
                    heart: heartCount ? Math.round(hearts / heartCount) : 0,
                    cadence: cadenceCount ? Math.round(cadences / cadenceCount) : 0,
                    samples: samples.slice() }
        backend.orBeatFreezeSession()
    }

    function finish(save) {
        backend.orBeatFinish(save ? summary.name : "", save)
        exportStatus = backend.orBeatExportStatus()
        phase = save ? "summary" : "dashboard"
        selection = null
        resistanceTrace = []
        lastSample = 0
        seconds = 0
        samples = []
        distance = 0
        calories = 0
        lastDistance = metrics.distance || 0
        lastCalories = metrics.calories || 0
    }

    function coolDown(now) {
        freeze()
        requestLevel(1)
        coolUntil = now + 30000
        coolRemaining = 30
        coolProgress = 0
        phase = "cooldown"
    }

    Timer {
        interval: 200
        running: panel.backend !== null && panel.backend !== undefined
        repeat: true
        onTriggered: {
            const now = Date.now()
            const dt = lastTick ? Math.min(1, Math.max(0, (now - lastTick) / 1000)) : 0
            lastTick = now
            metrics = backend.orBeatMetrics()
            if (phase === "summary") {
                exportStatus = backend.orBeatExportStatus()
                return
            }
            if (phase === "cooldown") {
                coolRemaining = Math.max(0, Math.ceil((coolUntil - now) / 1000))
                coolProgress = Math.min(1, Math.max(0, 1 - (coolUntil - now) / 30000))
                if (now >= coolUntil) finish(true)
                return
            }
            if (!metrics.connected) {
                isMoving = false
                lastDistance = NaN
                lastCalories = NaN
                if (phase === "program") needsResume = true
                return
            }
            if (needsResume || endDialog.opened) {
                isMoving = false
                lastDistance = metrics.distance || 0
                lastCalories = metrics.calories || 0
                return
            }
            const rawDistance = metrics.distance || 0
            const rawCalories = metrics.calories || 0
            if (metrics.active && isFinite(lastDistance) && rawDistance >= lastDistance)
                distance += rawDistance - lastDistance
            if (metrics.active && isFinite(lastCalories) && rawCalories >= lastCalories)
                calories += rawCalories - lastCalories
            lastDistance = rawDistance
            lastCalories = rawCalories
            const moving = metrics.active && (metrics.speed > 0 || metrics.cadence > 0)
            if (moving) {
                if (isMoving) seconds += dt
                if (now - lastSample >= 1000) {
                    samples.push({ time: seconds, heart: metrics.heart || 0, cadence: metrics.cadence || 0 })
                    lastSample = now
                }
            }
            isMoving = moving
            const current = Math.round(metrics.resistance || 0)
            if (phase !== "program") {
                const last = resistanceTrace[resistanceTrace.length - 1]
                if (current > 0 && (!last || last.level !== current))
                    resistanceTrace = resistanceTrace.concat([{ time: seconds, level: current }]).slice(-2048)
                return
            }
            if (expectedResistance && (current === expectedResistance || now >= pendingUntil)) {
                previousResistance = current
                expectedResistance = 0
            } else if (!expectedResistance && current > 0 && previousResistance > 0 && current !== previousResistance) {
                offset = Math.max(-14, Math.min(14, offset + current - previousResistance))
            }
            if (current > 0) previousResistance = current
            if (moving) {
                progress = Math.min(1, (distanceGoal ? distance : seconds) / target)
                if (progress >= 1) {
                    coolDown(now)
                    return
                }
                const next = Math.floor(progress * selection.levels.length)
                if (next !== step && !expectedResistance) {
                    step = next
                    requestLevel(levelAt(step))
                }
            }
        }
    }

    gradient: Gradient {
        GradientStop { position: 0.0; color: "#151922" }
        GradientStop { position: 0.14; color: "#030405" }
        GradientStop { position: 0.86; color: "#030405" }
        GradientStop { position: 1.0; color: "#14161c" }
    }

    component PanelCard: Rectangle {
        radius: 14
        border.color: "#393d47"
        gradient: Gradient {
            GradientStop { position: 0; color: "#262a33" }
            GradientStop { position: 0.22; color: "#0d1016" }
            GradientStop { position: 1; color: "#050609" }
        }
    }
    component Digital: Canvas {
        id: display
        property string text: "—"
        property color ink: "#3896ff"
        property int pixels: 32
        readonly property real units: measure(text)
        function measure(value) {
            var widthUnits = 0
            for (var i = 0; i < value.length; ++i)
                widthUnits += value[i] === "1" ? 22 : ":., /".indexOf(value[i]) >= 0 ? 24 : 62
            return widthUnits
        }
        implicitHeight: pixels + 4
        implicitWidth: units * pixels / 92 + 4
        Accessible.role: Accessible.StaticText
        Accessible.name: text
        onTextChanged: requestPaint()
        onInkChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (!units || width < 4 || height < 4) return
            var scale = Math.min((width - 4) / units, (height - 4) / 92, pixels / 92)
            ctx.translate((width - units * scale) / 2, (height - 92 * scale) / 2)
            ctx.scale(scale, scale)
            var neon = ctx.createLinearGradient(0, 0, 0, 92)
            neon.addColorStop(0, "#75baff")
            neon.addColorStop(0.33, ink)
            neon.addColorStop(1, "#2985ff")
            ctx.fillStyle = neon
            ctx.shadowColor = "#1c78ff"
            ctx.shadowBlur = 4
            var masks = [63, 6, 91, 79, 102, 109, 125, 7, 127, 111]
            var pieces = [
                [9,1, 47,1, 53,7, 47,13, 9,13, 3,7],
                [49,15, 55,9, 55,41, 49,47, 43,41, 43,21],
                [49,49, 55,55, 55,82, 49,88, 43,82, 43,55],
                [9,79, 47,79, 53,85, 47,91, 9,91, 3,85],
                [7,49, 13,55, 13,76, 7,82, 1,76, 1,55],
                [7,10, 13,16, 13,38, 7,44, 1,38, 1,16],
                [10,40, 45,40, 51,46, 45,52, 10,52, 4,46]
            ]
            for (var i = 0; i < text.length; ++i) {
                var ch = text[i]
                if (":., /".indexOf(ch) >= 0) {
                    if (ch === ":") ctx.fillRect(7, 26, 10, 10)
                    if (ch === ":" || ch === "." || ch === ",") ctx.fillRect(7, 69, 10, 10)
                    if (ch === ",") ctx.fillRect(5, 76, 7, 7)
                    if (ch === "/") {
                        ctx.beginPath()
                        ctx.moveTo(20, 15)
                        ctx.lineTo(24, 15)
                        ctx.lineTo(5, 79)
                        ctx.lineTo(1, 79)
                        ctx.fill()
                    }
                    ctx.translate(24, 0)
                    continue
                }
                var mask = ch >= "0" && ch <= "9" ? masks[Number(ch)] : 64
                if (ch === "1") ctx.translate(-40, 0)
                for (var j = 0; j < pieces.length; ++j) {
                    if (!(mask & (1 << j))) continue
                    var points = pieces[j]
                    ctx.beginPath()
                    ctx.moveTo(points[0], points[1])
                    for (var k = 2; k < points.length; k += 2)
                        ctx.lineTo(points[k], points[k + 1])
                    ctx.closePath()
                    ctx.fill()
                }
                ctx.translate(62, 0)
            }
        }
    }

    component Readout: PanelCard {
        property string value: "—"
        property string caption
        Layout.fillWidth: true
        Layout.preferredHeight: 72
        Column {
            anchors.centerIn: parent
            width: parent.width - 8
            spacing: 2
            Digital { width: parent.width; text: parent.parent.value.split(" ")[0]; pixels: 38 }
            Label {
                width: parent.width
                text: parent.parent.caption + (parent.parent.value.includes(" ") ? " · " + parent.parent.value.split(" ")[1] : "")
                color: "#f1f3f8"
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 14
                elide: Text.ElideRight
            }
        }
    }
    component ActionButton: Button {
        property bool prominent: false
        implicitHeight: 50
        contentItem: Text {
            text: parent.text
            color: parent.enabled ? "#ffffff" : "#b7c8e3"
            font.pixelSize: 16
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 11
            color: !parent.enabled ? "#252933" : parent.down ? "#193b68" : parent.prominent ? "#075cf5" : "#12151c"
            border.color: parent.prominent ? "#2b9bff" : "#666d7c"
        }
    }
    component Heading: Label {
        color: "white"
        font.pixelSize: 23
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }

    ScrollView {
        anchors.fill: parent
        anchors.margins: 12
        contentWidth: availableWidth
        clip: true
        ColumnLayout {
            width: Math.min(540, Math.max(0, panel.width - 24))
            x: Math.max(0, (panel.width - 24 - width) / 2)
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Label {
                    textFormat: Text.RichText
                    text: '<font color="#ffda25">Or</font><font color="#2583ff">Beat</font>'
                    font.pixelSize: 31
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Rectangle { Layout.alignment: Qt.AlignTop; width: 31; height: 7; radius: 3; color: panel.yellow }
                Item { Layout.fillWidth: true }
                ActionButton {
                    implicitWidth: 52
                    Accessible.name: qsTr("Przełącz na widok QZ")
                    onClicked: panel.showQz()
                    OrBeatLogo { anchors.centerIn: parent; width: 34; height: 26 }
                }
            }
            ColumnLayout {
                visible: panel.phase === "dashboard" || panel.phase === "program"
                Layout.fillWidth: true
                spacing: 9
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12
                    Label {
                        Layout.maximumWidth: Math.max(40, (panel.width - 48) / 2)
                        text: (metrics.connected ? "● " : "○ ") + (metrics.machineName || qsTr("Orbitrek"))
                        color: metrics.connected ? panel.blue : "#a2aab9"
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.maximumWidth: Math.max(40, (panel.width - 48) / 2)
                        text: (metrics.beltConnected ? "● " : "○ ") + (metrics.beltName || qsTr("Pulsometr"))
                        color: metrics.beltConnected ? panel.blue : "#a2aab9"
                        elide: Text.ElideRight
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        Accessible.onPressAction: backend.reconnectHeartRateBelt()
                        MouseArea {
                            anchors.fill: parent
                            onClicked: backend.reconnectHeartRateBelt()
                        }
                    }
                }
                Label {
                    Layout.fillWidth: true
                    visible: !!metrics.beltDiagnostic && !metrics.beltConnected
                    text: metrics.beltDiagnostic || ""
                    color: panel.yellow
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    visible: !!metrics.miWatchSampleStatus
                    text: metrics.miWatchSampleStatus || ""
                    color: "#a2aab9"
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                }
                ActionButton {
                    visible: metrics.miWatchSelected === true
                    Layout.fillWidth: true
                    text: metrics.miWatchAccountReady ? qsTr("Zmień ID Xiaomi") : qsTr("Ustaw ID konta Xiaomi")
                    onClicked: miAccountDialog.open()
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(240, panel.width * 0.52, panel.height * 0.26)
                    Canvas {
                        id: pulseArc
                        anchors.fill: parent
                        property real pulse: metrics.heart || 0
                        onPulseChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            const radius = Math.max(0, Math.min(width / 2, height / 2) - 13)
                            const start = Math.PI * .83
                            const span = Math.PI * 1.34
                            ctx.lineWidth = 13
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.arc(width / 2, height / 2, radius, start, start + span)
                            ctx.strokeStyle = "#292f3b"
                            ctx.stroke()
                            if (pulse > 0) {
                                ctx.beginPath()
                                ctx.arc(width / 2, height / 2, radius, start, start + span * Math.min(1, Math.max(0.03, (pulse - 45) / 145)))
                                ctx.strokeStyle = panel.yellow
                                ctx.stroke()
                            }
                        }
                    }
                    Digital {
                        id: pulseValue
                        anchors.centerIn: parent
                        width: parent.width * .56
                        text: pulseArc.pulse > 0 ? String(Math.round(pulseArc.pulse)) : "—"
                        pixels: Math.min(86, panel.width * .20, panel.height * .13)
                    }
                    Label {
                        anchors.horizontalCenter: pulseValue.horizontalCenter
                        anchors.bottom: pulseValue.top
                        text: qsTr("Tętno")
                        color: "white"
                    }
                    Label {
                        anchors.horizontalCenter: pulseValue.horizontalCenter
                        anchors.top: pulseValue.bottom
                        text: "BPM"
                        color: panel.blue
                        font.bold: true
                        font.pixelSize: 16
                    }
                }
                ColumnLayout {
                    visible: heartPercent > 0
                    Layout.fillWidth: true
                    spacing: 0
                    Heading {
                        font.pixelSize: 15
                        text: zone === 0 ? "< 50%" : (zone + 4) * 10 + "–" + (zone + 5) * 10 + "%"
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 12
                        Label {
                            x: (parent.width - width) * Math.max(0, Math.min(1, (heartPercent - 50) / 50))
                            text: "▼"
                            color: "white"
                            font.pixelSize: 13
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: zoneColors[zone]
                        radius: 8
                        Label {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            font.bold: true
                            font.pixelSize: 14
                            elide: Text.ElideRight
                            color: zone >= 2 && zone <= 4 ? "#101010" : "white"
                            text: zone ? qsTr("Strefa %1 · %2").arg(zone).arg(zoneNames[zone]) : zoneNames[0]
                        }
                    }
                }
                Heading { text: qsTr("Czas treningu"); font.pixelSize: 14 }
                Digital {
                    Layout.fillWidth: true
                    text: clock(seconds)
                    pixels: 46
                }
                RowLayout {
                    Layout.fillWidth: true
                    Readout { value: Math.round(metrics.cadence || 0) + " RPM"; caption: qsTr("Kadencja") }
                    Readout { value: metrics.connected ? String(Math.round(metrics.resistance || 0)) : "—"; caption: qsTr("Aktualny opór") }
                }
                PanelCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(116, Math.min(185, panel.height * .19))
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: selection ? selection.name : qsTr("Swobodny"); color: "white"; font.bold: true }
                            Digital {
                                visible: !!selection
                                Layout.fillWidth: true
                                pixels: 19
                                text: !selection ? "" : distanceGoal ? decimal(distance) + " / " + decimal(target)
                                                                   : clock(seconds) + " / " + clock(target)
                            }
                            Label { visible: !!selection && distanceGoal; text: "km"; color: "white" }
                            Item { Layout.fillWidth: true; visible: !selection }
                            ActionButton { text: qsTr("Programy"); implicitHeight: 38; enabled: phase === "dashboard"; onClicked: profileDialog.open() }
                        }
                        Canvas {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property real fraction: panel.progress
                            property int shift: panel.offset
                            property var profile: panel.selection
                            property var history: panel.resistanceTrace
                            property int elapsed: Math.floor(panel.seconds)
                            onHistoryChanged: requestPaint()
                            onElapsedChanged: requestPaint()
                            onFractionChanged: requestPaint()
                            onShiftChanged: requestPaint()
                            onProfileChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                if (width < 30 || height < 20) return
                                const x = 25, w = width - 32, h = height - 19
                                for (let i = 0; i < 4; ++i) {
                                    const level = [15,10,5,1][i]
                                    const y = 4 + h * (15 - level) / 14
                                    ctx.strokeStyle = "#353942"
                                    ctx.fillStyle = "white"
                                    ctx.font = "10px sans-serif"
                                    ctx.fillText(String(level), 2, y + 3)
                                    ctx.beginPath()
                                    ctx.moveTo(x, y)
                                    ctx.lineTo(x + w, y)
                                    ctx.stroke()
                                }
                                if (!profile) {
                                    if (!history.length) return
                                    const startTime = history[0].time
                                    const range = Math.max(1, elapsed - startTime)
                                    ctx.beginPath()
                                    let lastY = 4 + h * (15 - history[0].level) / 14
                                    ctx.moveTo(x, lastY)
                                    for (let point of history) {
                                        const nextX = x + w * Math.min(1, (point.time - startTime) / range)
                                        ctx.lineTo(nextX, lastY)
                                        lastY = 4 + h * (15 - point.level) / 14
                                        ctx.lineTo(nextX, lastY)
                                    }
                                    ctx.lineTo(x + w, lastY)
                                    ctx.lineWidth = 3
                                    ctx.strokeStyle = panel.blue
                                    ctx.stroke()
                                    ctx.fillStyle = "white"
                                    ctx.fillText(clock(startTime), x, height - 1)
                                    ctx.textAlign = "right"
                                    ctx.fillText(clock(elapsed), x + w, height - 1)
                                    return
                                }
                                const span = w / profile.levels.length
                                ctx.beginPath()
                                for (let j = 0; j < profile.levels.length; ++j) {
                                    const y = 4 + h * (15 - panel.levelAt(j)) / 14
                                    if (j === 0) ctx.moveTo(x, y)
                                    else ctx.lineTo(x + j * span, y)
                                    ctx.lineTo(x + (j + 1) * span, y)
                                }
                                ctx.lineWidth = 3
                                ctx.strokeStyle = panel.blue
                                ctx.stroke()
                                const cursor = x + w * fraction
                                ctx.beginPath()
                                ctx.moveTo(cursor, 3)
                                ctx.lineTo(cursor, h + 4)
                                ctx.strokeStyle = panel.yellow
                                ctx.stroke()
                                ctx.fillStyle = "white"
                                ctx.textAlign = "right"
                                ctx.fillText(distanceGoal ? decimal(target) + " km" : clock(target), x + w, height - 1)
                                ctx.textAlign = "left"
                                ctx.fillText("0", x, height - 1)
                            }
                        }
                    }
                }
                ActionButton {
                    visible: needsResume
                    Layout.fillWidth: true
                    enabled: metrics.connected === true
                    text: metrics.connected ? qsTr("Wznów program") : qsTr("EL520 rozłączony")
                    onClicked: {
                        needsResume = false
                        previousResistance = Math.round(metrics.resistance || 0)
                        expectedResistance = 0
                        requestLevel(levelAt(step))
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Readout { value: decimal(distance) + " km"; caption: qsTr("Dystans") }
                    Readout { value: Math.round(calories) + " kcal"; caption: qsTr("Kalorie") }
                }
                ActionButton {
                    Layout.fillWidth: true
                    prominent: true
                    text: qsTr("Zakończ trening")
                    enabled: phase === "program" || seconds > 0
                    onClicked: endDialog.open()
                }
            }
            ColumnLayout {
                visible: panel.phase === "cooldown"
                Layout.fillWidth: true
                spacing: 20
                Heading { text: qsTr("Schłodzenie"); Layout.topMargin: 24 }
                Digital { Layout.fillWidth: true; text: clock(coolRemaining); pixels: 82 }
                Canvas {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(155, panel.height * .34)
                    property real fraction: panel.coolProgress
                    onFractionChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    function point(t) { return [12 + (width - 24) * t, 14 + (height - 29) * (1 - Math.pow(1 - t, 2.3))] }
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        if (width <= 24) return
                        const grad = ctx.createLinearGradient(12, 0, width - 12, 0)
                        grad.addColorStop(0, "#ff2639")
                        grad.addColorStop(.17, "#ff5935")
                        grad.addColorStop(.34, "#ffd627")
                        grad.addColorStop(.5, "#bbeb33")
                        grad.addColorStop(.69, "#29e878")
                        grad.addColorStop(.86, "#28abfa")
                        grad.addColorStop(1, "#286dff")
                        ctx.strokeStyle = grad
                        ctx.lineCap = "round"
                        function stroke(from, to, thickness, opacity) {
                            if (to <= from) return
                            ctx.lineWidth = thickness
                            ctx.globalAlpha = opacity
                            ctx.beginPath()
                            const start = point(from)
                            ctx.moveTo(start[0], start[1])
                            for (let j = 1; j <= 100; ++j) {
                                const pos = point(from + (to - from) * j / 100)
                                ctx.lineTo(pos[0], pos[1])
                            }
                            ctx.stroke()
                        }
                        stroke(0, 1, 12, .28)
                        const start = Math.max(0, fraction - .18)
                        for (let j = 0; j < 8; ++j) {
                            const a = start + (fraction - start) * j / 8
                            const b = start + (fraction - start) * (j + 1) / 8
                            stroke(a, b, 23, .05 + j * .025)
                            stroke(a, b, 12, .10 + j * .11)
                        }
                        const tip = point(fraction)
                        ctx.globalAlpha = 1
                        ctx.shadowColor = "#fff8bb"
                        ctx.shadowBlur = 22
                        ctx.fillStyle = "#fffce7"
                        ctx.beginPath()
                        ctx.arc(tip[0], tip[1], 6, 0, Math.PI * 2)
                        ctx.fill()
                    }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Digital { text: metrics.heart > 0 ? String(Math.round(metrics.heart)) : "—"; pixels: 60 }
                    Heading { text: "BPM" }
                }
                ActionButton { Layout.fillWidth: true; prominent: true; text: qsTr("Pomiń"); onClicked: finish(true) }
            }
            ColumnLayout {
                visible: panel.phase === "summary"
                Layout.fillWidth: true
                spacing: 10
                Heading { text: qsTr("Trening zakończony") }
                Heading { text: summary.name || ""; color: panel.yellow }
                Digital { Layout.fillWidth: true; text: clock(summary.time || 0); pixels: 56 }
                RowLayout {
                    Layout.fillWidth: true
                    Readout { value: decimal(summary.km || 0) + " km"; caption: qsTr("Dystans") }
                    Readout { value: summary.heart ? summary.heart + " BPM" : "—"; caption: qsTr("Średnie tętno") }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Readout { value: summary.cadence ? summary.cadence + " RPM" : "—"; caption: qsTr("Średnia kadencja") }
                    Readout { value: Math.round(summary.kcal || 0) + " kcal"; caption: qsTr("Kalorie") }
                }
                Label { text: qsTr("Tętno w trakcie treningu"); color: "white"; font.bold: true }
                Canvas {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 100
                    property var trace: summary.samples
                    onTraceChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        if (!trace || !trace.length) return
                        ctx.strokeStyle = panel.blue
                        ctx.lineWidth = 2
                        ctx.beginPath()
                        let hasPoint = false
                        for (let i = 0; i < trace.length; ++i) {
                            if (!trace[i].heart) { hasPoint = false; continue }
                            const x = trace[i].time / Math.max(1, summary.time) * width
                            const y = height * (1 - Math.min(1, trace[i].heart / 210))
                            if (hasPoint) ctx.lineTo(x, y)
                            else ctx.moveTo(x, y)
                            hasPoint = true
                        }
                        ctx.stroke()
                    }
                }
                Heading {
                    color: exportStatus === 1 ? "#70e864" : "white"
                    font.pixelSize: 17
                    text: exportStatus === 1 ? qsTr("✓ Zapisano w Health Connect")
                         : exportStatus === 0 ? qsTr("Zapisywanie…") : qsTr("Nie udało się zapisać w Health Connect")
                }
                ActionButton { visible: exportStatus < 0; Layout.fillWidth: true; text: qsTr("Ponów"); onClicked: backend.orBeatRetryExport() }
                ActionButton { Layout.fillWidth: true; prominent: true; text: qsTr("Wróć do pulpitu"); onClicked: { phase = "dashboard"; summary = ({}) } }
            }
        }
    }
    Dialog {
        id: miAccountDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(380, parent.width - 30)
        modal: true
        title: qsTr("Mi Watch – ID Xiaomi")
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: { miAccountInput.text = ""; miAccountError.visible = false }
        onRejected: miAccountInput.text = ""
        onAccepted: {
            if (!backend.orBeatSetMiWatchAccount(miAccountInput.text)) {
                miAccountDialog.open()
                miAccountError.visible = true
            } else miAccountInput.text = ""
        }
        ColumnLayout {
            anchors.fill: parent
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Wpisz numeryczny identyfikator swojego konta Xiaomi, nie hasło. Pozostaje tylko w pamięci OrBeat do zamknięcia aplikacji. Zegarek nie jest rozparowywany.")
            }
            TextField {
                id: miAccountInput
                Layout.fillWidth: true
                inputMethodHints: Qt.ImhDigitsOnly
                echoMode: TextInput.Password
                maximumLength: 24
                validator: RegExpValidator { regExp: /^[0-9]{1,24}$/ }
                placeholderText: qsTr("ID konta Xiaomi")
            }
            Label {
                id: miAccountError
                visible: false
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Wpisz poprawny numer konta.")
                color: "red"
            }
        }
    }
    Dialog {
        id: profileDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(380, parent.width - 30)
        height: Math.min(484, parent.height - 44)
        modal: true
        background: PanelCard {}
        onOpened: {
            candidate = Math.max(0, Math.min(profiles.length - 1, preferences.orBeatLastProgram))
            candidateDistance = preferences.orBeatLastDistance
            amount.text = preferences.orBeatLastGoal
        }
        contentItem: ScrollView {
            clip: true
            contentWidth: availableWidth
            contentHeight: programContent.implicitHeight
            ColumnLayout {
                id: programContent
                width: profileDialog.availableWidth
                spacing: 8
                Heading { text: qsTr("Programy") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    Repeater {
                        model: profiles
                        delegate: ActionButton {
                            id: profileButton
                            Layout.fillWidth: true
                            implicitWidth: 120
                            implicitHeight: 65
                            prominent: index === candidate
                            text: modelData.name
                            onClicked: candidate = index
                            contentItem: ColumnLayout {
                                spacing: 3
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    UiIcon {
                                        name: ["directions_run", "directions_run", "local_fire_department",
                                               "local_fire_department", "directions_walk", "sports_score"][index]
                                        color: "#67b3ff"
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                    }
                                    Label {
                                        text: profileButton.text
                                        color: "white"
                                        font.bold: true
                                        font.pixelSize: 16
                                    }
                                }
                                Canvas {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 29
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        const ctx = getContext("2d")
                                        ctx.reset()
                                        const levels = modelData.levels
                                        const span = width / levels.length
                                        const low = Math.min.apply(null, levels)
                                        const range = Math.max(4, Math.max.apply(null, levels) - low)
                                        function trace() {
                                            ctx.beginPath()
                                            for (let i = 0; i < levels.length; ++i) {
                                                const y = height - 5 - (levels[i] - low) * (height - 9) / range
                                                if (i === 0) ctx.moveTo(0, y)
                                                else ctx.lineTo(i * span, y)
                                                ctx.lineTo((i + 1) * span, y)
                                            }
                                        }
                                        trace()
                                        ctx.lineTo(width, height)
                                        ctx.lineTo(0, height)
                                        ctx.closePath()
                                        const fill = ctx.createLinearGradient(0, 0, 0, height)
                                        fill.addColorStop(0, "#b52b8bff")
                                        fill.addColorStop(1, "#10002a76")
                                        ctx.fillStyle = fill
                                        ctx.fill()
                                        trace()
                                        ctx.strokeStyle = "#68bcff"
                                        ctx.lineWidth = 2.5
                                        ctx.stroke()
                                    }
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    ActionButton {
                        Layout.fillWidth: true
                        text: qsTr("Czas")
                        prominent: !candidateDistance
                        onClicked: { if (candidateDistance) { candidateDistance = false; amount.text = "30" } }
                    }
                    ActionButton {
                        Layout.fillWidth: true
                        text: qsTr("Dystans")
                        prominent: candidateDistance
                        onClicked: { if (!candidateDistance) { candidateDistance = true; amount.text = "5" } }
                    }
                }
                PanelCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 86
                    border.color: amount.activeFocus ? panel.blue : "#393d47"
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        Digital { Layout.fillWidth: true; text: amount.text || "—"; pixels: 68 }
                        Label { text: candidateDistance ? "km" : "min"; color: "white"; font.pixelSize: 20 }
                    }
                    TextField {
                        id: amount
                        anchors.fill: parent
                        color: "transparent"
                        background: Item {}
                        Accessible.name: candidateDistance ? qsTr("Dystans w kilometrach") : qsTr("Czas w minutach")
                        cursorDelegate: Item {}
                        horizontalAlignment: Text.AlignHCenter
                        maximumLength: candidateDistance ? 9 : 3
                        validator: candidateDistance ? distanceValidator : minuteValidator
                        inputMethodHints: candidateDistance ? Qt.ImhFormattedNumbersOnly : Qt.ImhDigitsOnly
                        onPressed: selectAll()
                        onAccepted: if (startProgram.enabled) begin()
                    }
                    IntValidator { id: minuteValidator; bottom: 0; top: 999 }
                    DoubleValidator { id: distanceValidator; bottom: 0; decimals: 3; notation: DoubleValidator.StandardNotation }
                }
                ActionButton {
                    id: startProgram
                    Layout.fillWidth: true
                    text: qsTr("Rozpocznij")
                    prominent: true
                    enabled: metrics.connected === true && metrics.supported === true && validGoal()
                    onClicked: begin()
                }
                Label {
                    visible: !metrics.connected || !metrics.supported
                    text: qsTr("Połącz orbitrek, aby rozpocząć.")
                    color: "white"
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }
    Dialog {
        id: endDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: qsTr("Zapisać dotychczasowy trening?")
        ColumnLayout {
            ActionButton { Layout.fillWidth: true; text: qsTr("Zapisz"); prominent: true; onClicked: { endDialog.close(); freeze(); finish(true) } }
            ActionButton { Layout.fillWidth: true; text: qsTr("Odrzuć"); onClicked: { endDialog.close(); finish(false) } }
            ActionButton { Layout.fillWidth: true; text: qsTr("Wróć do treningu"); onClicked: endDialog.close() }
        }
    }
}
