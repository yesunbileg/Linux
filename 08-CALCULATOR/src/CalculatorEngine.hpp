#pragma once

#include <QObject>
#include <QString>

#include <gmpxx.h>

class CalculatorEngine final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString displayText READ displayText NOTIFY stateChanged)
    Q_PROPERTY(QString expressionText READ expressionText NOTIFY stateChanged)
    Q_PROPERTY(bool memoryAvailable READ memoryAvailable NOTIFY stateChanged)
    Q_PROPERTY(bool error READ error NOTIFY stateChanged)
    Q_PROPERTY(bool canBackspace READ canBackspace NOTIFY stateChanged)

public:
    explicit CalculatorEngine(QObject* parent = nullptr);

    QString displayText() const;
    QString expressionText() const;
    bool memoryAvailable() const;
    bool error() const;
    bool canBackspace() const;

    Q_INVOKABLE void pressDigit(const QString& digit);
    Q_INVOKABLE void pressDecimal();
    Q_INVOKABLE void pressOperator(const QString& operation);
    Q_INVOKABLE void pressEquals();
    Q_INVOKABLE void pressPercent();
    Q_INVOKABLE void pressSign();
    Q_INVOKABLE void pressReciprocal();
    Q_INVOKABLE void pressSquare();
    Q_INVOKABLE void pressSquareRoot();
    Q_INVOKABLE void pressClearEntry();
    Q_INVOKABLE void pressClear();
    Q_INVOKABLE void pressBackspace();
    Q_INVOKABLE void pressMemoryClear();
    Q_INVOKABLE void pressMemoryRecall();
    Q_INVOKABLE void pressMemoryAdd();
    Q_INVOKABLE void pressMemorySubtract();
    Q_INVOKABLE void pressMemoryStore();
    Q_INVOKABLE bool pasteValue(const QString& text);

    static bool parseInput(const QString& input, mpq_class& result);

signals:
    void stateChanged();

private:
    enum class Operation {
        None,
        Add,
        Subtract,
        Multiply,
        Divide,
    };

    static QString plainString(const mpq_class& value, int fractionalDigits = 80);
    static QString scientificString(const QString& plain);
    static QString groupedString(const QString& value);
    static QString operationSymbol(Operation operation);
    static Operation operationFromString(const QString& operation);

    mpq_class currentValue() const;
    bool apply(Operation operation, const mpq_class& left, const mpq_class& right, mpq_class& result) const;
    bool applyPending(const mpq_class& right);
    void setResult(const mpq_class& value);
    void setInput(const QString& input);
    void setError(const QString& message);
    void resetCalculation();
    void clearErrorIfNeeded();
    void emitState();

    QString currentInput_ = QStringLiteral("0");
    QString expressionText_;
    QString errorText_;

    mpq_class accumulator_ = 0;
    mpq_class memory_ = 0;
    mpq_class repeatOperand_ = 0;

    Operation pendingOperation_ = Operation::None;
    Operation repeatOperation_ = Operation::None;

    bool hasAccumulator_ = false;
    bool waitingForOperand_ = true;
    bool justEvaluated_ = false;
    bool error_ = false;
    bool memorySet_ = false;
};
