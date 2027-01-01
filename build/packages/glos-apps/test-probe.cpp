#include "probe.h"
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <unistd.h>

using namespace Qt::StringLiterals;
using namespace Probe;

class ProbeTest : public QObject {
    Q_OBJECT
    QTemporaryDir dir;
    void put(const QString &path, const QByteArray &text) { const QString p = dir.path() + path; QDir().mkpath(p.section(u'/', 0, -2)); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(text); }
    void process(int pid, int parent, const char *name, qint64 cpu, const char *card = nullptr) {
        const QString in = u"/proc/"_s + QString::number(pid);
        put(in + u"/stat"_s, QByteArray::number(pid) + " (" + name + ") S " + QByteArray::number(parent) + " 1 1 0 -1 4194560 1 0 0 0 " + QByteArray::number(cpu) + " 0 0 0 20 0 1 0 " + QByteArray::number(pid * 10) + " 1000 500 1 1");
        put(in + u"/statm"_s, "1000 500 200 1 0 100 0");
        put(in + u"/cmdline"_s, QByteArray(name) + '\0');
        if (card) { QDir().mkpath(dir.path() + in + u"/fd"_s); for (const char *fd : {"5", "6"}) { QFile::remove(dir.path() + in + u"/fd/"_s + QString::fromLatin1(fd)); QVERIFY(symlink("/dev/dri/renderD128", (dir.path() + in + u"/fd/"_s + QString::fromLatin1(fd)).toLocal8Bit().constData()) == 0); put(in + u"/fdinfo/"_s + QString::fromLatin1(fd), card); } }
    }
    QString graphics(const char *where, const char *maker) { const QString in = u"/sys/bus/pci/devices/"_s + QString::fromLatin1(where) + u'/'; put(in + u"class"_s, "0x030000\n"); put(in + u"vendor"_s, QByteArray(maker) + '\n'); put(in + u"driver/x"_s, ""); return in; }
    static Process p(int pid, int parent, const char *path, bool mine = true, QStringList words = {}) { Process x; x.pid = pid; x.parent = parent; x.path = QString::fromUtf8(path); x.name = x.path.section(u'/', -1).left(15); x.mine = mine; x.words = words; return x; }
private slots:
    void init() { QDir(dir.path()).removeRecursively(); QDir().mkpath(dir.path() + u"/proc"_s); put(u"/proc/stat"_s, "cpu  100 0 50 800 50 0 0 0 0 0\n"); put(u"/proc/meminfo"_s, "MemTotal:       16000000 kB\nMemFree: 1 kB\nMemAvailable:   12000000 kB\n"); Reader::nvidia = nullptr; }
    void basics() {
        put(u"/proc/diskstats"_s, " 259 0 nvme0n1 1 1 1000 1 1 1 500 1 0 1 1\n 259 1 nvme0n1p1 1 1 1000 1 1 1 500 1 0 1 1\n 8 0 sda 1 1 10 1 1 1 0 1 0 1 1\n 254 0 dm-0 1 1 9 1 1 1 9 1 0 1 1\n");
        put(u"/proc/net/dev"_s, "Inter-| x\n face |x\n    lo: 900 1 0 0 0 0 0 0 900 1\n wlan0: 700 1 0 0 0 0 0 0 300 1\n  tun0: 50 1 0 0 0 0 0 0 50 1\n");
        put(u"/sys/class/net/wlan0/device/x"_s, "");
        const auto r = Reader(dir.path()).read(false, false);
        QCOMPARE(r.cpuBusy, 150.0); QCOMPARE(r.cpuAll, 1000.0); QCOMPARE(r.memUsed, 4000000.0 * 1024); QCOMPARE(r.disk, 1510.0 * 512); QCOMPARE(r.net, 1000.0); QVERIFY(r.cards.isEmpty()); QCOMPARE(r.heat, -1);
    }
    void memory() { // its own part of what is shared, where the kernel tells it
        static const double page = sysconf(_SC_PAGESIZE);
        process(51, 1, "a", 1); process(52, 1, "b", 1); put(u"/proc/52/smaps_rollup"_s, "55d0-7ffc ---p 0 00:00 0 [rollup]\nRss:  800 kB\nPss:  300 kB\nPss_Dirty:  100 kB\n");
        for (const auto &x : Reader(dir.path()).read(false, false).all) { QCOMPARE(x.own, x.pid == 52 ? 300.0 * 1024 : 300 * page); QCOMPARE(x.shared, x.pid == 52 ? 0.0 : 200 * page); }
    }
    void oddNames() { process(50, 1, "a ) b (", 7); const auto r = Reader(dir.path()).read(false, false); QCOMPARE(r.all.size(), 1); QCOMPARE(r.all[0].name, u"a ) b ("_s); QCOMPARE(r.all[0].cpu, 7.0); QCOMPARE(r.all[0].born, 500ull); }
    void amd() {
        const QString in = graphics("0000:03:00.0", "0x1002"); put(in + u"gpu_busy_percent"_s, "37\n"); put(in + u"drm/card1/card1-DP-1/x"_s, "");
        process(60, 1, "game", 1, "pos: 0\ndrm-driver: amdgpu\ndrm-client-id: 9\ndrm-pdev: 0000:03:00.0\ndrm-engine-gfx: 5000000 ns\ndrm-engine-dec: 100 ns\n");
        const auto r = Reader(dir.path()).read(true, false); QCOMPARE(r.cards.size(), 1); QCOMPARE(r.cards[0].busy, 37.0); QCOMPARE(r.all[0].gpu, (QHash<QString, double>{{u"0000:03:00.0"_s, 5000000.0}})); // two holds on the same work count once
    }
    void intelOlder() {
        put(graphics("0000:00:02.0", "0x8086") + u"drm/card0/gt/gt0/rc6_residency_ms"_s, "123456\n");
        process(61, 1, "game", 1, "drm-driver: i915\ndrm-client-id: 9\ndrm-engine-render: 777 ns\ndrm-engine-capacity-video: 2\n");
        const auto r = Reader(dir.path()).read(true, false); QCOMPARE(r.cards[0].idle, 123456.0); QCOMPARE(r.cards[0].busy, -1.0); QCOMPARE(r.all[0].gpu, (QHash<QString, double>{{u"0000:00:02.0"_s, 777.0}})); // it did not say on which card
    }
    void intelNewer() {
        put(graphics("0000:00:02.0", "0x8086") + u"tile0/gt0/gtidle/idle_residency_ms"_s, "500\n");
        process(62, 1, "game", 1, "drm-driver: xe\ndrm-client-id: 9\ndrm-cycles-rcs: 19200000\ndrm-total-cycles-rcs: 99999999\n");
        const auto r = Reader(dir.path()).read(true, false); QCOMPARE(r.cards[0].idle, 500.0); QCOMPARE(r.all[0].gpu.value(u"0000:00:02.0"_s), 1e9);
    }
    void nvidia() {
        graphics("0000:01:00.0", "0x10de"); process(63, 1, "game", 1);
        Reader::nvidia = [](const QString &where, double *busy, QHash<int, double> *each) { if (where != u"0000:01:00.0") return false; *busy = 64; each->insert(63, 60); return true; };
        const auto r = Reader(dir.path()).read(true, false); QCOMPARE(r.cards[0].busy, 64.0); QCOMPARE(r.all[0].gpuNow.value(u"0000:01:00.0"_s), 60.0);
    }
    void twoCards() { // each has its own numbers, and a card without a driver has none
        put(graphics("0000:00:02.0", "0x8086") + u"drm/card1/gt/gt0/rc6_residency_ms"_s, "9\n"); graphics("0000:01:00.0", "0x10de"); put(u"/sys/bus/pci/devices/0000:05:00.0/class"_s, "0x030000\n");
        process(64, 1, "game", 1, "drm-driver: i915\ndrm-client-id: 9\ndrm-pdev: 0000:00:02.0\ndrm-engine-render: 777 ns\n");
        Reader::nvidia = [](const QString &, double *busy, QHash<int, double> *each) { *busy = 80; each->insert(64, 70); return true; };
        const auto r = Reader(dir.path()).read(true, false);
        QCOMPARE(r.cards.size(), 2); QCOMPARE(r.cards[0].where, u"0000:00:02.0"_s); QCOMPARE(r.cards[0].idle, 9.0); QCOMPARE(r.cards[0].busy, -1.0); QCOMPARE(r.cards[1].maker, u"0x10de"_s); QCOMPARE(r.cards[1].busy, 80.0);
        QCOMPARE(r.all[0].gpu.value(u"0000:00:02.0"_s), 777.0); QCOMPARE(r.all[0].gpuNow.value(u"0000:01:00.0"_s), 70.0);
    }
    void asleep() { // nobody asks it anything
        const QString in = graphics("0000:01:00.0", "0x10de"); put(in + u"power/runtime_status"_s, "suspended\n"); put(in + u"gpu_busy_percent"_s, "99\n");
        bool asked = false; Reader::nvidia = [&](const QString &, double *, QHash<int, double> *) { return asked = true; };
        QCOMPARE(Reader(dir.path()).read(true, false).cards[0].busy, 0.0); QVERIFY(!asked);
    }
    void battery() {
        const QString b = u"/sys/class/power_supply/BAT0/"_s;
        put(b + u"type"_s, "Battery\n"); put(b + u"capacity"_s, "82\n"); put(b + u"status"_s, "Discharging\n"); put(b + u"energy_now"_s, "41000000\n"); put(b + u"energy_full"_s, "50000000\n"); put(b + u"power_now"_s, "8200000\n");
        put(u"/sys/class/power_supply/mouse/type"_s, "Battery\n"); put(u"/sys/class/power_supply/mouse/scope"_s, "Device\n"); put(u"/sys/class/power_supply/mouse/capacity"_s, "5\n");
        put(u"/sys/class/hwmon/hwmon0/name"_s, "nvme\n"); put(u"/sys/class/hwmon/hwmon0/temp1_input"_s, "70000\n"); put(u"/sys/class/hwmon/hwmon1/name"_s, "k10temp\n"); put(u"/sys/class/hwmon/hwmon1/temp1_input"_s, "46250\n");
        auto r = Reader(dir.path()).read(false, false); QCOMPARE(r.charge, 82); QCOMPARE(r.minutes, 300); QVERIFY(!r.charging); QCOMPARE(r.heat, 46);
        put(b + u"status"_s, "Charging\n"); r = Reader(dir.path()).read(false, false); QVERIFY(r.charging); QCOMPARE(r.minutes, 66);
        put(b + u"status"_s, "Full\n"); r = Reader(dir.path()).read(false, false); QCOMPARE(r.minutes, -1);
    }
    void inside() { // much like a Dell Inspiron 7420
        const auto told = [&](const char *part) { QStringList l; for (const auto &f : Reader(dir.path()).about(QString::fromLatin1(part))) l << f.name + u" | "_s + f.tell; return l; };
        for (const char *k : {"cpu", "mem", "gpu", "disk", "net"}) QCOMPARE(told(k), QStringList());
        QByteArray cpu; // two cores that do two things at once, and one that does not
        for (const char *core : {"0", "0", "1", "1", "8"}) cpu += "processor\t: 0\nmodel name\t: 12th Gen Intel(R) Core(TM) i7-1255U\nphysical id\t: 0\ncore id\t\t: " + QByteArray(core) + "\n\n";
        put(u"/proc/cpuinfo"_s, cpu); put(u"/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq"_s, "4700000\n"); put(u"/sys/devices/system/cpu/cpu8/cpufreq/cpuinfo_max_freq"_s, "3500000\n");
        QCOMPARE(told("cpu"), QStringList{u"Intel Core i7-1255U | 3 cores, up to 4.7 GHz"_s});
        for (const auto &[from, to] : {std::pair{"AMD Ryzen 7 250 w/ Radeon 780M Graphics", "AMD Ryzen 7 250"}, {"AMD Ryzen 5 3600 6-Core Processor", "AMD Ryzen 5 3600"}, {"Intel(R) Core(TM) i3-8130U CPU @ 2.20GHz", "Intel Core i3-8130U"}, {"Intel(R) Core(TM) Ultra 7 155H", "Intel Core Ultra 7 155H"}}) {
            put(u"/proc/cpuinfo"_s, "model name : " + QByteArray(from) + "\n");
            QCOMPARE(Reader(dir.path()).about(u"cpu"_s).value(0).name, QString::fromLatin1(to));
        }
        const auto module = [](int n, const char *size, const char *maker) { const QByteArray k = "E:MEMORY_DEVICE_" + QByteArray::number(n) + '_'; return k + "SIZE=" + size + '\n' + k + "TYPE=DDR4\n" + k + "TYPE_DETAIL=Synchronous\n" + k + "MANUFACTURER=" + maker + '\n' + k + "SPEED_MTS=3200\n" + k + "CONFIGURED_SPEED_MTS=3200\n"; };
        put(u"/run/udev/data/+dmi:id"_s, module(0, "8589934592", "80AD000080AD") + "E:MEMORY_DEVICE_1_PRESENT=0\nE:MEMORY_DEVICE_1_MANUFACTURER=Not Specified\n");
        QCOMPARE(told("mem"), QStringList{u"SK hynix | 8 GB, DDR4, 3200 MT/s"_s});
        put(u"/run/udev/data/+dmi:id"_s, module(0, "8589934592", "Samsung") + module(1, "8589934592", "80CE000080CE") + module(2, "17179869184", "ABCD0000ABCD"));
        QCOMPARE(told("mem"), (QStringList{u"Samsung | 2 \u00d7 8 GB, DDR4, 3200 MT/s"_s, u"The maker is not given | 16 GB, DDR4, 3200 MT/s"_s}));
        put(u"/usr/share/hwdata/pci.ids"_s, "# x\n1002  Advanced Micro Devices, Inc. [AMD/ATI]\n\t15bf  Phoenix1\n10de  NVIDIA Corporation\n\t1faa  TU117M [GeForce MX550]\n8086  Intel Corporation\n\t46a8  Alder Lake-UP3 GT2 [Iris Xe Graphics]\n\t51f0  Alder Lake-P PCH CNVi WiFi\n\t\t8086 0094  Wi-Fi 6 AX201 160MHz\n\t\t1028 0094  Not this\n\t51f1  Next\n\t\t8086 0099  Not this either\n");
        const auto card = [&](const QString &in, const char *kind, const char *maker, const char *is, const char *version = "0x0b1a") { put(in + u"/class"_s, kind); put(in + u"/vendor"_s, maker); put(in + u"/device"_s, is); put(in + u"/subsystem_vendor"_s, QByteArray(version) == "0x0b1a" ? "0x1028" : "0x8086"); put(in + u"/subsystem_device"_s, version); };
        const QString bus = u"/sys/bus/pci/devices/"_s;
        card(bus + u"0000:00:02.0"_s, "0x030000\n", "0x8086\n", "0x46a8\n"); put(bus + u"0000:00:02.0/driver/x"_s, "");
        card(bus + u"0000:01:00.0"_s, "0x030200\n", "0x10de\n", "0x1faa\n"); put(bus + u"0000:01:00.0/driver/x"_s, ""); put(bus + u"0000:01:00.0/power/runtime_status"_s, "suspended\n");
        card(bus + u"0000:00:14.3"_s, "0x028000\n", "0x8086\n", "0x51f0\n");
        QCOMPARE(told("gpu"), (QStringList{u"Intel Iris Xe Graphics | Built in"_s, u"NVIDIA GeForce MX550 | Separate card, resting"_s}));
        card(bus + u"0000:02:00.0"_s, "0x030000\n", "0x1002\n", "0x15bf\n"); card(bus + u"0000:03:00.0"_s, "0x030000\n", "0x1002\n", "0x9999\n"); card(bus + u"0000:04:00.0"_s, "0x030000\n", "0x9999\n", "0x9999\n");
        QCOMPARE(told("gpu").mid(2), (QStringList{u"AMD Phoenix1 | Not in use"_s, u"AMD | Not in use"_s, u"A graphics card without a known name | Not in use"_s}));
        card(u"/sys/class/net/wlan0/device"_s, "0x028000\n", "0x8086\n", "0x51f0\n", "0x0094"); put(u"/sys/class/net/wlan0/wireless/x"_s, ""); put(u"/sys/class/net/lo/mtu"_s, "1");
        QCOMPARE(told("net"), QStringList{u"Intel Wi-Fi 6 AX201 160MHz | Wi-Fi"_s});
        put(u"/sys/block/nvme0n1/size"_s, "1000215216\n"); put(u"/sys/block/nvme0n1/device/model"_s, "KBG50ZNS512G NVMe KIOXIA 512GB          \n"); put(u"/sys/block/nvme0n1/queue/rotational"_s, "0\n");
        put(u"/sys/block/sda/size"_s, "1953525168\n"); put(u"/sys/block/sda/device/model"_s, "ST1000LM035\n"); put(u"/sys/block/sda/queue/rotational"_s, "1\n"); put(u"/sys/block/zram0/size"_s, "999\n"); put(u"/sys/block/sr0/size"_s, "999\n"); put(u"/sys/block/sdb/size"_s, "0\n");
        QCOMPARE(told("disk"), (QStringList{u"KBG50ZNS512G NVMe KIOXIA 512GB | SSD, 512 GB"_s, u"ST1000LM035 | Hard disk, 1 TB"_s}));
    }
    void belonging() {
        const QString a = dir.path() + u"/apps/"_s;
        put(u"/apps/firefox.desktop"_s, "[Desktop Entry]\nName=Firefox\nGenericName=Web Browser\nExec=/usr/lib/firefox/firefox %u\nIcon=firefox\n[Desktop Action x]\nName=Private\nExec=no\n");
        put(u"/apps/org.gnome.TextEditor.desktop"_s, "[Desktop Entry]\nName=Text Editor\nExec=gnome-text-editor %U\n");
        put(u"/apps/htop.desktop"_s, "[Desktop Entry]\nName=Htop\nExec=htop\nTerminal=true\n");
        put(u"/apps/glos-terminal.desktop"_s, "[Desktop Entry]\nName=Terminal\nExec=glos-terminal\nStartupWMClass=glos-terminal\n");
        put(u"/apps/org.quickshell.desktop"_s, "[Desktop Entry]\nName=Quickshell\nExec=quickshell\nNoDisplay=true\n");
        put(u"/apps/glos-settings.desktop"_s, "[Desktop Entry]\nName=Settings\nExec=glos-settings\n");
        put(u"/apps/sync.desktop"_s, "[Desktop Entry]\nName=Syncthing\nExec=env A=1 syncthing serve\n");
        put(u"/apps/com.spotify.Client.desktop"_s, "[Desktop Entry]\nName=Spotify\nExec=/usr/bin/flatpak run com.spotify.Client\n");
        const auto apps = Apps::read({a.chopped(1)});
        QCOMPARE(apps.byId.size(), 7);
        QList<Process> all{p(1, 0, "/usr/lib/systemd/systemd", false), p(10, 1, "/usr/bin/Hyprland"), p(11, 10, "/usr/bin/quickshell"), p(12, 11, "/usr/bin/quickshell"), p(20, 1, "/usr/lib/firefox/firefox"), p(21, 20, "/usr/lib/firefox/firefox"), p(22, 20, "/usr/lib/firefox/plugin-container"),
            p(30, 1, "/usr/bin/glos-app"), p(31, 30, "/usr/bin/bash"), p(32, 31, "/usr/bin/htop"), p(33, 31, "/usr/lib/firefox/firefox"), p(34, 31, "/home/me/count"), p(40, 1, "/usr/bin/python3.13", true, {u"/usr/bin/python3"_s, u"/usr/bin/gnome-text-editor"_s}), p(50, 1, "/usr/bin/syncthing"), p(51, 1, "/home/me/tool-box"), p(52, 1, "/usr/bin/pipewire"), p(53, 1, "/app/bin/x"), p(54, 1, "/home/me/games/thing")};
        all[16].flatpak = u"com.spotify.Client"_s;
        QHash<QString, Group> g;
        const auto of = Probe::sort(all, {{20, u"firefox"_s, u"Web"_s}, {30, u"glos-terminal"_s, u""_s}, {12, u"glos-settings"_s, u""_s}, {40, u"org.gnome.TextEditor"_s, u""_s}, {54, u"steam_app_4"_s, u"Great Game"_s}}, apps, &g);
        const QHash<int, QString> want{{1, u"glos"_s}, {10, u"glos"_s}, {11, u"glos"_s}, {12, u"glos-settings"_s}, {20, u"firefox"_s}, {21, u"firefox"_s}, {22, u"firefox"_s}, {30, u"glos-terminal"_s}, {31, u"glos-terminal"_s}, {32, u"glos-terminal"_s}, {33, u"firefox"_s}, {34, u"glos-terminal"_s}, {40, u"org.gnome.TextEditor"_s}, {50, u"sync"_s}, {51, u"program:tool-box"_s}, {52, u"glos"_s}, {53, u"com.spotify.Client"_s}, {54, u"window:steam_app_4"_s}};
        for (auto it = want.cbegin(); it != want.cend(); ++it) QCOMPARE(QString::number(it.key()) + of.value(it.key()), QString::number(it.key()) + it.value());
        QCOMPARE(g[u"firefox"_s].name, u"Firefox"_s); QCOMPARE(g[u"firefox"_s].does, u"Web Browser"_s); QVERIFY(g[u"firefox"_s].windowed); QVERIFY(!g[u"sync"_s].windowed); QCOMPARE(g[u"program:tool-box"_s].name, u"Tool box"_s); QCOMPARE(g[u"window:steam_app_4"_s].name, u"Great Game"_s);
    }
    void circles() { QHash<QString, Group> g; sort({p(5, 6, "/usr/bin/a"), p(6, 5, "/usr/bin/b")}, {}, {}, &g); QCOMPARE(g[u"glos"_s].pids.size(), 2); }
    void here() { Reader r; const auto a = r.read(true, true); QVERIFY(a.all.size() > 5); QVERIFY(a.memAll > 1e8); QBENCHMARK { r.read(true, true); } }
};
QTEST_GUILESS_MAIN(ProbeTest)
#include "test-probe.moc"
