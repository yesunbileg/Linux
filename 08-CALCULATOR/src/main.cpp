#include "CalculatorEngine.hpp"
#include "ClipboardBridge.hpp"
#include "CurrencyConverter.hpp"

#include <QGuiApplication>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>

namespace {
constexpr auto kServerName = "yesko-win-calc-single-instance-v1";
}

int main(int argc, char* argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("yesko-win-calc"));
    app.setApplicationDisplayName(QStringLiteral("Calculator"));
    app.setDesktopFileName(QStringLiteral("yesko-win-calc"));
    app.setOrganizationName(QStringLiteral("Yesko"));

    QLocalSocket probe;
    probe.connectToServer(QString::fromLatin1(kServerName));
    if (probe.waitForConnected(80)) {
        probe.write("toggle\n");
        probe.flush();
        probe.waitForBytesWritten(80);
        return 0;
    }

    QLocalServer server;
    QLocalServer::removeServer(QString::fromLatin1(kServerName));
    if (!server.listen(QString::fromLatin1(kServerName))) {
        qWarning("Unable to create the single-instance endpoint: %s", qPrintable(server.errorString()));
    }

    CalculatorEngine calculator;
    ClipboardBridge clipboard;
    CurrencyConverter currencyConverter;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("calculator"), &calculator);
    engine.rootContext()->setContextProperty(QStringLiteral("clipboardBridge"), &clipboard);
    engine.rootContext()->setContextProperty(QStringLiteral("currencyConverter"), &currencyConverter);
    engine.loadFromModule(QStringLiteral("Yesko.WinCalc"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    QObject* root = engine.rootObjects().constFirst();
    QObject::connect(&server, &QLocalServer::newConnection, root, [root, &server]() {
        while (server.hasPendingConnections()) {
            QLocalSocket* socket = server.nextPendingConnection();
            QObject::connect(socket, &QLocalSocket::readyRead, socket, [root, socket]() {
                socket->readAll();
                QMetaObject::invokeMethod(root, "toggleWindow", Qt::QueuedConnection);
                socket->disconnectFromServer();
            });
            QObject::connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
        }
    });

    return app.exec();
}
