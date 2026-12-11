import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: panel
    required property var backend
    signal showQz()
    readonly property color blue: "#159bff"
    readonly property color yellow: "#ffda25"
    property var metrics: ({})
    property string phase: "dashboard"
    property var selection: null
    property int candidate: 0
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

    function begin() {
        const goal = Number(amount.text.replace(",", "."))
        if (!(goal > 0 && isFinite(goal)) || !metrics.connected || !metrics.supported)
            return
        selection = profiles[candidate]
        distanceGoal = goalKind.currentIndex === 1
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
            if (phase !== "program") return
            const current = Math.round(metrics.resistance || 0)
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
    component Readout: PanelCard {
        property string value: "—"
        property string caption
        Layout.fillWidth: true
        Layout.preferredHeight: 65
        Column {
            anchors.centerIn: parent
            width: parent.width - 8
            spacing: 2
            Label { width: parent.width; text: parent.parent.value; color: "white"; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 24; font.bold: true; elide: Text.ElideRight }
            Label { width: parent.width; text: parent.parent.caption; color: "#e1e6ef"; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; elide: Text.ElideRight }
        }
    }
    component ActionButton: Button {
        property bool prominent: false
        implicitHeight: 44
        palette.buttonText: "white"
        background: Rectangle {
            radius: 11
            color: !parent.enabled ? "#252933" : parent.down ? "#193b68" : parent.prominent ? "#075ee5" : "#12151c"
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
            spacing: 9

            RowLayout {
                Layout.fillWidth: true
                Label {
                    textFormat: Text.RichText
                    text: '<font color="#ffda25">Or</font><font color="#159bff">Beat</font>'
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
                    Label { text: (metrics.connected ? "● " : "○ ") + "EL520"; color: metrics.connected ? panel.blue : "#a2aab9" }
                    Label { text: (metrics.beltConnected ? "● " : "○ ") + "KW66"; color: metrics.beltConnected ? panel.blue : "#a2aab9" }
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(210, panel.width * 0.48)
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
                            ctx.lineWidth = 9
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
                    Column {
                        anchors.centerIn: parent
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Tętno"); color: "white" }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: pulseArc.pulse > 0 ? Math.round(pulseArc.pulse) : "—"; color: panel.blue; font.bold: true; font.pixelSize: Math.min(68, panel.width * .15) }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "BPM"; color: "white"; font.bold: true }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Readout { value: Math.round(metrics.cadence || 0) + " RPM"; caption: qsTr("Kadencja") }
                    Readout { value: metrics.connected ? String(Math.round(metrics.resistance || 0)) : "—"; caption: qsTr("Aktualny opór") }
                }
                PanelCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: panel.selection ? 143 : 53
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: selection ? selection.name : qsTr("Swobodny"); color: "white"; font.bold: true }
                            Label {
                                Layout.fillWidth: true
                                color: "#dce6f7"
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: 12
                                text: selection && distanceGoal ? decimal(distance) + " / " + decimal(target) + " km"
                                                                 : clock(seconds) + (selection ? " / " + clock(target) : "")
                            }
                            ActionButton { text: qsTr("Programy"); implicitHeight: 38; enabled: phase === "dashboard"; onClicked: profileDialog.open() }
                        }
                        Canvas {
                            visible: !!selection
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property real fraction: panel.progress
                            property int shift: panel.offset
                            property var profile: panel.selection
                            onFractionChanged: requestPaint()
                            onShiftChanged: requestPaint()
                            onProfileChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                if (!profile || width < 30 || height < 20) return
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
                                const span = w / profile.levels.length
                                ctx.beginPath()
                                for (let j = 0; j < profile.levels.length; ++j) {
                                    const y = 4 + h * (15 - panel.levelAt(j)) / 14
                                    if (j === 0) ctx.moveTo(x, y)
                                    else ctx.lineTo(x + j * span, y)
                                    ctx.lineTo(x + (j + 1) * span, y)
                                }
                                ctx.lineWidth = 2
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
                Heading { text: clock(coolRemaining); color: panel.blue; font.pixelSize: 72 }
                Canvas {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 210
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
                        ctx.lineWidth = 9
                        ctx.lineCap = "round"
                        for (let i = 1; i <= 100; ++i) {
                            const a = i / 100
                            const first = point((i - 1) / 100)
                            const last = point(a)
                            const glow = Math.max(0, 1 - Math.abs(fraction - a) * 29)
                            ctx.globalAlpha = .28 + .72 * glow
                            ctx.shadowBlur = glow * 18
                            ctx.shadowColor = "#8ff8ff"
                            ctx.beginPath()
                            ctx.moveTo(first[0], first[1])
                            ctx.lineTo(last[0], last[1])
                            ctx.stroke()
                        }
                    }
                }
                Heading { text: (metrics.heart > 0 ? Math.round(metrics.heart) : "—") + " BPM"; color: panel.blue }
                ActionButton { Layout.alignment: Qt.AlignHCenter; text: qsTr("Pomiń"); onClicked: finish(true) }
            }
            ColumnLayout {
                visible: panel.phase === "summary"
                Layout.fillWidth: true
                spacing: 10
                Heading { text: qsTr("Trening zakończony") }
                Heading { text: summary.name || ""; color: panel.yellow }
                Heading { text: clock(summary.time || 0); color: panel.blue; font.pixelSize: 56 }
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
        id: profileDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(380, parent.width - 30)
        modal: true
        title: qsTr("Programy")
        ColumnLayout {
            ComboBox {
                Layout.fillWidth: true
                model: profiles
                textRole: "name"
                currentIndex: candidate
                onActivated: candidate = currentIndex
            }
            Canvas {
                Layout.fillWidth: true
                Layout.preferredHeight: 65
                property int selectedProgram: candidate
                onSelectedProgramChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const levels = profiles[selectedProgram].levels
                    const segment = width / levels.length
                    ctx.fillStyle = panel.blue
                    for (let i = 0; i < levels.length; ++i) {
                        const bar = height * levels[i] / 15
                        ctx.fillRect(i * segment + 2, height - bar, Math.max(0, segment - 4), bar)
                    }
                }
            }
            ComboBox { id: goalKind; Layout.fillWidth: true; model: [qsTr("Czas (min)"), qsTr("Dystans (km)")]; onActivated: amount.text = currentIndex === 0 ? "30" : "5" }
            TextField {
                id: amount
                Layout.fillWidth: true
                text: "30"
                placeholderText: qsTr("Wartość celu")
                inputMethodHints: Qt.ImhFormattedNumbersOnly
            }
            ActionButton {
                Layout.fillWidth: true
                text: qsTr("Rozpocznij")
                prominent: true
                enabled: metrics.connected === true && metrics.supported === true && Number(amount.text.replace(",", ".")) > 0
                onClicked: begin()
            }
            Label { visible: !metrics.connected || !metrics.supported; text: qsTr("Połącz orbitrek, aby rozpocząć."); wrapMode: Text.Wrap; Layout.fillWidth: true }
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
