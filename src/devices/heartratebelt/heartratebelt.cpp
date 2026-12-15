#include "heartratebelt.h"
#include "homeform.h"
#include <QBluetoothLocalDevice>
#include <QDateTime>
#include <QEventLoop>
#include <QFile>
#include <QMetaEnum>
#include <QSettings>
#include <QThread>

namespace {
// Experimental GloryFit live HR protocol described in RyzeWaveWatch, docs/PROTOCOL.md.
// The 56FF data service (34F1/34F2) is separate from live heart rate.
const QBluetoothUuid gloryFitService(quint16(0x55ff));
const QBluetoothUuid gloryFitCommandUuid(quint16(0x33f1));
const QBluetoothUuid gloryFitNotifyUuid(quint16(0x33f2));
} // namespace

heartratebelt::heartratebelt() {
    // Initialize the update timer to run every second
    updateTimer = new QTimer(this);
    updateTimer->setInterval(1000);  // 1 second
    connect(updateTimer, &QTimer::timeout, this, &heartratebelt::update);
    updateTimer->start();

    gloryFitPassiveTimer.setSingleShot(true);
    connect(&gloryFitPassiveTimer, &QTimer::timeout, this, &heartratebelt::beginGloryFitMeasurement);

    gloryFitStartTimer.setSingleShot(true);
    gloryFitStartTimer.setTimerType(Qt::PreciseTimer);
    connect(&gloryFitStartTimer, &QTimer::timeout, this, [this]() {
        if (!disconnectingForGood && gattCommunicationChannelService &&
            gattCommunicationChannelService->state() == QLowEnergyService::ServiceDiscovered) {
            gloryFitMeasuring = true;
            gattCommunicationChannelService->writeCharacteristic(
                gloryFitCommand, QByteArray::fromHex("e511"), gloryFitWriteMode);
        }
    });
}

heartratebelt::~heartratebelt() {
    stopGloryFitMeasurement();
    if (updateTimer) {
        updateTimer->stop();
        delete updateTimer;
    }
}

void heartratebelt::update() {
    QSettings settings;
    
    // Check if we are in connecting state and more than 10 seconds have passed
    if (m_control && 
        m_control->state() == QLowEnergyController::ConnectingState && 
        !connectingTime.isNull() &&
        connectingTime.msecsTo(QDateTime::currentDateTime()) > CONNECTION_TIMEOUT
#ifdef Q_OS_IOS
        && !settings.value(QZSettings::ios_cache_heart_device, QZSettings::default_ios_cache_heart_device).toBool()
#endif
        ) {
        
        emit debug(QStringLiteral("Connection timeout in ConnectingState - disconnecting and retrying..."));
        disconnectBluetooth();
        connectingTime = QDateTime();  // Reset the timestamp
        
        // Reconnect after 1 second
        QTimer::singleShot(1000, this, [this]() {
            if (m_control && !disconnectingForGood) {
                emit debug(QStringLiteral("Attempting to reconnect after timeout..."));
                m_control->connectToDevice();
            }
        });
    }

    // A watch that stops broadcasting keeps the link up, and a lost link sends nothing more: either way the
    // last heart rate would stay in the tile, the workout and Zwift. Send 0 once instead, as with no sensor
    if (!heartRateSilent && lastHeartRateTime.isValid() &&
        lastHeartRateTime.msecsTo(QDateTime::currentDateTime()) > NO_HEART_RATE_TIMEOUT) {
        heartRateSilent = true;
        Heart = 0;
        emit debug(QStringLiteral("no heart rate for %1 s, heart rate set to 0").arg(NO_HEART_RATE_TIMEOUT / 1000));
        emit heartRate(0);
        if (homeform::singleton())
            homeform::singleton()->setToastRequested(
                QObject::tr("%1 (HR sensor): no heart rate. Make sure it is broadcasting heart rate.")
                    .arg(bluetoothDevice.name()));
    }
}

void heartratebelt::serviceDiscovered(const QBluetoothUuid &gatt) {
    emit debug(QStringLiteral("serviceDiscovered ") + gatt.toString());
}

void heartratebelt::disconnectBluetooth() {
    qDebug() << QStringLiteral("heartratebelt::disconnect") << m_control;

    stopGloryFitMeasurement();
    if (m_control) {
        m_control->disconnectFromDevice();
    }
}

