#include "probe.h"
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QRegularExpression>
#include <QStorageInfo>
#include <dlfcn.h>
#include <linux/inet_diag.h>
#include <linux/netlink.h>
#include <linux/rtnetlink.h>
#include <linux/sock_diag.h>
#include <linux/tcp.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace Probe {

// ---- Apps
Apps Apps::read(const QStringList &folders) {
    Apps all;
    for (const auto &d : folders) {
        QDirIterator it(d, {u"*.desktop"_s}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            QFile f(it.next());
            App a;
            a.id = QString(f.fileName().mid(d.size() + 1)).replace(u'/', u'-').chopped(8);
            a.file = f.fileName();
            if (all.byId.contains(a.id) || !f.open(QIODevice::ReadOnly)) continue;
            bool main = false, text = false;
            QString run, window, kind;
            while (!f.atEnd()) {
                const QString l = QString::fromUtf8(f.readLine()).trimmed();
                if (l.startsWith(u'[')) main = l == u"[Desktop Entry]";
                else if (!main) continue;
                else if (l.startsWith(u"Name=")) a.name = l.mid(5);
                else if (l.startsWith(u"Icon=")) a.icon = l.mid(5);
                else if (l.startsWith(u"GenericName=")) kind = l.mid(12);
                else if (l.startsWith(u"Comment=")) a.does = l.mid(8);
                else if (l.startsWith(u"Exec=")) run = l.mid(5);
                else if (l.startsWith(u"StartupWMClass=")) window = l.mid(15);
                else if (l == u"NoDisplay=true" || l == u"Hidden=true") a.hidden = true;
                else if (l == u"Terminal=true") text = true;
            }
            if (!kind.isEmpty()) a.does = kind;
            if (text) continue; // it runs inside a terminal, and belongs to that
            all.byId.insert(a.id, a);
            const auto add = [](QHash<QString, QString> &h, const QString &k, const QString &id, bool strong) { if (!k.isEmpty() && (strong || !h.contains(k.toLower()))) h.insert(k.toLower(), id); };
            add(all.byWindow, a.id, a.id, !a.hidden);
            add(all.byWindow, window, a.id, !a.hidden);
            add(all.byWindow, a.id.section(u'.', -1), a.id, false);
            if (a.hidden) continue; // helpers of other programs
            QStringList words = run.split(u' ', Qt::SkipEmptyParts);
            while (!words.isEmpty() && (words[0] == u"env" || words[0].contains(u'='))) words.removeFirst();
            if (words.isEmpty() || words[0].endsWith(u"flatpak")) continue;
            add(all.byProgram, words[0].remove(u'"').section(u'/', -1), a.id, words.size() == 1 || words[1].startsWith(u'%')); // "firefox %u" says more than "firefox --private-window"
        }
    }
    return all;
}
const App *Apps::ofWindow(const QString &name) const {
    const QString id = byWindow.value(name.toLower());
    if (!id.isEmpty()) if (const auto it = byId.constFind(id); it != byId.cend()) return &*it;
    return ofProgram({name});
}
const App *Apps::ofProgram(const QStringList &names) const {
    // These run other programs, and are no apps by themselves.
    static const QRegularExpression runners(u"^(python[\\d.]*|(ba|z|fi|da|k)?sh|perl|ruby|node|java|electron\\d*|wine.*|env|sudo|bwrap|xdg-.*|gio.*|dbus.*|gjs.*|quickshell|qs|hyprland)$"_s, QRegularExpression::CaseInsensitiveOption);
    for (const auto &n : names) {
        if (n.isEmpty() || runners.match(n).hasMatch()) continue;
        const QString id = byProgram.value(n.toLower());
        if (!id.isEmpty()) if (const auto it = byId.constFind(id); it != byId.cend()) return &*it;
    }
    return nullptr;
}

