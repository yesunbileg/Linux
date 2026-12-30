#include "CalculatorEngine.hpp"
#include "CurrencyConverter.hpp"

#include <QSettings>
#include <QTemporaryDir>
#include <QtTest>

class CalculatorEngineTest final : public QObject
{
    Q_OBJECT

private slots:
    void basicArithmetic();
    void immediateEvaluation();
    void repeatedEquals();
    void decimalArithmetic();
    void unaryOperations();
    void percentageAndEditing();
    void clearEntryUsesZeroOperand_data();
    void clearEntryUsesZeroOperand();
    void decimalKeepsPendingExpression();
    void errorsAndClear();
    void memory();
    void pasteValue();
    void sameCurrencyConversion();
    void fractionalCurrencyRateWithLeadingZeros();
};

void CalculatorEngineTest::basicArithmetic()
{
    CalculatorEngine engine;
    engine.pressDigit("1");
    engine.pressDigit("2");
    engine.pressOperator("+");
    engine.pressDigit("3");
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("15"));
}

void CalculatorEngineTest::immediateEvaluation()
{
    CalculatorEngine engine;
    engine.pressDigit("2");
    engine.pressOperator("+");
    engine.pressDigit("3");
    engine.pressOperator("*");
    engine.pressDigit("4");
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("20"));
}

void CalculatorEngineTest::repeatedEquals()
{
    CalculatorEngine engine;
    engine.pressDigit("2");
    engine.pressOperator("+");
    engine.pressDigit("3");
    engine.pressEquals();
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("8"));
}

void CalculatorEngineTest::decimalArithmetic()
{
    CalculatorEngine engine;
    engine.pressDigit("0");
    engine.pressDecimal();
    engine.pressDigit("1");
    engine.pressOperator("+");
    engine.pressDigit("0");
    engine.pressDecimal();
    engine.pressDigit("2");
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("0.3"));
}

void CalculatorEngineTest::unaryOperations()
{
    CalculatorEngine engine;
    engine.pressDigit("9");
    engine.pressSquareRoot();
    QCOMPARE(engine.displayText(), QStringLiteral("3"));
    engine.pressSquare();
    QCOMPARE(engine.displayText(), QStringLiteral("9"));
    engine.pressReciprocal();
    QCOMPARE(engine.displayText(), QStringLiteral("0.11111111111111111111111111111111111111111111111111111111111111111111111111111111"));
}

void CalculatorEngineTest::percentageAndEditing()
{
    CalculatorEngine engine;
    engine.pressDigit("2");
    engine.pressDigit("0");
    engine.pressDigit("0");
    engine.pressOperator("+");
    engine.pressDigit("1");
    engine.pressDigit("0");
    engine.pressPercent();
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("220"));

    engine.pressClear();
    engine.pressDigit("1");
    engine.pressDigit("2");
    engine.pressBackspace();
    QCOMPARE(engine.displayText(), QStringLiteral("1"));
    engine.pressClearEntry();
    QCOMPARE(engine.displayText(), QStringLiteral("0"));
}

void CalculatorEngineTest::clearEntryUsesZeroOperand_data()
{
    QTest::addColumn<QString>("operation");
    QTest::addColumn<QString>("expected");
    QTest::newRow("add") << "+" << "11,000";
    QTest::newRow("subtract") << "-" << "11,000";
    QTest::newRow("multiply") << "*" << "0";
    QTest::newRow("divide") << "/" << "Cannot divide by zero";
}

void CalculatorEngineTest::clearEntryUsesZeroOperand()
{
    QFETCH(QString, operation);
    QFETCH(QString, expected);
    CalculatorEngine engine;
    QVERIFY(engine.pasteValue("11000"));
    engine.pressOperator(operation);
    engine.pressDigit("1");
    engine.pressDigit("5");
    engine.pressClearEntry();
    QCOMPARE(engine.displayText(), QStringLiteral("0"));
    engine.pressEquals();
    QCOMPARE(engine.displayText(), expected);
}

