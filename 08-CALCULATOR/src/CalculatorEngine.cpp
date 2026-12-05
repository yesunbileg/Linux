#include "CalculatorEngine.hpp"

#include <mpfr.h>

#include <algorithm>
#include <cctype>

#include <QRegularExpression>

namespace {

QString trimDecimal(QString value)
{
    const qsizetype dot = value.indexOf(QLatin1Char('.'));
    if (dot >= 0) {
        while (value.endsWith(QLatin1Char('0'))) {
            value.chop(1);
        }
        if (value.endsWith(QLatin1Char('.'))) {
            value.chop(1);
        }
    }
    if (value.isEmpty() || value == QLatin1String("-0")) {
        return QStringLiteral("0");
    }
    return value;
}

QString mpzString(const mpz_class& value)
{
    return QString::fromLatin1(value.get_str(10).c_str());
}

QString mpfrToDecimal(const mpfr_t value)
{
    if (mpfr_nan_p(value) || mpfr_inf_p(value)) {
        return {};
    }

    mpfr_exp_t exponent = 0;
    char* raw = mpfr_get_str(nullptr, &exponent, 10, 90, value, MPFR_RNDN);
    if (!raw) {
        return {};
    }

    QString digits = QString::fromLatin1(raw);
    mpfr_free_str(raw);
    if (digits.isEmpty()) {
        return QStringLiteral("0");
    }

    const bool negative = digits.startsWith(QLatin1Char('-'));
    if (negative) {
        digits.remove(0, 1);
    }

    QString result;
    if (exponent <= 0) {
        result = QStringLiteral("0.") + QString(-exponent, QLatin1Char('0')) + digits;
    } else if (exponent >= digits.size()) {
        result = digits + QString(exponent - digits.size(), QLatin1Char('0'));
    } else {
        result = digits.left(exponent) + QLatin1Char('.') + digits.mid(exponent);
    }

    result = trimDecimal(result);
    return negative && result != QLatin1String("0") ? QLatin1Char('-') + result : result;
}

mpq_class sqrtAsRational(const mpq_class& value, bool& ok)
{
    ok = false;
    if (value < 0) {
        return 0;
    }

    mpfr_t input;
    mpfr_t output;
    mpfr_init2(input, 320);
    mpfr_init2(output, 320);
    mpfr_set_q(input, value.get_mpq_t(), MPFR_RNDN);
    mpfr_sqrt(output, input, MPFR_RNDN);
    const QString decimal = mpfrToDecimal(output);
    mpfr_clear(input);
    mpfr_clear(output);

    mpq_class result;
    if (!CalculatorEngine::parseInput(decimal, result)) {
        return 0;
    }
    ok = true;
    return result;
}

} // namespace

CalculatorEngine::CalculatorEngine(QObject* parent)
    : QObject(parent)
{
}

QString CalculatorEngine::displayText() const
{
    if (error_) {
        return errorText_;
    }

    QString value = currentInput_;
    if (value.size() > 32 && !value.contains(QLatin1Char('.'))) {
        value = scientificString(value);
    }
    return groupedString(value);
}

QString CalculatorEngine::expressionText() const
{
    return expressionText_;
}

bool CalculatorEngine::memoryAvailable() const
{
    return memorySet_;
}

bool CalculatorEngine::error() const
{
    return error_;
}

bool CalculatorEngine::canBackspace() const
{
    return !error_ && !waitingForOperand_ && !justEvaluated_ && currentInput_ != QLatin1String("0");
}

void CalculatorEngine::pressDigit(const QString& digit)
{
    if (digit.size() != 1 || !digit.at(0).isDigit()) {
        return;
    }
    clearErrorIfNeeded();

    if (waitingForOperand_ || justEvaluated_) {
        const bool wasEvaluated = justEvaluated_;
        currentInput_ = digit == QLatin1String("0") ? QStringLiteral("0") : digit;
        waitingForOperand_ = false;
        justEvaluated_ = false;
        if (wasEvaluated) {
            expressionText_.clear();
        }
    } else if (currentInput_ == QLatin1String("0")) {
        currentInput_ = digit;
    } else if (currentInput_ == QLatin1String("-0")) {
        currentInput_ = QLatin1String("-") + digit;
    } else if (currentInput_.size() < 80) {
        currentInput_ += digit;
    }
    emitState();
}