// ---- What belongs together
QHash<int, QString> sort(const QList<Process> &all, const QList<Window> &windows, const Apps &apps, QHash<QString, Group> *groups) {
    const auto pretty = [](QString s) { s = s.section(u'.', -1).replace(u'-', u' ').replace(u'_', u' ').simplified(); return s.isEmpty() ? u"A program"_s : s.left(1).toUpper() + s.mid(1); };
    QHash<int, const Process *> at;
    for (const auto &p : all) at.insert(p.pid, &p);
    groups->clear();
    (*groups)[u"glos"_s] = {u"glos"_s, u"GlOS"_s, u"glos"_s, u"The system itself: windows, glass and taskbar"_s, {}, false, {}};
    const auto from = [&](const App *a) { if (!groups->contains(a->id)) groups->insert(a->id, {a->id, a->name, a->icon, a->does, a->file, false, {}}); return a->id; };

    QHash<int, QString> own; // what a process is by itself
    for (const auto &w : windows) {
        const auto *a = apps.ofWindow(w.name);
        const QString id = a ? from(a) : u"window:"_s + w.name;
        if (!a && !groups->contains(id)) groups->insert(id, {id, w.name.startsWith(u"steam_app") && !w.title.isEmpty() ? w.title : pretty(w.name.endsWith(u".exe", Qt::CaseInsensitive) ? w.name.chopped(4) : w.name), {}, u"A running app"_s, {}, true, {}});
        (*groups)[id].windowed = true;
        if (!own.contains(w.pid)) own.insert(w.pid, id);
    }
    for (const auto &p : all) {
        if (!p.mine || own.contains(p.pid)) continue;
        const App *a = nullptr;
        if (!p.flatpak.isEmpty()) if (const auto it = apps.byId.constFind(p.flatpak); it != apps.byId.cend()) a = &*it;
        if (!a) {
            const auto base = [](const QString &s) { return s.section(u'/', -1); };
            QStringList names{base(p.path), base(p.words.value(0)), p.name};
            for (int i = 1; i < p.words.size(); ++i) if (!p.words[i].startsWith(u'-')) { if (p.words[i].startsWith(u'/')) names << base(p.words[i]); break; } // what an interpreter runs
            a = apps.ofProgram(names);
        }
        if (a) own.insert(p.pid, from(a));
    }
    static const QRegularExpression yours(u"^/(home|opt|tmp|mnt|run/media)/"_s);
    QHash<int, QString> done;
    const std::function<QString(int, int)> find = [&](int pid, int deep) -> QString {
        if (const auto it = done.constFind(pid); it != done.cend()) return *it;
        const auto *p = at.value(pid);
        if (!p || deep > 200) return u"glos"_s;
        QString id = own.value(pid);
        if (id.isEmpty() && p->mine) id = find(p->parent, deep + 1);
        if (id.isEmpty()) id = u"glos"_s;
        if (id == u"glos" && p->mine && yours.match(p->path).hasMatch()) {
            const QString n = p->path.section(u'/', -1);
            id = u"program:"_s + n;
            if (!groups->contains(id)) groups->insert(id, {id, pretty(n), {}, u"A program from your own folders"_s, {}, false, {}});
        }
        done.insert(pid, id);
        return id;
    };
    for (const auto &p : all) (*groups)[find(p.pid, 0)].pids << p.pid;
    for (auto it = groups->begin(); it != groups->end();) it = it->pids.isEmpty() && it->id != u"glos" ? groups->erase(it) : ++it;
    return done;
}

