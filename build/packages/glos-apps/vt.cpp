#include "vt.h"
#include <QUrl>
#include <algorithm>

namespace {
constexpr int Most = 10000; // lines of history
struct Span { char32_t a, b; };
constexpr Span wide[] = {{0x1100, 0x115F}, {0x231A, 0x231B}, {0x2329, 0x232A}, {0x23E9, 0x23EC}, {0x23F0, 0x23F0}, {0x23F3, 0x23F3}, {0x25FD, 0x25FE}, {0x2614, 0x2615}, {0x2648, 0x2653}, {0x267F, 0x267F}, {0x2693, 0x2693}, {0x26A1, 0x26A1}, {0x26AA, 0x26AB}, {0x26BD, 0x26BE}, {0x26C4, 0x26C5}, {0x26CE, 0x26CE}, {0x26D4, 0x26D4}, {0x26EA, 0x26EA}, {0x26F2, 0x26F3}, {0x26F5, 0x26F5}, {0x26FA, 0x26FA}, {0x26FD, 0x26FD}, {0x2705, 0x2705}, {0x270A, 0x270B}, {0x2728, 0x2728}, {0x274C, 0x274C}, {0x274E, 0x274E}, {0x2753, 0x2755}, {0x2757, 0x2757}, {0x2795, 0x2797}, {0x27B0, 0x27B0}, {0x27BF, 0x27BF}, {0x2B1B, 0x2B1C}, {0x2B50, 0x2B50}, {0x2B55, 0x2B55}, {0x2E80, 0x303E}, {0x3041, 0x4DBF}, {0x4E00, 0xA4CF}, {0xA960, 0xA97F}, {0xAC00, 0xD7A3}, {0xF900, 0xFAFF}, {0xFE30, 0xFE6F}, {0xFF00, 0xFF60}, {0xFFE0, 0xFFE6}, {0x16FE0, 0x18AFF}, {0x1B000, 0x1B2FF}, {0x1F004, 0x1F004}, {0x1F0CF, 0x1F0CF}, {0x1F18E, 0x1F18E}, {0x1F191, 0x1F19A}, {0x1F200, 0x1F320}, {0x1F32D, 0x1F335}, {0x1F337, 0x1F37C}, {0x1F37E, 0x1F393}, {0x1F3A0, 0x1F3CA}, {0x1F3CF, 0x1F3D3}, {0x1F3E0, 0x1F3F0}, {0x1F3F4, 0x1F3F4}, {0x1F3F8, 0x1F43E}, {0x1F440, 0x1F440}, {0x1F442, 0x1F4FC}, {0x1F4FF, 0x1F53D}, {0x1F54B, 0x1F54E}, {0x1F550, 0x1F567}, {0x1F57A, 0x1F57A}, {0x1F595, 0x1F596}, {0x1F5A4, 0x1F5A4}, {0x1F5FB, 0x1F64F}, {0x1F680, 0x1F6C5}, {0x1F6CC, 0x1F6CC}, {0x1F6D0, 0x1F6D2}, {0x1F6D5, 0x1F6D7}, {0x1F6DC, 0x1F6DF}, {0x1F6EB, 0x1F6EC}, {0x1F6F4, 0x1F6FC}, {0x1F7E0, 0x1F7EB}, {0x1F7F0, 0x1F7F0}, {0x1F90C, 0x1F93A}, {0x1F93C, 0x1F945}, {0x1F947, 0x1F9FF}, {0x1FA70, 0x1FAFF}, {0x20000, 0x3FFFD}};
// the old line-drawing letters, from ` to ~
constexpr char32_t lines[] = U"\u25C6\u2592\u2409\u240C\u240D\u240A\u00B0\u00B1\u2424\u240B\u2518\u2510\u250C\u2514\u253C\u23BA\u23BB\u2500\u23BC\u23BD\u251C\u2524\u2534\u252C\u2502\u2264\u2265\u03C0\u2260\u00A3\u00B7";
}
int Vt::width(char32_t c) {
    if (c < 0x300) return c == 0xAD ? 1 : c < 0x20 || (c >= 0x7F && c < 0xA0) ? 0 : 1;
    const auto cat = QChar::category(c);
    if (cat == QChar::Mark_NonSpacing || cat == QChar::Mark_Enclosing || cat == QChar::Other_Format || (c >= 0x1160 && c <= 0x11FF)) return 0;
    const auto it = std::upper_bound(std::begin(wide), std::end(wide), c, [](char32_t v, const Span &s) { return v < s.a; });
    return it != std::begin(wide) && c <= std::prev(it)->b ? 2 : 1;
}

