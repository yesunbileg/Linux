#include "CalculatorEngine.hpp"
#include "ClipboardBridge.hpp"
#include "CurrencyConverter.hpp"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTest>

#include <memory>

class CalculatorKeyboardTest final : public QObject
{
    Q_OBJECT

private:
    CalculatorEngine calculator_;
    ClipboardBridge clipboard_;
    CurrencyConverter converter_;
    std::unique_ptr<QQmlApplicationEngine> qml_;
    QQuickWindow* window_ = nullptr;

    QQuickItem* button(const QString& label) const
    {
        if (!window_ || !window_->contentItem()) {
            return nullptr;
        }

        QList<QQuickItem*> pending{window_->contentItem()};
        while (!pending.isEmpty()) {
            QQuickItem* item = pending.takeLast();
            if (item->metaObject()->indexOfProperty("label") >= 0
                    && item->property("label").toString() == label) {
                return item;
            }
            pending.append(item->childItems());
        }
        return nullptr;
    }

    bool clickButton(const QString& label)
    {
        QQuickItem* item = button(label);
        if (!item) {
            QTest::qFail(qPrintable(QStringLiteral("Could not find calculator button '%1'").arg(label)),
                         __FILE__, __LINE__);
            return false;
        }
        const QPoint position = item->mapToScene(item->boundingRect().center()).toPoint();
        QTest::mouseClick(window_, Qt::LeftButton, Qt::NoModifier, position);
        QCoreApplication::processEvents();
        return true;
    }

    void typeKeys(const QString& keys)
    {
        for (const QChar key : keys) {
            QTest::keyClick(window_, key.toLatin1());
        }
    }

    QObject* calculatorWindowObject() const
    {
        if (!qml_ || qml_->rootObjects().isEmpty()) {
            return nullptr;
        }
        const auto objects = qml_->rootObjects().constFirst()->findChildren<QObject*>();
        for (QObject* object : objects) {
            if (object->metaObject()->indexOfProperty("converterOpen") >= 0) {
                return object;
            }
        }
        return nullptr;
    }

private slots:
    void init()
    {
        calculator_.pressClear();
        qml_ = std::make_unique<QQmlApplicationEngine>();
        qml_->rootContext()->setContextProperty(QStringLiteral("calculator"), &calculator_);
        qml_->rootContext()->setContextProperty(QStringLiteral("clipboardBridge"), &clipboard_);
        qml_->rootContext()->setContextProperty(QStringLiteral("currencyConverter"), &converter_);
        qml_->loadFromModule(QStringLiteral("Yesko.WinCalc"), QStringLiteral("Main"));
        QVERIFY2(!qml_->rootObjects().isEmpty(), "Production calculator QML failed to load");
        window_ = qobject_cast<QQuickWindow*>(qml_->rootObjects().constFirst());
        QVERIFY2(window_, "Production Main.qml did not create a QQuickWindow");
        QTRY_VERIFY(window_->isVisible());
        QCoreApplication::processEvents();
    }

    void cleanup()
    {
        qml_.reset();
        window_ = nullptr;
    }

    void returnAfterMouseClickClearEvaluatesKeyboardExpression()
    {
        QVERIFY(clickButton(QStringLiteral("C")));
        typeKeys(QStringLiteral("11000*15"));
        QTest::keyClick(window_, Qt::Key_Return);

        QCOMPARE(calculator_.displayText(), QStringLiteral("165,000"));
    }

    void keypadEnterAfterMouseClickedDigitEvaluatesExpression()
    {
        typeKeys(QStringLiteral("2+3"));
        QVERIFY(clickButton(QStringLiteral("7")));
        QTest::keyClick(window_, Qt::Key_Enter);

        QCOMPARE(calculator_.displayText(), QStringLiteral("39"));
    }

