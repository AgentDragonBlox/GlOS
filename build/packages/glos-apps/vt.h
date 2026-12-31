#pragma once
#include <QByteArray>
#include <QHash>
#include <QList>
#include <QString>
#include <functional>

// What a terminal is, without the window: takes the bytes a program sends and keeps the lines they make.
// Speaks the same language as xterm, so ordinary programs work.
struct Cell {
    enum : quint16 { Bold = 1, Dim = 2, Italic = 4, Under = 8, Inverse = 16, Hidden = 32, Strike = 64, Wide = 128, Tail = 256 };
    char32_t ch = 0; // 0 is nothing; from 0x110000 on it is a letter with marks, kept in 'clusters'
    quint32 fg = 0, bg = 0; // 0 is the usual colour, 1<<24 one of 256, 2<<24 a colour of its own
    quint16 attr = 0;
    bool operator==(const Cell &) const = default;
};
struct Extra { // what 'glos' draws between the words: a picture, a bar or a dot. Never a file, only pictures GlOS has.
    enum Kind { Picture, Bar, Dot } kind;
    int col, cols, rows;
    QString name; // the picture, or the colour
    qreal share = 0;
};
struct Line {
    QList<Cell> cells;
    QList<Extra> extras;
    bool wrapped = false; // goes on in the next line
    bool prompt = false; // a new question starts here
    quint64 rev = 0;
    int used() const { int n = cells.size(); while (n > 0 && cells[n - 1].ch == 0 && cells[n - 1].bg == 0) --n; return n; }
};

class Vt {
public:
    explicit Vt(int cols = 80, int rows = 24);
    void write(const QByteArray &data);
    void resize(int cols, int rows);
    int cols() const { return m_cols; }
    int rows() const { return m_rows; }

    const QList<Line> &lines() const { return m_alt ? m_other : m_lines; }
    int base() const { return m_alt ? 0 : m_lines.size() - m_rows; } // where the screen starts in lines()
    qint64 dropped() const { return m_dropped; } // how many old lines were let go
    int row() const { return m_row; }
    int col() const { return qMin(m_col, m_cols - 1); }
    bool alt() const { return m_alt; }
    QString text(const Cell &c) const;
    QString text(int line, int from = 0, int to = -1) const;
    void clearHistory();

    // Where the person is: at a question (typing starts at ask), or something is running
    enum State { Unknown, Asking, Running } state = Unknown;
    qint64 askLine = -1; // counted with the dropped lines, so it stays right
    int askCol = 0, lastExit = 0;
    QString typed() const; // what stands after the question
    bool typedAtEnd() const; // the cursor is after the last letter

    bool appKeys = false, showCursor = true, bracketed = false, focusTold = false, mouseSgr = false, waiting = false;
    int mouse = 0; // 0, 1000, 1002 or 1003
    int cursorShape = 0; // 0 the usual, 1-2 block, 3-4 line below, 5-6 line before
    QString title, folder;
    bool light = false; // what we say when a program asks for our colours
    std::function<void(const QByteArray &)> reply;
    std::function<void()> bell;
    std::function<void(int exit)> done; // a command ended
    std::function<void()> started;
    static int width(char32_t c);

private:
    struct Pen { Cell cell; int row = 0, col = 0; bool origin = false; int set = 0; bool graphic[2] = {false, false}; };
    Line &at(int row) { return (m_alt ? m_other : m_lines)[base() + row]; }
    Line blank() const;
    Cell empty() const { Cell c; c.bg = m_pen.cell.bg; return c; }
    void touch(Line &l) { l.rev = ++m_rev; }
    void put(char32_t c);
    void control(uchar c);
    void escape(uchar c);
    void csi(uchar end);
    void osc();
    void sgr();
    void mode(int n, bool on, bool priv);
    void newline();
    void scrollUp(int top, int bottom, int n);
    void scrollDown(int top, int bottom, int n);
    void erase(int row, int from, int to);
    void goTo(int row, int col);
    void swap(bool alt);
    void reset();
    void advance(int cols);
    int arg(int n, int usual = 0) const { return n < m_args.size() && m_args[n].value(0, -1) >= 0 ? m_args[n][0] : usual; }

    int m_cols, m_rows, m_row = 0, m_col = 0, m_top = 0, m_bottom = 0;
    bool m_alt = false, m_wrap = true, m_insert = false, m_lnm = false;
    QList<Line> m_lines, m_other;
    qint64 m_dropped = 0;
    quint64 m_rev = 0;
    Pen m_pen, m_saved, m_savedAlt;
    QList<bool> m_tabs;
    char32_t m_last = 0;
    enum { Ground, Esc, EscInter, Csi, Osc, OscEsc, Dcs, DcsEsc } m_state = Ground;
    QByteArray m_buf, m_inter;
    QList<QList<int>> m_args;
    char m_priv = 0;
    char32_t m_code = 0;
    int m_more = 0;
    QHash<QString, char32_t> m_known;
    QList<QString> m_clusters;
};