Vt::Vt(int cols, int rows) : m_cols(cols), m_rows(rows) { reset(); }
Line Vt::blank() const { Line l; l.cells = QList<Cell>(m_cols, empty()); return l; }
void Vt::reset() {
    m_pen = m_saved = m_savedAlt = {};
    m_alt = false; m_wrap = true; m_insert = m_lnm = false;
    appKeys = bracketed = focusTold = mouseSgr = waiting = false; showCursor = true; mouse = cursorShape = 0;
    m_row = m_col = m_top = 0; m_bottom = m_rows - 1;
    m_lines.clear(); m_other.clear();
    for (int i = 0; i < m_rows; ++i) { m_lines << blank(); touch(m_lines.last()); m_other << blank(); touch(m_other.last()); }
    m_tabs = QList<bool>(m_cols, false);
    for (int i = 0; i < m_cols; i += 8) m_tabs[i] = true;
}
QString Vt::text(const Cell &c) const {
    if (c.ch == 0) return QStringLiteral(" ");
    if (c.ch >= 0x110000) return m_clusters.value(c.ch - 0x110000);
    return QString::fromUcs4(&c.ch, 1);
}
QString Vt::text(int line, int from, int to) const {
    const Line &l = lines()[line];
    const int end = to < 0 ? l.used() : qMin(to, l.used());
    QString s;
    for (int i = from; i < end; ++i) if (!(l.cells[i].attr & Cell::Tail)) s += text(l.cells[i]);
    return s;
}
void Vt::clearHistory() {
    if (m_alt) return;
    const int n = base();
    m_lines.remove(0, n);
    m_dropped += n;
}
QString Vt::typed() const {
    if (state != Asking || m_alt || askLine < 0) return {};
    int line = askLine - m_dropped;
    if (line < 0 || line >= m_lines.size()) return {};
    QString s = text(line, askCol);
    for (; m_lines[line].wrapped && line + 1 < m_lines.size(); ++line) s += text(line + 1);
    return s;
}
bool Vt::typedAtEnd() const {
    if (m_alt) return false;
    const Line &l = m_lines[base() + m_row];
    return !l.wrapped && l.used() <= m_col;
}