void heartratebelt::disconnectForGood() {
    disconnectingForGood = true;
    updateTimer->stop();
    disconnectBluetooth();
}

void heartratebelt::beginGloryFitMeasurement() {
    if (disconnectingForGood || !gattCommunicationChannelService ||
        gattCommunicationChannelService->state() != QLowEnergyService::ServiceDiscovered)
        return;

    emit debug(QStringLiteral("Starting experimental GloryFit live heart rate"));
    gattCommunicationChannelService->writeCharacteristic(
        gloryFitCommand, QByteArray::fromHex("d602"), gloryFitWriteMode);
    gloryFitStartTimer.start(1500);
}

void heartratebelt::stopGloryFitMeasurement() {
    gloryFitPassiveTimer.stop();
    gloryFitStartTimer.stop();
    if (!sharedMeasurement && gloryFitMeasuring && gattCommunicationChannelService &&
        gattCommunicationChannelService->state() == QLowEnergyService::ServiceDiscovered) {
        gattCommunicationChannelService->writeCharacteristic(
            gloryFitCommand, QByteArray::fromHex("e500"), gloryFitWriteMode);
    }
    gloryFitMeasuring = false;
}

void heartratebelt::characteristicChanged(const QLowEnergyCharacteristic &characteristic, const QByteArray &newValue) {
    // qDebug() << "characteristicChanged" << characteristic.uuid() << newValue << newValue.length();
    emit packetReceived();

    emit debug(QStringLiteral(" << ") + newValue.toHex(' '));

    // Handle Battery Service
    if (characteristic.uuid() == QBluetoothUuid((quint16)0x2A19)) {
        if(newValue.length() > 0) {
            uint8_t battery = (uint8_t)newValue.at(0);
            if(battery != battery_level) {
                if(homeform::singleton())
                    homeform::singleton()->setToastRequested(QObject::tr("%1 Battery Level %2 %").arg(bluetoothDevice.name(), QString::number(battery)));
            }
            battery_level = battery;
            qDebug() << QStringLiteral("battery: ") << battery;
        }
        return;
    }

    if (gloryFit) {
        if (!disconnectingForGood && (gloryFitMeasuring || sharedMeasurement) &&
            characteristic == gattNotifyCharacteristic && newValue.size() == 4 &&
            newValue.startsWith(QByteArray::fromHex("e51100"))) {
            const auto bpm = static_cast<uint8_t>(newValue.at(3));
            if (bpm > 0) {
                gloryFitPassiveTimer.stop();
                publishHeartRate(bpm);
            }
        }
        return;
    }

    // Accept only the standard measurement characteristic, never arbitrary vendor data.
    if (characteristic.uuid() != QBluetoothUuid(QBluetoothUuid::HeartRateMeasurement))
        return;
    // Handle Heart Rate Measurement according to Bluetooth Heart Rate Profile
    if (newValue.length() > 1) {
        uint8_t flags = (uint8_t)newValue[0];
        int index = 1;

        // Bit 0: Heart Rate Value Format
        // 0 = UINT8, 1 = UINT16
        bool hrFormat16bit = (flags & 0x01) != 0;

        if (hrFormat16bit && newValue.length() < 3)
            return;
        uint16_t bpm;
        if (hrFormat16bit) {
            // 16-bit heart rate value
            bpm = (uint16_t)(((uint8_t)newValue[2] << 8) | (uint8_t)newValue[1]);
            index = 3;
        } else {
            // 8-bit heart rate value
            bpm = (uint8_t)newValue[1];
            index = 2;
        }
        if (bpm > 255)
            return;
        publishHeartRate(bpm);

        // Bit 3: Energy Expended Status
        // If set, 2 bytes of Energy Expended follow the HR value
        bool energyExpendedPresent = (flags & 0x08) != 0;
        if (energyExpendedPresent) {
            index += 2; // Skip 2 bytes of energy expended
        }

        // Bit 4: RR-Interval
        // If set, one or more RR-Interval values are present (2 bytes each)
        // RR-Interval is in units of 1/1024 seconds
        bool rrIntervalPresent = (flags & 0x10) != 0;
        if (rrIntervalPresent) {
            while (index + 1 < newValue.length()) {
                uint16_t rrRaw = (uint16_t)(((uint8_t)newValue[index + 1] << 8) | (uint8_t)newValue[index]);
                // Convert from 1/1024 seconds to milliseconds
                double rrMs = (rrRaw / 1024.0) * 1000.0;
                emit debug(QStringLiteral("RR-Interval: ") + QString::number(rrMs, 'f', 1) + QStringLiteral(" ms"));
                emit rrIntervalReceived(rrMs);
                index += 2;
            }
        }
    }

    emit debug(QStringLiteral("Current heart: ") + QString::number(Heart.value()));
}