// ---- Reading
QByteArray Reader::file(const QString &path) const {
    QFile f(m_root + path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}
Reading Reader::read(bool gpu, bool net) {
    Reading r;
    const auto cpu = file(u"/proc/stat"_s).split('\n').value(0).simplified().split(' '); // user nice system idle iowait irq softirq steal
    for (int i = 1; i <= 8 && i < cpu.size(); ++i) { const double v = cpu[i].toDouble(); r.cpuAll += v; if (i != 4 && i != 5) r.cpuBusy += v; }
    double free = 0;
    for (const auto &l : file(u"/proc/meminfo"_s).split('\n')) {
        if (l.startsWith("MemTotal:")) r.memAll = l.simplified().split(' ').value(1).toDouble() * 1024;
        else if (l.startsWith("MemAvailable:")) free = l.simplified().split(' ').value(1).toDouble() * 1024;
    }
    r.memUsed = r.memAll - free;
    if (m_root.isEmpty()) { const auto d = QStorageInfo::root(); r.diskFree = d.bytesAvailable(); r.diskAll = d.bytesTotal(); }
    static const QRegularExpression whole(u"^(sd[a-z]+|nvme\\d+n\\d+|vd[a-z]+|xvd[a-z]+|mmcblk\\d+|hd[a-z]+)$"_s);
    for (const auto &l : file(u"/proc/diskstats"_s).split('\n')) {
        const auto w = l.simplified().split(' ');
        if (w.size() > 9 && whole.match(QString::fromLatin1(w[2])).hasMatch()) r.disk += (w[5].toDouble() + w[9].toDouble()) * 512;
    }
    for (const auto &l : file(u"/proc/net/dev"_s).split('\n')) {
        const int c = l.indexOf(':');
        if (c < 0) continue;
        const QString name = QString::fromLatin1(l.left(c).trimmed());
        if (!QFile::exists(m_root + u"/sys/class/net/"_s + name + u"/device"_s)) continue; // real cards only: a VPN's bytes also pass one of those
        const auto w = l.mid(c + 1).simplified().split(' ');
        if (w.size() > 8) r.net += w[0].toDouble() + w[8].toDouble();
    }
    processes(r, gpu, net);
    graphics(r);
    health(r);
    return r;
}
void Reader::processes(Reading &r, bool gpu, bool net) {
    static const double page = sysconf(_SC_PAGESIZE);
    static const QRegularExpression flat(u"app-flatpak-(.+)-\\d+\\.scope"_s);
    const QString proc = m_root + u"/proc/"_s;
    QHash<int, Known> still;
    QHash<qulonglong, int> sockets;
    for (const auto &d : QDir(proc).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::NoSort)) {
        bool number = false;
        Process p;
        p.pid = d.toInt(&number);
        if (!number) continue;
        const QString in = u"/proc/"_s + d;
        const QByteArray s = file(in + u"/stat"_s); // "12 (a (strange) name) S 1 …"
        const int open = s.indexOf('('), shut = s.lastIndexOf(')');
        if (open < 0 || shut < open) continue; // it ended just now
        const auto w = s.mid(shut + 2).split(' ');
        if (w.size() < 22) continue;
        p.parent = w[1].toInt();
        p.cpu = w[11].toDouble() + w[12].toDouble();
        p.born = w[19].toULongLong();
        if (p.pid == 2 || p.parent == 2) continue; // the kernel's own
        auto k = m_known.constFind(p.pid);
        const QString name = QString::fromUtf8(s.mid(open + 1, shut - open - 1));
        if (k != m_known.cend() && k->born == p.born && k->name == name) still.insert(p.pid, *k);
        else {
            struct stat st;
            Known n{p.born, stat((proc + d).toLocal8Bit().constData(), &st) == 0 && (st.st_uid == getuid() || !m_root.isEmpty()), name, {}, {}, {}};
            if (n.mine) {
                n.path = QFile::symLinkTarget(proc + d + u"/exe"_s);
                if (n.path.endsWith(u" (deleted)")) n.path.chop(10); // an update replaced it
                for (const auto &x : file(in + u"/cmdline"_s).split('\0')) if (!x.isEmpty() && n.words.size() < 8) n.words << QString::fromUtf8(x.left(400));
                if (const auto m = flat.match(QString::fromUtf8(file(in + u"/cgroup"_s))); m.hasMatch()) n.flatpak = m.captured(1).replace(u"\\x2d"_s, u"-"_s);
            }
            still.insert(p.pid, n);
        }
        Known &n = still[p.pid];
        p.mine = n.mine; p.name = n.name; p.path = n.path; p.flatpak = n.flatpak; p.words = n.words;
        const auto m = file(in + u"/statm"_s).split(' ');
        if (m.size() > 2) { p.shared = m[2].toDouble() * page; p.own = m[1].toDouble() * page - p.shared; }
        if (p.mine) { // what programs hold together, such as the graphics driver and the fonts, is split between them: counted whole it would stand in every app
            if (n.memory < 0 || (m_turn + p.pid) % 4 == 0) // the kernel has to count, so not every time
                for (const auto &l : file(in + u"/smaps_rollup"_s).split('\n')) if (l.startsWith("Pss:")) { n.memory = l.mid(4).simplified().split(' ')[0].toDouble() * 1024; break; }
            if (n.memory >= 0) { p.own = n.memory; p.shared = 0; }
            for (const auto &l : file(in + u"/io"_s).split('\n')) if (l.startsWith("read_bytes: ") || l.startsWith("write_bytes: ")) p.disk += l.mid(l.indexOf(' ') + 1).toDouble();
            if (gpu) p.gpu = graphicsOf(p.pid);
            if (net) for (const auto &fd : QDir(proc + d + u"/fd"_s).entryList(QDir::Files | QDir::System | QDir::NoDotAndDotDot, QDir::NoSort)) {
                char to[64];
                const auto len = readlink((proc + d + u"/fd/"_s + fd).toLocal8Bit().constData(), to, sizeof to - 1);
                if (len > 9 && !qstrncmp(to, "socket:[", 8)) { to[len - 1] = 0; sockets.insert(strtoull(to + 8, nullptr, 10), p.pid); }
            }
        }
        r.all << p;
    }
    m_known = still;
    m_turn++;
    if (net) internet(r, sockets);
}