    void modifiedDigitDoesNotEnterCalculatorValue()
    {
        typeKeys(QStringLiteral("2"));
        QTest::keyClick(window_, Qt::Key_5, Qt::ControlModifier);

        QCOMPARE(calculator_.displayText(), QStringLiteral("2"));
    }

    void converterEnterDoesNotEvaluateHiddenCalculatorAndReturnRestoresKeyboard()
    {
        calculator_.pressClear();
        typeKeys(QStringLiteral("2+3"));
        QCOMPARE(calculator_.displayText(), QStringLiteral("3"));

        converter_.setFromCurrency(QStringLiteral("USD"));
        converter_.setToCurrency(QStringLiteral("USD"));
        QObject* calculatorWindow = calculatorWindowObject();
        QVERIFY(calculatorWindow);
        QVERIFY(calculatorWindow->setProperty("converterOpen", true));
        QTRY_VERIFY(calculatorWindow->property("converterOpen").toBool());
        QCoreApplication::processEvents();
        QTest::keyClick(window_, Qt::Key_Return);
        QCOMPARE(calculator_.displayText(), QStringLiteral("3"));

        QVERIFY(calculatorWindow->setProperty("converterOpen", false));
        QTRY_VERIFY(!calculatorWindow->property("converterOpen").toBool());
        QCoreApplication::processEvents();
        calculator_.pressClear();
        typeKeys(QStringLiteral("11000*15"));
        QTest::keyClick(window_, Qt::Key_Return);
        QCOMPARE(calculator_.displayText(), QStringLiteral("165,000"));
    }

    void repeatedEnterAppliesLastOperationAfterMouseEquals()
    {
        typeKeys(QStringLiteral("2+3"));
        QVERIFY(clickButton(QStringLiteral("=")));
        QCOMPARE(calculator_.displayText(), QStringLiteral("5"));
        QTest::keyClick(window_, Qt::Key_Return);
        QCOMPARE(calculator_.displayText(), QStringLiteral("8"));
    }

    void changeOperatorBeforeSecondOperand()
    {
        typeKeys(QStringLiteral("12*/"));
        QCOMPARE(calculator_.expressionText(), QStringLiteral("12 ÷"));
        typeKeys(QStringLiteral("3"));
        QTest::keyClick(window_, Qt::Key_Return);
        QCOMPARE(calculator_.displayText(), QStringLiteral("4"));

        calculator_.pressClear();
        QVERIFY(clickButton(QStringLiteral("9")));
        QVERIFY(clickButton(QStringLiteral("×")));
        QVERIFY(clickButton(QStringLiteral("÷")));
        QCOMPARE(calculator_.expressionText(), QStringLiteral("9 ÷"));
        QVERIFY(clickButton(QStringLiteral("3")));
        QVERIFY(clickButton(QStringLiteral("=")));
        QCOMPARE(calculator_.displayText(), QStringLiteral("3"));
    }

    void spaceActivatesMouseFocusedClearButton()
    {
        QVERIFY(clickButton(QStringLiteral("C")));
        typeKeys(QStringLiteral("12"));
        QCOMPARE(calculator_.displayText(), QStringLiteral("12"));
        QTest::keyClick(window_, Qt::Key_Space);
        QCOMPARE(calculator_.displayText(), QStringLiteral("0"));
    }

    void heldSpaceDoesNotRepeatFocusedButton()
    {
        typeKeys(QStringLiteral("2+3"));
        QVERIFY(clickButton(QStringLiteral("=")));
        QTest::keyPress(window_, Qt::Key_Space);
        QCOMPARE(calculator_.displayText(), QStringLiteral("8"));
        QKeyEvent repeatedPress(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier,
                                QStringLiteral(" "), true);
        QCoreApplication::sendEvent(window_, &repeatedPress);
        QTest::keyRelease(window_, Qt::Key_Space);
        QCOMPARE(calculator_.displayText(), QStringLiteral("8"));
    }
};

QTEST_MAIN(CalculatorKeyboardTest)

#include "test_calculator_keyboard.moc"