// ---- Letters
void Vt::write(const QByteArray &data) {
    for (const char raw : data) {
        const uchar c = raw;
        switch (m_state) {
        case Ground:
            if (m_more) {
                if ((c & 0xC0) == 0x80) {
                    m_code = m_code << 6 | (c & 0x3F);
                    if (--m_more == 0) put(m_code > 0x10FFFF || (m_code >= 0xD800 && m_code < 0xE000) ? 0xFFFD : m_code);
                    continue;
                }
                m_more = 0;
                put(0xFFFD);
            }
            if (c < 0x20 || c == 0x7F) control(c);
            else if (c < 0x80) put(c);
            else if (c >= 0xC2 && c < 0xE0) { m_code = c & 0x1F; m_more = 1; }
            else if (c >= 0xE0 && c < 0xF0) { m_code = c & 0x0F; m_more = 2; }
            else if (c >= 0xF0 && c < 0xF5) { m_code = c & 0x07; m_more = 3; }
            else put(0xFFFD);
            break;
        case Esc: escape(c); break;
        case EscInter:
            if (c < 0x20) { control(c); break; }
            if (c < 0x30) { m_inter += c; break; }
            m_state = Ground;
            if (m_inter[0] == '(' || m_inter[0] == ')') m_pen.graphic[m_inter[0] == ')'] = c == '0';
            else if (m_inter == "#" && c == '8') { for (int r = 0; r < m_rows; ++r) { Line &l = at(r); l = blank(); for (auto &x : l.cells) x.ch = 'E'; touch(l); } goTo(0, 0); }
            break;
        case Csi:
            if (c == 0x1B) { m_state = Esc; m_inter.clear(); }
            else if (c == 0x18 || c == 0x1A) m_state = Ground;
            else if (c < 0x20) control(c);
            else if (c >= '0' && c <= '9') { int &v = m_args.last().last(); v = qMin((v < 0 ? 0 : v) * 10 + c - '0', 99999); }
            else if (c == ';') { if (m_args.size() < 32) m_args << QList<int>{-1}; }
            else if (c == ':') { if (m_args.last().size() < 8) m_args.last() << -1; }
            else if (c >= 0x3C && c <= 0x3F) m_priv = c;
            else if (c < 0x30) m_inter += c;
            else if (c < 0x7F) { m_state = Ground; csi(c); }
            break;
        case Osc:
            if (c == 7) { m_state = Ground; osc(); }
            else if (c == 0x1B) m_state = OscEsc;
            else if (c == 0x18 || c == 0x1A) m_state = Ground;
            else if (m_buf.size() < 8192) m_buf += c;
            break;
        case OscEsc: m_state = Ground; if (c == '\\') osc(); else { m_state = Esc; m_inter.clear(); escape(c); } break;
        case Dcs: if (c == 0x1B) m_state = DcsEsc; else if (c == 0x18 || c == 0x1A) m_state = Ground; break;
        case DcsEsc: m_state = Ground; if (c != '\\') { m_state = Esc; m_inter.clear(); escape(c); } break;
        }
    }
}
void Vt::control(uchar c) {
    switch (c) {
    case 7: if (bell) bell(); break;
    case 8: if (m_col >= m_cols) m_col = m_cols - 1; if (m_col > 0) --m_col; break;
    case 9: { int n = qMin(m_col, m_cols - 1); do ++n; while (n < m_cols - 1 && !m_tabs[n]); m_col = qMin(n, m_cols - 1); break; }
    case 10: case 11: case 12: at(m_row).wrapped = false; newline(); if (m_lnm) m_col = 0; break;
    case 13: m_col = 0; break;
    case 14: m_pen.set = 1; break;
    case 15: m_pen.set = 0; break;
    case 0x1B: m_state = Esc; m_inter.clear(); break;
    }
}
void Vt::put(char32_t c) {
    if (m_pen.graphic[m_pen.set] && c >= 0x60 && c <= 0x7E) c = ::lines[c - 0x60];
    const int w = width(c);
    if (w == 0) { // a mark on the letter before it
        if (c < 0x300) return;
        int col = qMin(m_col, m_cols) - 1;
        if (col < 0) return;
        Line &l = at(m_row);
        if (l.cells[col].attr & Cell::Tail && col > 0) --col;
        if (l.cells[col].ch == 0) return;
        const QString s = text(l.cells[col]) + QString::fromUcs4(&c, 1);
        if (s.size() > 32) return;
        auto known = m_known.constFind(s);
        if (known == m_known.cend()) {
            if (m_clusters.size() > 60000) return;
            m_clusters << s;
            known = m_known.insert(s, 0x110000 + m_clusters.size() - 1);
        }
        l.cells[col].ch = *known;
        touch(l);
        return;
    }
    if (m_col + w > m_cols) {
        if (!m_wrap) m_col = qMax(0, m_cols - w);
        else { at(m_row).wrapped = true; newline(); m_col = 0; }
    }
    if (w > m_cols) return;
    Line &l = at(m_row);
    if (m_col == 0 && l.prompt && state == Running) l.prompt = false; // a program writes over an old question
    if (m_insert) { l.cells.insert(m_col, w, empty()); l.cells.resize(m_cols); }
    // half of a wide letter cannot stay
    if (l.cells[m_col].attr & Cell::Tail && m_col > 0) l.cells[m_col - 1] = empty();
    if (m_col + w < m_cols && l.cells[m_col + w].attr & Cell::Tail) l.cells[m_col + w] = empty();
    Cell n = m_pen.cell;
    n.ch = c;
    if (w == 2) n.attr |= Cell::Wide;
    l.cells[m_col] = n;
    if (w == 2) { n.ch = 0; n.attr = (n.attr & ~Cell::Wide) | Cell::Tail; l.cells[m_col + 1] = n; }
    if (!l.extras.isEmpty()) l.extras.removeIf([&](const Extra &e) { return e.rows == 1 && m_col >= e.col && m_col < e.col + e.cols; });
    touch(l);
    m_col += w;
    m_last = c;
}
void Vt::advance(int n) { m_col = qMin(m_col + n, m_cols - 1); }