void heartratebelt::publishHeartRate(uint16_t bpm) {
    Heart = bpm;
    // 0 is what some chest straps send without skin contact: not a heart rate
    if (Heart.value() > 0) {
        lastHeartRateTime = QDateTime::currentDateTime();
        if (heartRateSilent) {
            heartRateSilent = false;
            emit debug(QStringLiteral("heart rate is back"));
            if (homeform::singleton())
                homeform::singleton()->setToastRequested(
                    QObject::tr("%1 (HR sensor) connected!").arg(bluetoothDevice.name()));
        }
    }
    emit heartRate((uint8_t)Heart.value());
}

void heartratebelt::stateChanged(QLowEnergyService::ServiceState state) {
    QMetaEnum metaEnum = QMetaEnum::fromType<QLowEnergyService::ServiceState>();
    emit debug(QStringLiteral("BTLE stateChanged ") + QString::fromLocal8Bit(metaEnum.valueToKey(state)));

    if (state == QLowEnergyService::ServiceDiscovered) {
        // Check if this is the Battery Service
        QLowEnergyService* service = qobject_cast<QLowEnergyService*>(sender());
        if (service && service == gattBatteryService) {
            // Handle Battery Service
            auto characteristics_list = gattBatteryService->characteristics();
            for (const QLowEnergyCharacteristic &c : qAsConst(characteristics_list)) {
                emit debug(QStringLiteral("battery characteristic ") + c.uuid().toString());
            }

            connect(gattBatteryService, &QLowEnergyService::characteristicChanged, this,
                    &heartratebelt::characteristicChanged);
            connect(gattBatteryService,
                    static_cast<void (QLowEnergyService::*)(QLowEnergyService::ServiceError)>(&QLowEnergyService::error),
                    this, &heartratebelt::errorService);

            // Enable notifications for battery level
            for (const QLowEnergyCharacteristic &c : qAsConst(characteristics_list)) {
                if ((c.properties() & QLowEnergyCharacteristic::Notify) == QLowEnergyCharacteristic::Notify) {
                    QByteArray descriptor;
                    descriptor.append((char)0x01);
                    descriptor.append((char)0x00);
                    gattBatteryService->writeDescriptor(
                        c.descriptor(QBluetoothUuid::ClientCharacteristicConfiguration), descriptor);
                }
            }
            return;
        }

        if (!service || service != gattCommunicationChannelService) {
            return;
        }

        const QBluetoothUuid notifyUuid =
            gloryFit ? gloryFitNotifyUuid : QBluetoothUuid(QBluetoothUuid::HeartRateMeasurement);
        gattNotifyCharacteristic = service->characteristic(notifyUuid);
        if (!gattNotifyCharacteristic.isValid()) {
            if (!m_heartRateDiagnostic.isEmpty())
                m_heartRateDiagnostic = tr("Mi Watch: brak charakterystyki pomiarowej 2A37.");
            emit debug(QStringLiteral("Heart rate notification characteristic unavailable"));
            return;
        }

        const auto cccd = gattNotifyCharacteristic.descriptor(QBluetoothUuid::ClientCharacteristicConfiguration);
        if (gloryFit) {
            gloryFitCommand = service->characteristic(gloryFitCommandUuid);
            const auto commandProperties = gloryFitCommand.properties();
            const bool canWriteWithoutResponse = commandProperties.testFlag(QLowEnergyCharacteristic::WriteNoResponse);
            const bool canWriteWithResponse = commandProperties.testFlag(QLowEnergyCharacteristic::Write);
            if (!cccd.isValid() || !gattNotifyCharacteristic.properties().testFlag(QLowEnergyCharacteristic::Notify) ||
                (!canWriteWithResponse && !canWriteWithoutResponse)) {
                emit debug(QStringLiteral("GloryFit live heart rate characteristics unavailable"));
                return;
            }
            // KW66 exposes 33F1 with acknowledged writes. Other GloryFit watches may use unacknowledged writes.
            gloryFitWriteMode = canWriteWithoutResponse ? QLowEnergyService::WriteWithoutResponse
                                                       : QLowEnergyService::WriteWithResponse;
        }

        // establish hook into notifications
        connect(gattCommunicationChannelService, &QLowEnergyService::characteristicChanged, this,
                &heartratebelt::characteristicChanged);
        connect(gattCommunicationChannelService, &QLowEnergyService::characteristicWritten, this,
                &heartratebelt::characteristicWritten);
        connect(gattCommunicationChannelService,
                static_cast<void (QLowEnergyService::*)(QLowEnergyService::ServiceError)>(&QLowEnergyService::error),
                this, &heartratebelt::errorService);
        connect(gattCommunicationChannelService, &QLowEnergyService::descriptorWritten, this,
                &heartratebelt::descriptorWritten);

        QByteArray descriptor;
        descriptor.append((char)0x01);
        descriptor.append((char)0x00);
        service->writeDescriptor(cccd, descriptor);
    }
}

