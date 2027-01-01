#pragma once
#include <QHash>
#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>
#include <functional>

// Reads what the computer is doing: from the files that the system keeps about itself, without any special rights.
namespace Probe {

struct App { QString id, name, icon, does, file; bool hidden = false; }; // from its .desktop file
struct Apps { // to find the app that a program or a window belongs to
    QHash<QString, App> byId;
    QHash<QString, QString> byWindow, byProgram; // lower case → id
    static Apps read(const QStringList &folders);
    const App *ofWindow(const QString &name) const;
    const App *ofProgram(const QStringList &names) const;
};

struct Process { // one running program; the numbers only ever grow
    int pid = 0, parent = 0;
    qulonglong born = 0;
    bool mine = false;
    QString name, path, flatpak;
    QStringList words;           // how it was started
    double cpu = 0;              // ticks
    double own = 0, shared = 0;  // bytes of memory; nothing is in shared once own has its part of it
    double disk = 0, net = 0;
    QHash<QString, double> gpu;    // nanoseconds of work, for each graphics card
    QHash<QString, double> gpuNow; // some cards tell the share of now instead
};
struct Window { int pid = 0; QString name, title; };

// Which app each process belongs to. "glos" is the system itself.
struct Group { QString id, name, icon, does, file; bool windowed = false; QList<int> pids; };
QHash<int, QString> sort(const QList<Process> &all, const QList<Window> &windows, const Apps &apps, QHash<QString, Group> *groups);

struct Fact { QString name, tell, where = {}; }; // one part of the computer: who made it and what it is called, its size or speed, and for a graphics card its place
struct Card { // a graphics card that a driver looks after
    QString where, maker;           // its place on the bus
    double busy = -1;               // per cent now, or -1 when the card does not say
    double idle = -1;               // milliseconds of rest so far, on Intel
};
struct Reading {
    double cpuBusy = 0, cpuAll = 0; // ticks
    double memUsed = 0, memAll = 0, diskFree = 0, diskAll = 0; // bytes
    double disk = 0, net = 0;       // bytes so far
    QList<Card> cards;
    int heat = -1, charge = -1, minutes = -1;
    bool charging = false;
    QList<Process> all;
};
class Reader {
public:
    explicit Reader(const QString &root = {}) : m_root(root) {}
    Reading read(bool gpu, bool net); // what each app does on the graphics card and the internet takes more work, so only when asked
    QList<Fact> about(const QString &part); // what is inside: "cpu", "mem", "gpu", "disk" or "net"
    static std::function<bool(const QString &where, double *busy, QHash<int, double> *each)> nvidia; // replaced in the tests

private:
    QByteArray file(const QString &path) const;
    void processes(Reading &r, bool gpu, bool net);
    QStringList cards() const;
    void graphics(Reading &r) const;
    void health(Reading &r) const;
    QHash<QString, double> graphicsOf(int pid);
    void internet(Reading &r, const QHash<qulonglong, int> &sockets);
    QString pci(const QString &device);
    QHash<QString, QString> m_names; // of parts that were looked up before
    QString m_root;
    struct Known { qulonglong born; bool mine; QString name, path, flatpak; QStringList words; double memory = -1; };
    QHash<int, Known> m_known;
    int m_turn = 0;
    QHash<qulonglong, double> m_sockets;  // bytes so far, for each connection
    QHash<int, double> m_net;             // and for each process, also of connections that are gone
    double m_total = 0;
};
}