void CalculatorEngine::pressDecimal()
{
    clearErrorIfNeeded();
    if (waitingForOperand_ || justEvaluated_) {
        const bool wasEvaluated = justEvaluated_;
        currentInput_ = QStringLiteral("0.");
        waitingForOperand_ = false;
        justEvaluated_ = false;
        if (wasEvaluated) {
            expressionText_.clear();
        }
    } else if (!currentInput_.contains(QLatin1Char('.'))) {
        currentInput_ += QLatin1Char('.');
    }
    emitState();
}

void CalculatorEngine::pressOperator(const QString& operation)
{
    clearErrorIfNeeded();
    const Operation next = operationFromString(operation);
    if (next == Operation::None) {
        return;
    }

    if (hasAccumulator_ && !waitingForOperand_) {
        if (!applyPending(currentValue())) {
            return;
        }
    } else if (!hasAccumulator_) {
        accumulator_ = currentValue();
        hasAccumulator_ = true;
    }

    pendingOperation_ = next;
    repeatOperation_ = Operation::None;
    repeatOperand_ = 0;
    waitingForOperand_ = true;
    justEvaluated_ = false;
    expressionText_ = groupedString(plainString(accumulator_)) + QLatin1Char(' ') + operationSymbol(next);
    emitState();
}

void CalculatorEngine::pressEquals()
{
    clearErrorIfNeeded();

    if (pendingOperation_ != Operation::None) {
        const mpq_class right = waitingForOperand_ ? accumulator_ : currentValue();
        repeatOperand_ = right;
        repeatOperation_ = pendingOperation_;
        if (!applyPending(right)) {
            return;
        }
        pendingOperation_ = Operation::None;
        hasAccumulator_ = false;
        waitingForOperand_ = true;
        justEvaluated_ = true;
        expressionText_.clear();
        emitState();
        return;
    }

    if (justEvaluated_ && repeatOperation_ != Operation::None) {
        const mpq_class left = currentValue();
        mpq_class result;
        if (!apply(repeatOperation_, left, repeatOperand_, result)) {
            setError(QStringLiteral("Cannot divide by zero"));
            emitState();
            return;
        }
        setResult(result);
        emitState();
    }
}

