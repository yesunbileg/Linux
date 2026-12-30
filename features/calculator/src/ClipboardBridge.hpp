#pragma once

#include <QObject>

class ClipboardBridge final : public QObject
{
    Q_OBJECT

public:
    using QObject::QObject;

    Q_INVOKABLE void copyText(const QString& text) const;
    Q_INVOKABLE QString text() const;
};