void CalculatorEngineTest::decimalKeepsPendingExpression()
{
    CalculatorEngine engine;
    engine.pressDigit("2");
    engine.pressOperator("+");
    engine.pressDecimal();
    engine.pressDigit("5");
    QCOMPARE(engine.expressionText(), QStringLiteral("2 +"));
    engine.pressEquals();
    QCOMPARE(engine.displayText(), QStringLiteral("2.5"));
}

void CalculatorEngineTest::errorsAndClear()
{
    CalculatorEngine engine;
    engine.pressDigit("5");
    engine.pressOperator("/");
    engine.pressDigit("0");
    engine.pressEquals();
    QVERIFY(engine.error());
    QVERIFY(engine.displayText().contains(QStringLiteral("zero"), Qt::CaseInsensitive));
    engine.pressClear();
    QVERIFY(!engine.error());
    QCOMPARE(engine.displayText(), QStringLiteral("0"));
}

void CalculatorEngineTest::memory()
{
    CalculatorEngine engine;
    QVERIFY(!engine.memoryAvailable());
    engine.pressDigit("7");
    engine.pressMemoryStore();
    QVERIFY(engine.memoryAvailable());
    engine.pressClear();
    engine.pressMemoryRecall();
    QCOMPARE(engine.displayText(), QStringLiteral("7"));
    engine.pressMemoryAdd();
    engine.pressMemoryRecall();
    QCOMPARE(engine.displayText(), QStringLiteral("14"));
    engine.pressMemoryClear();
    QVERIFY(!engine.memoryAvailable());
}

void CalculatorEngineTest::pasteValue()
{
    CalculatorEngine engine;
    QVERIFY(engine.pasteValue(QStringLiteral(" 12,345.60 ")));
    QCOMPARE(engine.displayText(), QStringLiteral("12,345.6"));

    engine.pressOperator("+");
    engine.pressDigit("5");
    QVERIFY(engine.pasteValue(QStringLiteral("-7.25")));
    QCOMPARE(engine.displayText(), QStringLiteral("-7.25"));
    QVERIFY(engine.expressionText().isEmpty());

    QVERIFY(!engine.pasteValue(QStringLiteral("2 + 3")));
    QCOMPARE(engine.displayText(), QStringLiteral("-7.25"));
}

void CalculatorEngineTest::sameCurrencyConversion()
{
    CurrencyConverter converter;
    QCOMPARE(converter.amountText(), QString());
    converter.setFromCurrency(QStringLiteral("USD"));
    converter.setToCurrency(QStringLiteral("USD"));
    converter.setAmountText(QStringLiteral("12.50"));
    converter.open();

    QVERIFY(converter.hasRate());
    QCOMPARE(converter.resultText(), QStringLiteral("12.5"));
    QCOMPARE(converter.rateText(), QStringLiteral("1 USD = 1 USD"));
}

void CalculatorEngineTest::fractionalCurrencyRateWithLeadingZeros()
{
    QTemporaryDir settingsDirectory;
    QVERIFY(settingsDirectory.isValid());
    QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, settingsDirectory.path());

    QSettings settings(QStringLiteral("Yesko"), QStringLiteral("yesko-win-calc"));
    settings.beginGroup(QStringLiteral("currency/EUR/USD"));
    settings.setValue(QStringLiteral("rate"), QStringLiteral("0.000291800000"));
    settings.setValue(QStringLiteral("date"), QStringLiteral("2026-08-14"));
    settings.endGroup();
    settings.sync();

    CurrencyConverter converter;
    converter.setFromCurrency(QStringLiteral("EUR"));
    converter.setAmountText(QStringLiteral("100000"));

    QVERIFY(converter.hasRate());
    QCOMPARE(converter.resultText(), QStringLiteral("29.18"));
    QCOMPARE(converter.rateText(), QStringLiteral("1 EUR = 0.0002918 USD"));
}

QTEST_GUILESS_MAIN(CalculatorEngineTest)

#include "test_calculator_engine.moc"