// ---- The graphics card
QHash<QString, double> Reader::graphicsOf(int pid) { // nanoseconds of work so far on each card, the same way for AMD and Intel
    const QString in = u"/proc/"_s + QString::number(pid);
    QSet<QByteArray> seen;
    QHash<QString, double> sum;
    for (const auto &fd : QDir(m_root + in + u"/fd"_s).entryList(QDir::Files | QDir::System | QDir::NoDotAndDotDot, QDir::NoSort)) {
        char to[64];
        const auto len = readlink((m_root + in + u"/fd/"_s + fd).toLocal8Bit().constData(), to, sizeof to - 1);
        if (len < 9 || qstrncmp(to, "/dev/dri/", 9)) continue;
        QByteArray who, where;
        double time = 0, cycles = 0, all = 0;
        for (const auto &l : file(in + u"/fdinfo/"_s + fd).split('\n')) {
            const int c = l.indexOf(':');
            if (c < 0) continue;
            const QByteArray k = l.left(c), v = l.mid(c + 1).simplified();
            if (k == "drm-client-id") who = v;
            else if (k == "drm-pdev") where = v;
            else if (k.startsWith("drm-engine-") && !k.startsWith("drm-engine-capacity-")) time = qMax(time, v.split(' ').value(0).toDouble());
            else if (k.startsWith("drm-cycles-")) cycles = qMax(cycles, v.toDouble());
            else if (k.startsWith("drm-total-cycles-")) all = qMax(all, v.toDouble());
        }
        if (seen.contains(who + '/' + where)) continue; // the same work, held twice
        seen << who + '/' + where;
        // Newer Intel cards count beats. The clock behind them runs at 19.2 MHz.
        if (const double work = time > 0 ? time : all > 0 ? cycles / 19.2e6 * 1e9 : 0; work > 0) sum[QString::fromLatin1(where)] += work;
    }
    return sum;
}
QStringList Reader::cards() const { // where the graphics cards are
    QStringList l;
    for (const auto &d : QDir(m_root + u"/sys/bus/pci/devices"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) if (file(u"/sys/bus/pci/devices/"_s + d + u"/class"_s).startsWith("0x03")) l << d;
    return l;
}
void Reader::graphics(Reading &r) const {
    for (const auto &where : cards()) {
        const QString in = u"/sys/bus/pci/devices/"_s + where;
        if (!QFileInfo::exists(m_root + in + u"/driver"_s)) continue;
        Card c{where, QString::fromLatin1(file(in + u"/vendor"_s).trimmed())};
        QHash<int, double> each;
        if (file(in + u"/power/runtime_status"_s).startsWith("suspended")) c.busy = 0; // asleep, and it stays that way: asking would cost battery
        else if (const auto b = file(in + u"/gpu_busy_percent"_s).trimmed(); !b.isEmpty()) c.busy = b.toDouble(); // AMD
        else if (c.maker == u"0x10de" && nvidia && nvidia(where, &c.busy, &each)) { for (auto &p : r.all) if (each.contains(p.pid)) p.gpuNow[where] = each[p.pid]; }
        else {
            QStringList rest{in + u"/tile0/gt0/gtidle/idle_residency_ms"_s}; // Intel, newer and older
            for (const auto &d : QDir(m_root + in + u"/drm"_s).entryList({u"card*"_s}, QDir::Dirs | QDir::NoDotAndDotDot)) rest << in + u"/drm/"_s + d + u"/gt/gt0/rc6_residency_ms"_s;
            for (const auto &f : std::as_const(rest)) if (const auto b = file(f).trimmed(); !b.isEmpty()) { c.idle = b.toDouble(); break; }
        }
        r.cards << c;
    }
    // Older drivers do not say on which card the work is done. Then it is the first one.
    if (!r.cards.isEmpty()) for (auto &p : r.all) if (p.gpu.contains({})) { const double v = p.gpu.take({}); p.gpu[r.cards[0].where] += v; }
}
namespace {
bool askNvidia(const QString &where, double *busy, QHash<int, double> *each) { // through the library that comes with NVIDIA's own driver
    if (!QFileInfo::exists(u"/sys/bus/pci/drivers/nvidia/"_s + where)) return false;
    struct Use { unsigned gpu, memory; };
    struct Sample { unsigned pid; unsigned long long time; unsigned gpu, memory, enc, dec; };
    static struct Library {
        int (*init)() = nullptr;
        int (*device)(const char *, void **) = nullptr;
        int (*use)(void *, Use *) = nullptr;
        int (*processes)(void *, Sample *, unsigned *, unsigned long long) = nullptr;
        bool good = false;
        Library() {
            void *so = dlopen("libnvidia-ml.so.1", RTLD_NOW);
            if (!so) return;
            init = reinterpret_cast<decltype(init)>(dlsym(so, "nvmlInit_v2")); device = reinterpret_cast<decltype(device)>(dlsym(so, "nvmlDeviceGetHandleByPciBusId_v2"));
            use = reinterpret_cast<decltype(use)>(dlsym(so, "nvmlDeviceGetUtilizationRates")); processes = reinterpret_cast<decltype(processes)>(dlsym(so, "nvmlDeviceGetProcessUtilization"));
            good = init && device && use && init() == 0;
        }
    } lib;
    if (!lib.good) return false;
    // Every question keeps the card awake. When it has had nothing to do for a while, it gets the peace to fall asleep.
    struct Now { unsigned long long last = 0; int calm = 0; };
    static QHash<QString, Now> known;
    auto &now = known[where];
    if (now.calm >= 5 && ++now.calm < 20) { *busy = 0; return true; }
    void *card = nullptr;
    Use u{};
    if (lib.device(where.toLatin1().constData(), &card) != 0 || lib.use(card, &u) != 0) return false;
    *busy = u.gpu;
    Sample s[128];
    unsigned n = 128;
    if (lib.processes && lib.processes(card, s, &n, now.last) == 0) for (unsigned k = 0; k < qMin(n, 128u); ++k) { each->insert(int(s[k].pid), qMax(each->value(int(s[k].pid)), double(s[k].gpu))); now.last = qMax(now.last, s[k].time); }
    now.calm = u.gpu > 0 ? 0 : now.calm >= 5 ? 5 : now.calm + 1;
    return true;
}
}
std::function<bool(const QString &, double *, QHash<int, double> *)> Reader::nvidia = askNvidia;

// ---- The internet, connection by connection
void Reader::internet(Reading &r, const QHash<qulonglong, int> &sockets) {
    const int s = socket(AF_NETLINK, SOCK_DGRAM | SOCK_CLOEXEC, NETLINK_SOCK_DIAG);
    if (s < 0) return;
    const timeval wait{0, 300000};
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof wait);
    QHash<qulonglong, double> now;
    QSet<int> calls; // web calls over UDP (HTTP/3) do not say how much they carry
    for (const int family : {AF_INET, AF_INET6}) for (const int kind : {IPPROTO_TCP, IPPROTO_UDP}) {
        struct { nlmsghdr h; inet_diag_req_v2 q; } ask{};
        ask.h.nlmsg_len = sizeof ask; ask.h.nlmsg_type = SOCK_DIAG_BY_FAMILY; ask.h.nlmsg_flags = NLM_F_REQUEST | NLM_F_DUMP;
        ask.q.sdiag_family = quint8(family); ask.q.sdiag_protocol = quint8(kind); ask.q.idiag_ext = 1 << (INET_DIAG_INFO - 1); ask.q.idiag_states = kind == IPPROTO_TCP ? ~0u : 1u << 1;
        if (send(s, &ask, sizeof ask, 0) < 0) continue;
        alignas(nlmsghdr) char buffer[32768];
        for (bool more = true; more;) {
            auto len = recv(s, buffer, sizeof buffer, 0);
            if (len <= 0) break;
            for (auto *h = reinterpret_cast<nlmsghdr *>(buffer); NLMSG_OK(h, len); h = NLMSG_NEXT(h, len)) {
                if (h->nlmsg_type == NLMSG_DONE || h->nlmsg_type == NLMSG_ERROR) { more = false; break; }
                const auto *m = static_cast<inet_diag_msg *>(NLMSG_DATA(h));
                const auto pid = sockets.constFind(m->idiag_inode);
                if (pid == sockets.cend()) continue;
                const bool home = family == AF_INET ? (ntohl(m->id.idiag_dst[0]) >> 24) == 127 : !m->id.idiag_dst[0] && !m->id.idiag_dst[1] && (ntohl(m->id.idiag_dst[2]) == 0xffff ? (ntohl(m->id.idiag_dst[3]) >> 24) == 127 : ntohl(m->id.idiag_dst[3]) == 1);
                if (home) continue; // it talks to this computer itself
                if (kind == IPPROTO_UDP) { calls << *pid; continue; }
                int room = int(h->nlmsg_len) - int(NLMSG_LENGTH(sizeof *m));
                for (auto *a = reinterpret_cast<rtattr *>(const_cast<inet_diag_msg *>(m) + 1); RTA_OK(a, room); a = RTA_NEXT(a, room)) {
                    if (a->rta_type != INET_DIAG_INFO || RTA_PAYLOAD(a) < offsetof(tcp_info, tcpi_bytes_received) + 8) continue;
                    tcp_info t{};
                    memcpy(&t, RTA_DATA(a), qMin(sizeof t, size_t(RTA_PAYLOAD(a))));
                    now.insert(m->idiag_inode, double(t.tcpi_bytes_acked) + double(t.tcpi_bytes_received));
                }
            }
        }
    }
    close(s);
    double known = 0;
    QHash<int, double> net;
    for (auto it = now.cbegin(); it != now.cend(); ++it) {
        const double was = m_sockets.value(it.key(), m_sockets.isEmpty() ? it.value() : 0), more = qMax(0.0, it.value() - was);
        net[sockets.value(it.key())] += more;
        known += more;
    }
    // What is left over goes to the one program that has web calls open, if there is just one.
    const double left = m_total > 0 ? r.net - m_total - known : 0;
    if (calls.size() == 1 && left > 0) net[*calls.cbegin()] += left;
    m_total = r.net;
    m_sockets = now;
    if (m_sockets.isEmpty()) m_sockets.insert(0, 0); // so that the next one counts in full
    for (auto &p : r.all) { if (net.contains(p.pid)) m_net[p.pid] += net[p.pid]; p.net = m_net.value(p.pid); }
}