// ---- Moving and wiping
void Vt::newline() {
    if (m_row == m_bottom) scrollUp(m_top, m_bottom, 1);
    else if (m_row < m_rows - 1) ++m_row;
}
void Vt::goTo(int row, int col) {
    const int top = m_pen.origin ? m_top : 0, bottom = m_pen.origin ? m_bottom : m_rows - 1;
    m_row = qBound(top, row + top, bottom);
    m_col = qBound(0, col, m_cols - 1);
}
void Vt::scrollUp(int top, int bottom, int n) {
    n = qMin(n, bottom - top + 1);
    auto &all = m_alt ? m_other : m_lines;
    for (; n > 0; --n) {
        Line fresh = blank();
        touch(fresh);
        if (!m_alt && top == 0) { // goes into history
            all.insert(base() + bottom + 1, fresh);
            if (all.size() > Most + m_rows) { all.removeFirst(); ++m_dropped; }
        } else {
            all.removeAt(base() + top + (0));
            all.insert((m_alt ? 0 : all.size() + 1 - m_rows) + bottom, fresh);
        }
    }
}
void Vt::scrollDown(int top, int bottom, int n) {
    n = qMin(n, bottom - top + 1);
    auto &all = m_alt ? m_other : m_lines;
    const int b = base();
    for (; n > 0; --n) { Line fresh = blank(); touch(fresh); all.removeAt(b + bottom); all.insert(b + top, fresh); }
}
void Vt::erase(int row, int from, int to) {
    Line &l = at(row);
    from = qBound(0, from, m_cols); to = qBound(from, to, m_cols);
    if (from > 0 && from < m_cols && l.cells[from].attr & Cell::Tail) l.cells[from - 1] = empty();
    if (to < m_cols && l.cells[to].attr & Cell::Tail) l.cells[to] = empty();
    std::fill(l.cells.begin() + from, l.cells.begin() + to, empty());
    if (to == m_cols) l.wrapped = false;
    l.extras.removeIf([&](const Extra &e) { return e.col >= from && e.col < to; });
    if (from == 0 && to == m_cols) l.prompt = false;
    touch(l);
}
void Vt::swap(bool alt) {
    if (alt == m_alt) return;
    m_alt = alt;
    if (alt) for (int r = 0; r < m_rows; ++r) { m_other[r] = blank(); touch(m_other[r]); }
    m_top = 0; m_bottom = m_rows - 1;
}

