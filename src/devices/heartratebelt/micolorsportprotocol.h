#ifndef MICOLORSPORTPROTOCOL_H
#define MICOLORSPORTPROTOCOL_H
// Independent minimal implementation of the documented Xiaomi Color Sport wire format.
// Reference: Gadgetbridge xiaomi.proto, XiaomiUuids, XiaomiAuthService,
// XiaomiCharacteristic and XiaomiHealthService (github.com/Freeyourgadget/Gadgetbridge).
#include <QByteArray>
#include <QMap>
#include <QtGlobal>
namespace MiColorSport {
inline QByteArray varint(quint64 v) {
    QByteArray out;
    while (v >= 128) { out.append(char((v & 127) | 128)); v >>= 7; }
    out.append(char(v));
    return out;
}
inline QByteArray number(unsigned field, quint64 value) {
    return varint(quint64(field) << 3) + varint(value);
}
inline QByteArray bytes(unsigned field, const QByteArray &value) {
    return varint((quint64(field) << 3) | 2) + varint(value.size()) + value;
}
inline QByteArray command(unsigned type, unsigned subtype) {
    return number(1, type) + number(2, subtype);
}
inline QByteArray auth(const QByteArray &id) {
    return command(1, 5) + bytes(3, bytes(7, id));
}
inline QByteArray start() { return command(8, 45); }
inline QByteArray stop() { return command(8, 46); }
inline bool readVarint(const QByteArray &b, int &pos, quint64 &v) {
    v = 0;
    for (unsigned shift = 0; shift < 64 && pos < b.size(); shift += 7) {
        const unsigned byte = static_cast<unsigned char>(b.at(pos++));
        if (shift == 63 && byte > 1) return false;
        v |= quint64(byte & 127) << shift;
        if (!(byte & 128)) return true;
    }
    return false;
}
struct Fields {
    QMap<unsigned, quint64> n;
    QMap<unsigned, QByteArray> data;
    bool valid = false;
};
inline Fields parse(const QByteArray &b) {
    Fields result;
    if (b.size() > 8192) return result;
    int pos = 0;
    while (pos < b.size()) {
        quint64 tag = 0, v = 0;
        if (!readVarint(b, pos, tag) || tag < 8 || (tag >> 3) > 0x1fffffff) return result;
        const unsigned field = unsigned(tag >> 3);
        switch (tag & 7) {
        case 0:
            if (!readVarint(b, pos, v)) return result;
            result.n.insert(field, v);
            break;
        case 2:
            if (!readVarint(b, pos, v) || v > quint64(b.size() - pos)) return result;
            result.data.insert(field, b.mid(pos, int(v)));
            pos += int(v);
            break;
        case 1:
            if (b.size() - pos < 8) return result;
            pos += 8; break;
        case 5:
            if (b.size() - pos < 4) return result;
            pos += 4; break;
        default: return result;
        }
    }
    result.valid = true;
    return result;
}
inline bool authAccepted(const Fields &c) {
    if (!c.valid || c.n.value(1) != 1 || c.n.value(2) != 5) return false;
    const auto a = parse(c.data.value(3));
    return a.valid && a.n.value(8) == 1;
}
inline int pulse(const Fields &c) {
    if (!c.valid || c.n.value(1) != 8 || c.n.value(2) != 47) return -1;
    const auto h = parse(c.data.value(10));
    if (!h.valid) return -1;
    const auto stats = parse(h.data.value(39));
    if (!stats.valid || !stats.n.contains(4)) return -1;
    const auto bpm = stats.n.value(4);
    return bpm <= 255 ? int(bpm) : -1;
}
inline QByteArray le16(unsigned n) {
    QByteArray b; b.append(char(n & 255)); b.append(char((n >> 8) & 255)); return b;
}
inline unsigned read16(const QByteArray &b, int offset = 0) {
    return unsigned(static_cast<unsigned char>(b.at(offset))) |
           (unsigned(static_cast<unsigned char>(b.at(offset + 1))) << 8);
}
}
#endif
