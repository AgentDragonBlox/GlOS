#include "kinds.h"
#include <QHash>
#include <QMimeDatabase>

using namespace Qt::StringLiterals;

std::pair<QString, QString> Kinds::of(const QString &path, bool folder) {
    const QString name = path.section(u'/', -1);
    if (folder) {
        static const QHash<QString, QString> special{{u"Music"_s, u"folder-music"_s}, {u"Pictures"_s, u"folder-pictures"_s}, {u"Photos"_s, u"folder-pictures"_s}, {u"Wallpapers"_s, u"folder-pictures"_s},
            {u"Downloads"_s, u"folder-downloads"_s}, {u"Games"_s, u"folder-games"_s}, {u"Projects"_s, u"folder-blue"_s}, {u"Documents"_s, u"folder-blue"_s}, {u"Videos"_s, u"folder-green"_s}};
        return {u"Folder"_s, special.value(name, u"folder-yellow"_s)};
    }
    static const QHash<QString, std::pair<QString, QString>> known = [] {
        QHash<QString, std::pair<QString, QString>> h;
        const auto add = [&](const char *ends, const QString &word, const QString &picture) { for (const auto &e : QString::fromLatin1(ends).split(u' ')) h.insert(e, {word, u"file-"_s + picture}); };
        add("pdf", u"PDF document"_s, u"pdf"_s); add("txt md log", u"Text file"_s, u"text"_s); add("doc docx odt rtf", u"Document"_s, u"text"_s); add("epub", u"Book"_s, u"text"_s); add("ics", u"Calendar file"_s, u"text"_s);
        add("png jpg jpeg webp svg gif bmp avif heic tif tiff", u"Picture"_s, u"picture"_s);
        add("mp3 flac ogg m4a opus aac", u"Song"_s, u"song"_s); add("wav", u"Sound"_s, u"song"_s);
        add("mp4 mkv webm mov avi m4v", u"Video"_s, u"film"_s);
        add("xls xlsx ods", u"Spreadsheet"_s, u"sheet"_s); add("csv", u"Table"_s, u"sheet"_s); add("ppt pptx odp", u"Slides"_s, u"sheet"_s);
        add("py", u"Python file"_s, u"code"_s); add("js ts sh lua", u"Script"_s, u"code"_s); add("c cpp h hpp rs go java qml css json xml yml yaml toml", u"Code"_s, u"code"_s); add("html htm", u"Web page"_s, u"code"_s);
        add("zip 7z rar tar gz tgz xz zst bz2", u"Packed file"_s, u"zip"_s); add("iso img", u"Disk image"_s, u"zip"_s);
        add("desktop", u"Shortcut"_s, u"other"_s); add("flatpak flatpakref", u"App to install"_s, u"zip"_s); add("ttf otf", u"Font"_s, u"text"_s); add("appimage", u"Program"_s, u"other"_s); add("exe", u"Windows app"_s, u"other"_s); add("msi", u"Windows installer"_s, u"zip"_s);
        return h;
    }();
    if (const int dot = name.lastIndexOf(u'.'); dot > 0)
        if (const auto k = known.constFind(name.mid(dot + 1).toLower()); k != known.cend()) return *k;
    static const QMimeDatabase db;
    const auto type = db.mimeTypeForFile(path);
    const QString m = type.name();
    if (m.startsWith("image/"_L1)) return {u"Picture"_s, u"file-picture"_s};
    if (m.startsWith("audio/"_L1)) return {u"Sound"_s, u"file-song"_s};
    if (m.startsWith("video/"_L1)) return {u"Video"_s, u"file-film"_s};
    if (type.inherits(u"text/plain"_s)) return {u"Text file"_s, u"file-text"_s};
    if (m == "application/x-executable"_L1 || m == "application/x-pie-executable"_L1) return {u"Program"_s, u"file-other"_s};
    return {u"File"_s, u"file-other"_s};
}