void Vt::resize(int cols, int rows) {
    cols = qMax(2, cols); rows = qMax(1, rows);
    if (cols == m_cols && rows == m_rows) return;
    // Lines that ran on are joined again and cut at the new width. The cursor and the question stay with their letters.
    const int cursorLine = m_lines.size() - m_rows + (m_alt ? m_saved.row : m_row), cursorCol = m_alt ? m_saved.col : m_col;
    int newLine = 0, newCol = 0;
    qint64 newAsk = -1; int newAskCol = askCol;
    if (cols != m_cols) {
        QList<Line> next;
        next.reserve(m_lines.size());
        for (int i = 0; i < m_lines.size();) {
            Line whole = m_lines[i];
            int here = -1, ask = -1; // the places in the joined line
            const auto look = [&](int line, int before) {
                if (line == cursorLine) here = before + cursorCol;
                if (line == askLine - m_dropped) ask = before + askCol;
            };
            look(i, 0);
            if (!whole.wrapped) whole.cells.resize(whole.used());
            while (whole.wrapped && i + 1 < m_lines.size()) {
                ++i;
                look(i, whole.cells.size());
                const Line &more = m_lines[i];
                whole.cells += more.wrapped ? more.cells : more.cells.first(more.used());
                whole.wrapped = more.wrapped;
            }
            ++i;
            int from = 0;
            bool first = true;
            do {
                Line part;
                int n = qMin<int>(cols, whole.cells.size() - from);
                if (from + n < whole.cells.size() && whole.cells[from + n].attr & Cell::Tail) --n; // not through a wide letter
                part.cells = whole.cells.mid(from, n);
                part.cells.resize(cols);
                if (first) { part.extras = whole.extras; part.prompt = whole.prompt; }
                const bool end = from + n >= whole.cells.size();
                part.wrapped = !end;
                if (here >= from && (here < from + n || end)) { newLine = next.size(); newCol = qMin(here - from, cols); here = -1; }
                if (ask >= from && (ask < from + n || end)) { newAsk = next.size(); newAskCol = qMin(ask - from, cols - 1); ask = -1; }
                part.rev = ++m_rev;
                next << part;
                from += qMax(1, n);
                first = false;
            } while (from < whole.cells.size());
        }
        m_lines = next;
    } else {
        newLine = cursorLine; newCol = cursorCol;
        newAsk = askLine < 0 ? -1 : askLine - m_dropped;
    }
    m_cols = cols; m_rows = rows;
    // Empty lines under the cursor go first, so the words stay where they were.
    while (m_lines.size() > newLine + 1 && m_lines.last().used() == 0 && m_lines.last().extras.isEmpty()) m_lines.removeLast();
    const int start = qMax(0, qMin(newLine, int(m_lines.size()) - rows)); // the first line of the screen
    while (m_lines.size() < start + rows) { m_lines << blank(); touch(m_lines.last()); }
    while (m_lines.size() > Most + rows) { m_lines.removeFirst(); ++m_dropped; --newLine; --newAsk; }
    const int row = qBound(0, newLine - (int(m_lines.size()) - rows), rows - 1);
    if (newAsk >= 0) { askLine = newAsk + m_dropped; askCol = newAskCol; }
    if (m_alt) { m_saved.row = row; m_saved.col = newCol; m_row = qMin(m_row, rows - 1); m_col = qMin(m_col, cols - 1); }
    else { m_row = row; m_col = newCol; }
    m_other.resize(rows);
    for (auto &l : m_other) { l.cells.resize(cols); touch(l); }
    m_tabs = QList<bool>(cols, false);
    for (int i = 0; i < cols; i += 8) m_tabs[i] = true;
    m_top = 0; m_bottom = rows - 1;
}