void CalculatorEngine::pressPercent()
{
    clearErrorIfNeeded();
    const mpq_class value = currentValue();
    mpq_class result = value / 100;
    if (hasAccumulator_ && pendingOperation_ != Operation::None
        && (pendingOperation_ == Operation::Add || pendingOperation_ == Operation::Subtract)) {
        result = (accumulator_ * value) / 100;
    }
    setResult(result);
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressSign()
{
    clearErrorIfNeeded();
    setResult(-currentValue());
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressReciprocal()
{
    clearErrorIfNeeded();
    const mpq_class value = currentValue();
    if (value == 0) {
        setError(QStringLiteral("Cannot divide by zero"));
        emitState();
        return;
    }
    setResult(1 / value);
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressSquare()
{
    clearErrorIfNeeded();
    const mpq_class value = currentValue();
    setResult(value * value);
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressSquareRoot()
{
    clearErrorIfNeeded();
    bool ok = false;
    const mpq_class result = sqrtAsRational(currentValue(), ok);
    if (!ok) {
        setError(QStringLiteral("Invalid input"));
        emitState();
        return;
    }
    setResult(result);
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressClearEntry()
{
    clearErrorIfNeeded();
    setInput(QStringLiteral("0"));
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressClear()
{
    resetCalculation();
    emitState();
}

void CalculatorEngine::pressBackspace()
{
    if (!canBackspace()) {
        return;
    }
    currentInput_.chop(1);
    if (currentInput_.isEmpty() || currentInput_ == QLatin1String("-")) {
        currentInput_ = QStringLiteral("0");
    }
    emitState();
}

void CalculatorEngine::pressMemoryClear()
{
    memory_ = 0;
    memorySet_ = false;
    emitState();
}

void CalculatorEngine::pressMemoryRecall()
{
    if (!memorySet_) {
        return;
    }
    setResult(memory_);
    waitingForOperand_ = false;
    justEvaluated_ = false;
    emitState();
}

void CalculatorEngine::pressMemoryAdd()
{
    memory_ += currentValue();
    memorySet_ = true;
    emitState();
}

void CalculatorEngine::pressMemorySubtract()
{
    memory_ -= currentValue();
    memorySet_ = true;
    emitState();
}

void CalculatorEngine::pressMemoryStore()
{
    memory_ = currentValue();
    memorySet_ = true;
    emitState();
}

bool CalculatorEngine::pasteValue(const QString& text)
{
    QString normalized = text.trimmed();
    normalized.remove(QLatin1Char(','));
    if (normalized.size() > 82) {
        return false;
    }

    mpq_class value;
    if (!parseInput(normalized, value)) {
        return false;
    }

    resetCalculation();
    setResult(value);
    justEvaluated_ = false;
    emitState();
    return true;
}

bool CalculatorEngine::parseInput(const QString& input, mpq_class& result)
{
    QString value = input.trimmed();
    if (value.isEmpty()) {
        return false;
    }

    bool negative = false;
    if (value.startsWith(QLatin1Char('-'))) {
        negative = true;
        value.remove(0, 1);
    } else if (value.startsWith(QLatin1Char('+'))) {
        value.remove(0, 1);
    }

    const qsizetype dot = value.indexOf(QLatin1Char('.'));
    if (dot >= 0 && value.indexOf(QLatin1Char('.'), dot + 1) >= 0) {
        return false;
    }
    QString integerPart = dot < 0 ? value : value.left(dot);
    QString fractionPart = dot < 0 ? QString() : value.mid(dot + 1);
    if (integerPart.isEmpty()) {
        integerPart = QStringLiteral("0");
    }
    if (integerPart.contains(QRegularExpression(QStringLiteral("[^0-9]")))
        || fractionPart.contains(QRegularExpression(QStringLiteral("[^0-9]")))) {
        return false;
    }
    const QString digits = integerPart + fractionPart;
    mpz_class numerator(digits.toLatin1().constData(), 10);
    mpz_class denominator = 1;
    for (qsizetype index = 0; index < fractionPart.size(); ++index) {
        denominator *= 10;
    }
    if (negative) {
        numerator = -numerator;
    }
    result = mpq_class(numerator, denominator);
    return true;
}

QString CalculatorEngine::plainString(const mpq_class& value, int fractionalDigits)
{
    if (value == 0) {
        return QStringLiteral("0");
    }

    const bool negative = value < 0;
    mpz_class numerator = value.get_num();
    mpz_class denominator = value.get_den();
    if (negative) {
        numerator = -numerator;
    }

    const mpz_class integerPart = numerator / denominator;
    mpz_class remainder = numerator % denominator;
    QString result = mpzString(integerPart);
    if (remainder == 0 || fractionalDigits <= 0) {
        return negative ? QLatin1Char('-') + result : result;
    }

    QString fraction;
    for (int index = 0; index < fractionalDigits && remainder != 0; ++index) {
        remainder *= 10;
        const mpz_class digit = remainder / denominator;
        remainder %= denominator;
        fraction += QChar(static_cast<char>('0' + static_cast<int>(digit.get_ui())));
    }

    result += QLatin1Char('.') + fraction;
    result = trimDecimal(result);
    return negative ? QLatin1Char('-') + result : result;
}

QString CalculatorEngine::scientificString(const QString& plain)
{
    QString value = plain;
    const bool negative = value.startsWith(QLatin1Char('-'));
    if (negative) {
        value.remove(0, 1);
    }
    const qsizetype dot = value.indexOf(QLatin1Char('.'));
    QString digits = value;
    qsizetype decimalPosition = dot < 0 ? value.size() : dot;
    digits.remove(QLatin1Char('.'));

    while (digits.startsWith(QLatin1Char('0'))) {
        digits.remove(0, 1);
        --decimalPosition;
    }
    if (digits.isEmpty()) {
        return QStringLiteral("0");
    }
    const int exponent = decimalPosition - 1;
    QString mantissa = digits.left(1);
    if (digits.size() > 1) {
        mantissa += QLatin1Char('.') + digits.mid(1, 15);
        mantissa = trimDecimal(mantissa);
    }
    return (negative ? QLatin1String("-") : QLatin1String("")) + mantissa
        + QLatin1String("e") + (exponent >= 0 ? QLatin1String("+") : QLatin1String(""))
        + QString::number(exponent);
}

QString CalculatorEngine::groupedString(const QString& value)
{
    if (value.contains(QLatin1Char('e'))) {
        return value;
    }
    const bool negative = value.startsWith(QLatin1Char('-'));
    QString unsignedValue = negative ? value.mid(1) : value;
    const qsizetype dot = unsignedValue.indexOf(QLatin1Char('.'));
    QString integer = dot < 0 ? unsignedValue : unsignedValue.left(dot);
    const QString fraction = dot < 0 ? QString() : unsignedValue.mid(dot);
    QString grouped;
    for (qsizetype index = 0; index < integer.size(); ++index) {
        if (index > 0 && (integer.size() - index) % 3 == 0) {
            grouped += QLatin1Char(',');
        }
        grouped += integer.at(index);
    }
    return (negative ? QLatin1String("-") : QLatin1String("")) + grouped + fraction;
}

QString CalculatorEngine::operationSymbol(Operation operation)
{
    switch (operation) {
    case Operation::Add: return QStringLiteral("+");
    case Operation::Subtract: return QStringLiteral("−");
    case Operation::Multiply: return QStringLiteral("×");
    case Operation::Divide: return QStringLiteral("÷");
    case Operation::None: break;
    }
    return {};
}

CalculatorEngine::Operation CalculatorEngine::operationFromString(const QString& operation)
{
    if (operation == QLatin1String("+") || operation == QLatin1String("Add")) return Operation::Add;
    if (operation == QLatin1String("-") || operation == QLatin1String("−") || operation == QLatin1String("Subtract")) return Operation::Subtract;
    if (operation == QLatin1String("*") || operation == QLatin1String("×") || operation == QLatin1String("Multiply")) return Operation::Multiply;
    if (operation == QLatin1String("/") || operation == QLatin1String("÷") || operation == QLatin1String("Divide")) return Operation::Divide;
    return Operation::None;
}

mpq_class CalculatorEngine::currentValue() const
{
    mpq_class value;
    if (!parseInput(currentInput_, value)) {
        return 0;
    }
    return value;
}

bool CalculatorEngine::apply(Operation operation, const mpq_class& left, const mpq_class& right, mpq_class& result) const
{
    switch (operation) {
    case Operation::Add: result = left + right; return true;
    case Operation::Subtract: result = left - right; return true;
    case Operation::Multiply: result = left * right; return true;
    case Operation::Divide:
        if (right == 0) return false;
        result = left / right;
        return true;
    case Operation::None: break;
    }
    return false;
}

bool CalculatorEngine::applyPending(const mpq_class& right)
{
    mpq_class result;
    if (!apply(pendingOperation_, accumulator_, right, result)) {
        setError(QStringLiteral("Cannot divide by zero"));
        emitState();
        return false;
    }
    setResult(result);
    accumulator_ = result;
    return true;
}

void CalculatorEngine::setResult(const mpq_class& value)
{
    currentInput_ = plainString(value);
    waitingForOperand_ = false;
}

void CalculatorEngine::setInput(const QString& input)
{
    currentInput_ = input;
}

void CalculatorEngine::setError(const QString& message)
{
    error_ = true;
    errorText_ = message;
    pendingOperation_ = Operation::None;
    hasAccumulator_ = false;
    waitingForOperand_ = true;
    justEvaluated_ = true;
}

void CalculatorEngine::resetCalculation()
{
    currentInput_ = QStringLiteral("0");
    expressionText_.clear();
    errorText_.clear();
    accumulator_ = 0;
    repeatOperand_ = 0;
    pendingOperation_ = Operation::None;
    repeatOperation_ = Operation::None;
    hasAccumulator_ = false;
    waitingForOperand_ = true;
    justEvaluated_ = false;
    error_ = false;
}

void CalculatorEngine::clearErrorIfNeeded()
{
    if (error_) {
        resetCalculation();
    }
}

void CalculatorEngine::emitState()
{
    emit stateChanged();
}