void heartratebelt::descriptorWritten(const QLowEnergyDescriptor &descriptor, const QByteArray &newValue) {
    emit debug(QStringLiteral("descriptorWritten ") + descriptor.name() + " " + newValue.toHex(' '));

    if (gloryFit && !disconnectingForGood && !gloryFitMeasuring && !gloryFitStartTimer.isActive() &&
        !gloryFitPassiveTimer.isActive() && sender() == gattCommunicationChannelService &&
        descriptor == gattNotifyCharacteristic.descriptor(QBluetoothUuid::ClientCharacteristicConfiguration) &&
        newValue == QByteArray::fromHex("0100")) {
        if (sharedMeasurement) {
            emit debug(QStringLiteral("Listening first for heart rate from a shared GloryFit connection"));
            gloryFitPassiveTimer.start(4000);
        } else {
            beginGloryFitMeasurement();
        }
    }
}

void heartratebelt::characteristicWritten(const QLowEnergyCharacteristic &characteristic, const QByteArray &newValue) {
    Q_UNUSED(characteristic);
    emit debug(QStringLiteral("characteristicWritten ") + newValue.toHex(' '));
}

void heartratebelt::serviceScanDone(void) {
    emit debug(QStringLiteral("serviceScanDone"));

    const auto services = m_control->services();
    const QBluetoothUuid standardHeartRateService(QBluetoothUuid::HeartRate);
    const QString name = bluetoothDevice.name();
    const bool miWatch = name.startsWith(QStringLiteral("Mi Watch"), Qt::CaseInsensitive) ||
                         name.startsWith(QStringLiteral("Mi ColorS"), Qt::CaseInsensitive) ||
                         name.contains(QStringLiteral("XMWTCL02"), Qt::CaseInsensitive) ||
                         name.startsWith(QStringLiteral("Xiaomi Mi Watch"), Qt::CaseInsensitive);
    gloryFit = !miWatch && !services.contains(standardHeartRateService) && services.contains(gloryFitService);
    if (miWatch) {
        for (const QBluetoothUuid &uuid : services)
            emit debug(QStringLiteral("Mi Watch GATT service: ") + uuid.toString());
        if (!services.contains(standardHeartRateService)) {
            m_heartRateDiagnostic = tr("Mi Watch: wykryto Bluetooth, ale brak standardowej usługi pulsu (180D).");
            emit debug(QStringLiteral("Mi Watch: standard 180D heart rate service unavailable; vendor protocol not implemented."));
        } else {
            m_heartRateDiagnostic = tr("Mi Watch: usługa pulsu wykryta. Oczekiwanie na pomiar.");
        }
    }
    const QBluetoothUuid heartRateService = gloryFit ? gloryFitService : standardHeartRateService;

    for (const QBluetoothUuid &s : services) {
        qDebug() << QStringLiteral("heartRateBelt services ") << s.toString();
        if (s == heartRateService) {
            gattCommunicationChannelService = m_control->createServiceObject(s, m_control);
            if (gattCommunicationChannelService) {
                connect(gattCommunicationChannelService, &QLowEnergyService::stateChanged, this,
                        &heartratebelt::stateChanged);
                gattCommunicationChannelService->discoverDetails();
            }
        } else if (s == QBluetoothUuid::BatteryService) {
            QBluetoothUuid _gattBatteryServiceId(QBluetoothUuid::BatteryService);
            gattBatteryService = m_control->createServiceObject(_gattBatteryServiceId);
            connect(gattBatteryService, &QLowEnergyService::stateChanged, this,
                    &heartratebelt::stateChanged);
            gattBatteryService->discoverDetails();
        }
    }
}