// ---- Orders
void Vt::escape(uchar c) {
    if (c >= 0x20 && c < 0x30) { m_inter = QByteArray(1, c); m_state = EscInter; return; }
    m_state = Ground;
    switch (c) {
    case '[': m_state = Csi; m_args = {{-1}}; m_priv = 0; m_inter.clear(); break;
    case ']': m_state = Osc; m_buf.clear(); break;
    case 'P': case 'X': case '^': case '_': m_state = Dcs; break;
    case '7': m_pen.row = m_row; m_pen.col = m_col; (m_alt ? m_savedAlt : m_saved) = m_pen; break;
    case '8': { const Pen p = m_alt ? m_savedAlt : m_saved; m_pen = p; m_row = qMin(p.row, m_rows - 1); m_col = qMin(p.col, m_cols); break; }
    case 'D': newline(); break;
    case 'E': newline(); m_col = 0; break;
    case 'H': m_tabs[col()] = true; break;
    case 'M': if (m_row == m_top) scrollDown(m_top, m_bottom, 1); else if (m_row > 0) --m_row; break;
    case 'c': { const auto old = m_dropped + m_lines.size(); reset(); m_dropped = old; state = Unknown; break; }
    case 0x1B: m_state = Esc; break;
    default: if (c < 0x20) control(c);
    }
}
void Vt::csi(uchar end) {
    const auto say = [this](const QByteArray &b) { if (reply) reply(b); };
    const int n = qMax(1, arg(0, 1));
    if (!m_inter.isEmpty()) {
        if (m_inter == " " && end == 'q') cursorShape = arg(0);
        else if (m_inter == "!" && end == 'p') { m_pen = {}; m_wrap = true; m_insert = false; appKeys = false; showCursor = true; m_top = 0; m_bottom = m_rows - 1; }
        else if (m_inter == "$" && end == 'p' && m_priv == '?') {
            const int m = arg(0);
            const auto s = [](bool on) { return on ? 1 : 2; };
            const int v = m == 1 ? s(appKeys) : m == 7 ? s(m_wrap) : m == 25 ? s(showCursor) : m == 1004 ? s(focusTold) : m == 1006 ? s(mouseSgr) : m == 1049 ? s(m_alt) : m == 2004 ? s(bracketed) : m == 2026 ? s(waiting) : m >= 1000 && m <= 1003 ? s(mouse == m) : 0;
            say("\x1b[?" + QByteArray::number(m) + ';' + QByteArray::number(v) + "$y");
        }
        return;
    }
    if (m_priv && end != 'h' && end != 'l' && end != 'J' && end != 'K' && end != 'n') {
        if (m_priv == '>' && end == 'c') say("\x1b[>41;354;0c");
        else if (m_priv == '>' && end == 'q') say("\x1bP>|GlOS 1.0\x1b\\");
        return;
    }
    const int c = col();
    switch (end) {
    case 'A': m_row = qMax(m_row >= m_top ? m_top : 0, m_row - n); m_col = c; break;
    case 'B': case 'e': m_row = qMin(m_row <= m_bottom ? m_bottom : m_rows - 1, m_row + n); m_col = c; break;
    case 'C': case 'a': m_col = qMin(m_cols - 1, c + n); break;
    case 'D': m_col = qMax(0, c - n); break;
    case 'E': m_row = qMin(m_row <= m_bottom ? m_bottom : m_rows - 1, m_row + n); m_col = 0; break;
    case 'F': m_row = qMax(m_row >= m_top ? m_top : 0, m_row - n); m_col = 0; break;
    case 'G': case '`': m_col = qMin(m_cols, n) - 1; break;
    case 'H': case 'f': goTo(n - 1, qMax(1, arg(1, 1)) - 1); break;
    case 'd': goTo(n - 1, c); break;
    case 'I': for (int i = 0; i < qMin(n, m_cols); ++i) control(9); break;
    case 'Z': for (int i = 0, x = c; i < qMin(n, m_cols); ++i) { while (x > 0 && !m_tabs[--x]) {} m_col = x; } break;
    case 'J': {
        const int how = arg(0);
        if (how == 0) { erase(m_row, c, m_cols); for (int r = m_row + 1; r < m_rows; ++r) erase(r, 0, m_cols); }
        else if (how == 1) { for (int r = 0; r < m_row; ++r) erase(r, 0, m_cols); erase(m_row, 0, c + 1); }
        else if (how == 2) {
            if (!m_alt && m_top == 0 && m_bottom == m_rows - 1) { // what was there can still be scrolled to
                int last = m_rows - 1;
                while (last >= 0 && at(last).used() == 0 && at(last).extras.isEmpty()) --last;
                scrollUp(0, m_rows - 1, last + 1);
            }
            for (int r = 0; r < m_rows; ++r) erase(r, 0, m_cols);
        } else if (how == 3) clearHistory();
        break;
    }
    case 'K': { const int how = arg(0); erase(m_row, how == 0 ? c : 0, how == 1 ? c + 1 : m_cols); break; }
    case 'L': if (m_row >= m_top && m_row <= m_bottom) scrollDown(m_row, m_bottom, n); m_col = 0; break;
    case 'M':
        if (m_row >= m_top && m_row <= m_bottom) {
            auto &all = m_alt ? m_other : m_lines;
            const int b = base();
            for (int i = qMin(n, m_bottom - m_row + 1); i > 0; --i) { Line fresh = blank(); touch(fresh); all.removeAt(b + m_row); all.insert(b + m_bottom, fresh); }
        }
        m_col = 0;
        break;
    case 'P': { Line &l = at(m_row); const int k = qMin(n, m_cols - c); if (l.cells[c].attr & Cell::Tail && c > 0) l.cells[c - 1] = empty(); l.cells.remove(c, k); l.cells.insert(l.cells.size(), k, empty()); if (l.cells[c].attr & Cell::Tail) l.cells[c] = empty(); touch(l); break; }
    case '@': { Line &l = at(m_row); const int k = qMin(n, m_cols - c); if (l.cells[c].attr & Cell::Tail) { if (c > 0) l.cells[c - 1] = empty(); l.cells[c] = empty(); } l.cells.insert(c, k, empty()); l.cells.resize(m_cols); if (l.cells.last().attr & Cell::Wide) l.cells.last() = empty(); touch(l); break; }
    case 'X': erase(m_row, c, c + n); break;
    case 'S': scrollUp(m_top, m_bottom, n); break;
    case 'T': scrollDown(m_top, m_bottom, n); break;
    case 'b': if (m_last) for (int i = 0; i < qMin(n, m_cols * m_rows); ++i) put(m_last); break;
    case 'c': say("\x1b[?62;22c"); break;
    case 'g': if (arg(0) == 3) m_tabs.fill(false); else m_tabs[c] = false; break;
    case 'h': case 'l': for (int i = 0; i < m_args.size(); ++i) mode(arg(i), end == 'h', m_priv == '?'); break;
    case 'm': sgr(); break;
    case 'n': if (arg(0) == 5) say("\x1b[0n"); else if (arg(0) == 6) say("\x1b[" + QByteArray(m_priv ? "?" : "") + QByteArray::number(m_row - (m_pen.origin ? m_top : 0) + 1) + ';' + QByteArray::number(c + 1) + 'R'); break;
    case 'r': { const int top = n - 1, bottom = qMin(m_rows, qMax(1, arg(1, m_rows))) - 1; if (top < bottom) { m_top = top; m_bottom = bottom; goTo(0, 0); } break; }
    case 's': m_pen.row = m_row; m_pen.col = m_col; (m_alt ? m_savedAlt : m_saved) = m_pen; break;
    case 'u': { const Pen p = m_alt ? m_savedAlt : m_saved; m_pen = p; m_row = qMin(p.row, m_rows - 1); m_col = qMin(p.col, m_cols); break; }
    case 't': if (arg(0) == 18) say("\x1b[8;" + QByteArray::number(m_rows) + ';' + QByteArray::number(m_cols) + 't'); break;
    }
}
void Vt::mode(int n, bool on, bool priv) {
    if (!priv) { if (n == 4) m_insert = on; else if (n == 20) m_lnm = on; return; }
    switch (n) {
    case 1: appKeys = on; break;
    case 6: m_pen.origin = on; goTo(0, 0); break;
    case 7: m_wrap = on; break;
    case 25: showCursor = on; break;
    case 47: case 1047: swap(on); break;
    case 1048: escape(on ? '7' : '8'); break;
    case 1049:
        if (on == m_alt) break;
        if (on) { m_pen.row = m_row; m_pen.col = m_col; m_saved = m_pen; swap(true); m_row = m_col = 0; }
        else { swap(false); m_pen = m_saved; m_row = qMin(m_saved.row, m_rows - 1); m_col = qMin(m_saved.col, m_cols); }
        break;
    case 1000: case 1002: case 1003: mouse = on ? n : 0; break;
    case 1004: focusTold = on; break;
    case 1006: mouseSgr = on; break;
    case 2004: bracketed = on; break;
    case 2026: waiting = on; break;
    }
}
void Vt::sgr() {
    Cell &p = m_pen.cell;
    for (int i = 0; i < m_args.size(); ++i) {
        const int n = arg(i);
        const auto bit = [&](quint16 b, bool on) { p.attr = on ? p.attr | b : p.attr & ~b; };
        if (n == 0) p = {};
        else if (n == 1) bit(Cell::Bold, true); else if (n == 2) bit(Cell::Dim, true); else if (n == 3) bit(Cell::Italic, true);
        else if (n == 4) bit(Cell::Under, m_args[i].value(1, 1) != 0); else if (n == 7) bit(Cell::Inverse, true); else if (n == 8) bit(Cell::Hidden, true); else if (n == 9) bit(Cell::Strike, true);
        else if (n == 21) bit(Cell::Under, true); else if (n == 22) bit(Cell::Bold | Cell::Dim, false); else if (n == 23) bit(Cell::Italic, false); else if (n == 24) bit(Cell::Under, false);
        else if (n == 27) bit(Cell::Inverse, false); else if (n == 28) bit(Cell::Hidden, false); else if (n == 29) bit(Cell::Strike, false);
        else if (n >= 30 && n <= 37) p.fg = 1u << 24 | (n - 30); else if (n == 39) p.fg = 0;
        else if (n >= 40 && n <= 47) p.bg = 1u << 24 | (n - 40); else if (n == 49) p.bg = 0;
        else if (n >= 90 && n <= 97) p.fg = 1u << 24 | (n - 82); else if (n >= 100 && n <= 107) p.bg = 1u << 24 | (n - 92);
        else if (n == 38 || n == 48) {
            quint32 v = 0;
            QList<int> a = m_args[i];
            const bool colons = a.size() > 1;
            if (!colons) { for (int k = i + 1; k < m_args.size() && k <= i + 4; ++k) a << arg(k); }
            if (a.value(1) == 5 && a.size() > 2) { v = 1u << 24 | (qBound(0, a[2], 255)); if (!colons) i += 2; }
            else if (a.value(1) == 2 && a.size() > 4) { const int o = colons && a.size() > 5 ? 3 : 2; v = 2u << 24 | qBound(0, a[o], 255) << 16 | qBound(0, a[o + 1], 255) << 8 | qBound(0, a[o + 2], 255); if (!colons) i += 4; }
            else break;
            (n == 38 ? p.fg : p.bg) = v;
        }
    }
}
void Vt::osc() {
    const int cut = m_buf.indexOf(';');
    const int n = m_buf.left(cut < 0 ? m_buf.size() : cut).toInt();
    const QByteArray rest = cut < 0 ? QByteArray() : m_buf.mid(cut + 1);
    if (n == 0 || n == 2) title = QString::fromUtf8(rest).left(200);
    else if (n == 7) { const QUrl u(QString::fromUtf8(rest)); if (u.isLocalFile() || u.scheme() == QLatin1String("file")) folder = u.path(QUrl::FullyDecoded); }
    else if ((n == 10 || n == 11) && rest == "?" && reply) reply(QByteArray(n == 10 ? "\x1b]10;rgb:" : "\x1b]11;rgb:") + ((n == 10) == light ? (light ? "0404/2020/3a3a" : "0e0e/1212/1818") : light ? "e4e4/efef/f7f7" : "e8e8/f0f0/f5f5") + "\x1b\\");
    else if (n == 133) {
        const char what = rest.isEmpty() ? 0 : rest[0];
        if (what == 'A') { if (m_col > 0) { m_col = 0; newline(); } at(m_row).prompt = true; touch(at(m_row)); }
        else if (what == 'B') { state = Asking; askLine = m_dropped + base() + m_row; askCol = m_col; }
        else if (what == 'C') { state = Running; if (started) started(); }
        else if (what == 'D') { lastExit = rest.mid(2).toInt(); if (state == Running && done) done(lastExit); state = Unknown; }
    } else if (n == 7770) { // from 'glos': picture;name;cols;rows  bar;colour;cols;share  dot;colour
        const auto f = rest.split(';');
        const QString name = QString::fromLatin1(f.value(1)).left(40);
        for (const QChar c : name) if (!(c.isLower() && c.unicode() < 128) && !c.isDigit() && c != u'-' && c != u'#') return;
        Extra e{f[0] == "bar" ? Extra::Bar : f[0] == "dot" ? Extra::Dot : Extra::Picture, m_col, qBound(1, f.value(2, "2").toInt(), 60), 1, name, 0};
        if (f[0] == "picture") e.rows = qBound(1, f.value(3, "1").toInt(), 12);
        else if (f[0] == "bar") e.share = qBound(0.0, f.value(3).toDouble(), 1.0);
        else if (f[0] != "dot") return;
        if (m_col + e.cols > m_cols) return;
        Line &l = at(m_row);
        l.extras.removeIf([&](const Extra &x) { return x.col == e.col; });
        l.extras << e;
        touch(l);
        advance(e.cols);
    }
}