// ---- Temperature and battery
void Reader::health(Reading &r) const {
    for (const auto &h : QDir(m_root + u"/sys/class/hwmon"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString in = u"/sys/class/hwmon/"_s + h;
        const QByteArray name = file(in + u"/name"_s).trimmed();
        if (name != "coretemp" && name != "k10temp" && name != "zenpower" && name != "cpu_thermal") continue;
        const double v = file(in + u"/temp1_input"_s).trimmed().toDouble() / 1000;
        if (v > 0 && v < 150) r.heat = qRound(v);
    }
    double now = 0, full = 0, rate = 0;
    for (const auto &b : QDir(m_root + u"/sys/class/power_supply"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString in = u"/sys/class/power_supply/"_s + b + u'/';
        if (file(in + u"type"_s).trimmed() != "Battery" || file(in + u"scope"_s).trimmed() == "Device") continue; // not the one in a mouse
        const auto n = [&](const char *a, const char *c) { const auto v = file(in + QString::fromLatin1(a)).trimmed(); return (v.isEmpty() ? file(in + QString::fromLatin1(c)).trimmed() : v).toDouble(); };
        now += n("energy_now", "charge_now"); full += n("energy_full", "charge_full"); rate += qAbs(n("power_now", "current_now"));
        r.charge = file(in + u"capacity"_s).trimmed().toInt();
        const auto how = file(in + u"status"_s).trimmed();
        r.charging = how == "Charging" || how == "Full" || how == "Not charging";
        if (how == "Charging" && rate > 0) now = full - now;
        else if (r.charging) rate = 0;
    }
    if (full > 0 && rate > 0) r.minutes = qRound(now / rate * 60);
}

// ---- What is inside
static QString processorName(QString n) {
    static const QRegularExpression marks(u"\\((R|TM|tm|r)\\)|^\\d+th Gen | CPU\\b| Processor\\b| \\d+-Core\\b| @.*$| (w/|with) Radeon.*$"_s);
    return n.remove(marks).simplified();
}
static QString makerName(QString n) { // "Advanced Micro Devices, Inc. [AMD/ATI]" is AMD
    static const QRegularExpression inside(u"\\[([^\\]/]+)"_s), rest(u",? (Inc|Corp|Co\\.|Ltd|Limited|Semiconductor|Technolog|Communications).*$"_s);
    if (const auto m = inside.match(n); m.hasMatch()) return m.captured(1);
    return n.remove(rest).trimmed();
}
static QString memoryMaker(const QString &n) { // some computers give the maker's number instead of the name
    static const QHash<QString, QString> known{{u"80AD"_s, u"SK hynix"_s}, {u"AD80"_s, u"SK hynix"_s}, {u"80CE"_s, u"Samsung"_s}, {u"CE80"_s, u"Samsung"_s}, {u"802C"_s, u"Micron"_s}, {u"2C80"_s, u"Micron"_s},
        {u"0198"_s, u"Kingston"_s}, {u"859B"_s, u"Crucial"_s}, {u"04CB"_s, u"ADATA"_s}, {u"029E"_s, u"Corsair"_s}, {u"04CD"_s, u"G.Skill"_s}, {u"04EF"_s, u"Team Group"_s}, {u"830B"_s, u"Nanya"_s}};
    static const QRegularExpression number(u"^(0x)?([0-9A-F]{4})[0-9A-F]*$"_s, QRegularExpression::CaseInsensitiveOption), none(u"^$|not specified|unknown|undefined|no dimm|^0+$"_s, QRegularExpression::CaseInsensitiveOption);
    if (none.match(n).hasMatch()) return {};
    if (const auto m = number.match(n); m.hasMatch()) return known.value(m.captured(2).toUpper());
    return n.contains(u"hynix"_s, Qt::CaseInsensitive) ? u"SK hynix"_s : n;
}
QString Reader::pci(const QString &device) { // the name of a part, from the list of all parts that hwdata keeps
    const auto id = [&](const char *f) { return file(device + u'/' + QString::fromLatin1(f)).trimmed().mid(2); };
    const QByteArray maker = id("vendor"), kind = id("device"), by = id("subsystem_vendor"), as = id("subsystem_device");
    if (maker.size() != 4) return {};
    const QString key = QString::fromLatin1(maker + kind + by + as);
    if (const auto n = m_names.constFind(key); n != m_names.cend()) return *n;
    const QByteArray all = '\n' + file(u"/usr/share/hwdata/pci.ids"_s);
    const auto line = [&](const QByteArray &start, qsizetype from, qsizetype to) { const auto at = all.indexOf('\n' + start + "  ", from); return at < 0 || at >= to ? qsizetype(-1) : at; };
    const auto words = [&](qsizetype at, qsizetype skip) { return QString::fromUtf8(all.mid(at + 1 + skip, all.indexOf('\n', at + 1) - at - 1 - skip)).trimmed(); };
    // The list goes maker, its parts one step in, and the versions of a part two steps in.
    const auto end = [&](qsizetype at, qsizetype deep) { for (at = all.indexOf('\n', at + 1); at >= 0; at = all.indexOf('\n', at + 1)) { qsizetype n = 0; while (at + 1 + n < all.size() && all[at + 1 + n] == '\t') ++n; if (n < deep && all.mid(at + 1, 1) != "#") return at; } return all.size(); };
    QString name;
    if (const auto m = line(maker, 0, all.size()); m >= 0) {
        const QString who = makerName(words(m, 6));
        QString what;
        if (const auto d = line('\t' + kind, m, end(m, 1)); d >= 0) {
            what = words(d, 7);
            static const QRegularExpression sold(u"\\[([^\\]]+)\\]$"_s); // "TU117M [GeForce MX550]"
            if (const auto b = sold.match(what); b.hasMatch()) what = b.captured(1);
            else if (by == maker) if (const auto v = line("\t\t" + by + ' ' + as, d, end(d, 2)); v >= 0) what = words(v, 13); // the maker's own version has the better name
        }
        name = what.startsWith(who, Qt::CaseInsensitive) ? what : (who + u' ' + what).trimmed();
    }
    return m_names[key] = name;
}
QList<Fact> Reader::about(const QString &part) {
    QList<Fact> l;
    const auto folders = [&](const QString &in) { return QDir(m_root + in).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name); };
    const auto size = [](double v) { return v >= 995e9 ? QString::number(v / 1e12, 'g', 2) + u" TB"_s : QString::number(qRound(v / 1e9)) + u" GB"_s; };
    if (part == u"cpu") {
        QString name, chip, core;
        QSet<QString> cores;
        for (const auto &line : file(u"/proc/cpuinfo"_s).split('\n')) {
            const auto at = line.indexOf(':');
            const QByteArray k = line.left(at).trimmed(), v = line.mid(at + 1).trimmed();
            if (at < 0) continue;
            if (k == "model name" && name.isEmpty()) name = processorName(QString::fromUtf8(v));
            else if (k == "physical id") chip = QString::fromLatin1(v);
            else if (k == "core id") cores << chip + u'/' + QString::fromLatin1(v);
        }
        QStringList tell;
        if (!cores.isEmpty()) tell << (cores.size() == 1 ? u"1 core"_s : u"%1 cores"_s.arg(cores.size()));
        double top = 0;
        for (const auto &c : QDir(m_root + u"/sys/devices/system/cpu"_s).entryList({u"cpu?"_s, u"cpu??"_s, u"cpu???"_s}, QDir::Dirs)) top = qMax(top, file(u"/sys/devices/system/cpu/"_s + c + u"/cpufreq/cpuinfo_max_freq"_s).trimmed().toDouble());
        if (top > 0) tell << u"up to %1 GHz"_s.arg(top / 1e6, 0, 'f', 1);
        if (!name.isEmpty()) l << Fact{name, tell.join(u", "_s)};
    } else if (part == u"mem") { // udev notes down what the board says about each module
        QMap<int, QHash<QString, QString>> modules;
        static const QRegularExpression entry(u"^E:MEMORY_DEVICE_(\\d+)_(SIZE|TYPE|MANUFACTURER|CONFIGURED_SPEED_MTS|SPEED_MTS)=(.*)$"_s);
        for (const auto &line : QString::fromUtf8(file(u"/run/udev/data/+dmi:id"_s)).split(u'\n'))
            if (const auto m = entry.match(line); m.hasMatch()) modules[m.captured(1).toInt()][m.captured(2)] = m.captured(3).trimmed();
        QList<int> times;
        for (const auto &m : std::as_const(modules)) {
            const double bytes = m[u"SIZE"_s].toDouble();
            if (bytes <= 0) continue; // an empty place
            const QString maker = memoryMaker(m[u"MANUFACTURER"_s]), kind = m[u"TYPE"_s], speed = m.value(u"CONFIGURED_SPEED_MTS"_s, m[u"SPEED_MTS"_s]);
            QStringList tell{bytes >= 1073741824 ? u"%1 GB"_s.arg(qRound(bytes / 1073741824)) : u"%1 MB"_s.arg(qRound(bytes / 1048576))};
            if (kind.contains(u"DDR"_s)) tell << kind;
            if (speed.toInt() > 0) tell << speed + u" MT/s"_s;
            const Fact f{maker.isEmpty() ? u"The maker is not given"_s : maker, tell.join(u", "_s)};
            const auto same = std::find_if(l.cbegin(), l.cend(), [&](const Fact &o) { return o.name == f.name && o.tell == f.tell; });
            if (same == l.cend()) { l << f; times << 1; } else ++times[same - l.cbegin()];
        }
        for (qsizetype i = 0; i < l.size(); ++i) if (times[i] > 1) l[i].tell.prepend(u"%1 \u00d7 "_s.arg(times[i]));
    } else if (part == u"gpu") { // also a card that no driver looks after
        for (const auto &d : cards()) {
            const QString in = u"/sys/bus/pci/devices/"_s + d;
            const QByteArray maker = file(in + u"/vendor"_s).trimmed();
            const QString name = pci(in);
            QStringList tell;
            if (maker == "0x8086" && d.endsWith(u":00:02.0"_s)) tell << u"Built in"_s;
            else if (maker == "0x10de") tell << u"Separate card"_s;
            if (!QFileInfo::exists(m_root + in + u"/driver"_s)) tell << u"not in use"_s;
            else if (file(in + u"/power/runtime_status"_s).startsWith("suspended")) tell << u"resting"_s;
            QString t = tell.join(u", "_s);
            if (!t.isEmpty()) t[0] = t[0].toUpper();
            l << Fact{name.isEmpty() ? u"A graphics card without a known name"_s : name, t, d};
        }
    } else if (part == u"disk") {
        for (const auto &d : folders(u"/sys/block"_s)) {
            static const QRegularExpression none(u"^(loop|ram|zram|sr|dm-|md|fd)"_s);
            const QString in = u"/sys/block/"_s + d;
            const double bytes = file(in + u"/size"_s).trimmed().toDouble() * 512;
            if (none.match(d).hasMatch() || bytes <= 0) continue;
            QString name = QString::fromUtf8(file(in + u"/device/model"_s)).simplified();
            if (name.isEmpty()) name = QString::fromUtf8(file(in + u"/device/name"_s)).simplified();
            const bool usb = QFileInfo(m_root + in).canonicalFilePath().contains(u"/usb"_s);
            l << Fact{name.isEmpty() ? u"A disk without a name"_s : name, (usb ? u"USB, "_s : d.startsWith(u"mmc"_s) ? u"Memory card, "_s : file(in + u"/queue/rotational"_s).trimmed() == "1" ? u"Hard disk, "_s : u"SSD, "_s) + size(bytes)};
        }
    } else if (part == u"net") {
        for (const auto &d : folders(u"/sys/class/net"_s)) {
            const QString in = u"/sys/class/net/"_s + d;
            if (!QFileInfo::exists(m_root + in + u"/device"_s)) continue;
            QString name = pci(in + u"/device"_s);
            if (name.isEmpty()) name = QString::fromUtf8(file(in + u"/device/../product"_s)).simplified(); // one on USB
            const bool air = QFileInfo::exists(m_root + in + u"/wireless"_s) || QFileInfo::exists(m_root + in + u"/phy80211"_s);
            l << Fact{name.isEmpty() ? u"An adapter without a known name"_s : name, air ? u"Wi-Fi"_s : u"Cable"_s};
        }
    }
    return l;
}
}