void heartratebelt::errorService(QLowEnergyService::ServiceError err) {
    QMetaEnum metaEnum = QMetaEnum::fromType<QLowEnergyService::ServiceError>();
    emit debug(QStringLiteral("heartratebelt::errorService") + QString::fromLocal8Bit(metaEnum.valueToKey(err)) +
               m_control->errorString());
}

void heartratebelt::error(QLowEnergyController::Error err) {
    QMetaEnum metaEnum = QMetaEnum::fromType<QLowEnergyController::Error>();
    emit debug(QStringLiteral("heartratebelt::error") + QString::fromLocal8Bit(metaEnum.valueToKey(err)) +
               m_control->errorString());
}

void heartratebelt::deviceDiscovered(const QBluetoothDeviceInfo &device) {
    QSettings settings;
    
    emit debug(QStringLiteral("Found new device: ") + device.name() + QStringLiteral(" (") +
               device.address().toString() + ')');

    // No "connected!" here: nothing is connected yet. bluetooth::connectHeartRateBelt() says it on the first
    // heart rate

    // if(device.name().startsWith(heartRateBeltName))
    {
        bluetoothDevice = device;
        m_control = QLowEnergyController::createCentral(bluetoothDevice, this);
        connect(m_control, &QLowEnergyController::serviceDiscovered, this, &heartratebelt::serviceDiscovered);
        connect(m_control, &QLowEnergyController::discoveryFinished, this, &heartratebelt::serviceScanDone);
        connect(m_control,
                static_cast<void (QLowEnergyController::*)(QLowEnergyController::Error)>(&QLowEnergyController::error),
                this, &heartratebelt::error);
        connect(m_control, &QLowEnergyController::stateChanged, this, &heartratebelt::controllerStateChanged);

        connect(m_control,
                static_cast<void (QLowEnergyController::*)(QLowEnergyController::Error)>(&QLowEnergyController::error),
                this, [this](QLowEnergyController::Error error) {
                    Q_UNUSED(error);
                    Q_UNUSED(this);
                    emit debug(QStringLiteral("Cannot connect to remote device."));
                    emit disconnected();
                });
        connect(m_control, &QLowEnergyController::connected, this, [this]() {
            Q_UNUSED(this);
            emit debug(QStringLiteral("Controller connected. Search services..."));
            m_control->discoverServices();
        });
        connect(m_control, &QLowEnergyController::disconnected, this, [this]() {
            Q_UNUSED(this);
            emit debug(QStringLiteral("LowEnergy controller disconnected"));
            emit disconnected();
        });

        // Connect
        m_control->connectToDevice();
        return;
    }
}

bool heartratebelt::hasFreshHeartRate() {
    return connected() && Heart.value() > 0 && lastHeartRateTime.isValid() &&
           lastHeartRateTime.msecsTo(QDateTime::currentDateTime()) <= NO_HEART_RATE_TIMEOUT;
}

bool heartratebelt::connected() {
    if (!m_control) {
        return false;
    }
    return m_control->state() == QLowEnergyController::DiscoveredState;
}

void heartratebelt::controllerStateChanged(QLowEnergyController::ControllerState state) {
    qDebug() << QStringLiteral("controllerStateChanged") << state;
    
    if (state == QLowEnergyController::ConnectingState) {
        connectingTime = QDateTime::currentDateTime();
    } else {
        connectingTime = QDateTime();  // Reset timestamp for other states
    }
    
    if (state == QLowEnergyController::UnconnectedState) {
        if (!m_heartRateDiagnostic.isEmpty())
            m_heartRateDiagnostic = tr("Mi Watch: rozłączony. Sprawdź połączenie w Mi Fitness.");
        gloryFitPassiveTimer.stop();
        gloryFitStartTimer.stop();
        gloryFitMeasuring = false;
        gloryFitCommand = {};
        gattNotifyCharacteristic = {};
        if (gattCommunicationChannelService) {
            gattCommunicationChannelService->deleteLater();
            gattCommunicationChannelService = nullptr;
        }
    }

    if (state == QLowEnergyController::UnconnectedState && m_control && !disconnectingForGood) {
        qDebug() << QStringLiteral("trying to connect back again...");
        connectBackLater();
    }
}
