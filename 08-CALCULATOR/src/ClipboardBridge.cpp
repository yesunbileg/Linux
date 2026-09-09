#include "ClipboardBridge.hpp"

#include <QClipboard>
#include <QGuiApplication>

void ClipboardBridge::copyText(const QString& text) const
{
    QGuiApplication::clipboard()->setText(text);
}

QString ClipboardBridge::text() const
{
    return QGuiApplication::clipboard()->text();
}
