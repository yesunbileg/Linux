#include "CurrencyConverter.hpp"

#include <QDateTime>
#include <QDate>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSettings>
#include <QUrl>

#include <iterator>

namespace {

struct CurrencyInfo {
    const char* code;
    const char* name;
    const char* symbol;
};

constexpr CurrencyInfo kCurrencies[] = {
    {"MNT", "Mongolian Tögrög", "₮"},
    {"USD", "United States Dollar", "$"},
    {"EUR", "Euro", "€"},
    {"GBP", "British Pound", "£"},
    {"JPY", "Japanese Yen", "¥"},
    {"CNY", "Chinese Yuan", "¥"},
    {"KRW", "South Korean Won", "₩"},
    {"RUB", "Russian Ruble", "₽"},
    {"AUD", "Australian Dollar", "$"},
    {"CAD", "Canadian Dollar", "$"},
    {"CHF", "Swiss Franc", "CHF"},
    {"SGD", "Singapore Dollar", "$"},
    {"HKD", "Hong Kong Dollar", "$"},
    {"INR", "Indian Rupee", "₹"},
    {"TRY", "Turkish Lira", "₺"},
    {"THB", "Thai Baht", "฿"},
    {"AED", "United Arab Emirates Dirham", "د.إ"},
    {"SEK", "Swedish Krona", "kr"},
    {"NOK", "Norwegian Krone", "kr"},
    {"PLN", "Polish Złoty", "zł"},
    {"BRL", "Brazilian Real", "R$"},
    {"ZAR", "South African Rand", "R"},
};

const CurrencyInfo* findCurrency(const QString& code)
{
    for (const CurrencyInfo& currency : kCurrencies) {
        if (code == QLatin1String(currency.code)) {
            return &currency;
        }
    }
    return nullptr;
}

QString trimDecimal(QString value)
{
    while (value.contains(QLatin1Char('.')) && value.endsWith(QLatin1Char('0'))) {
        value.chop(1);
    }
    if (value.endsWith(QLatin1Char('.'))) {
        value.chop(1);
    }
    return value.isEmpty() ? QStringLiteral("0") : value;
}

} // namespace

CurrencyConverter::CurrencyConverter(QObject* parent)
    : QObject(parent)
    , networkManager_(this)
{
}

QString CurrencyConverter::fromCurrency() const
{
    return fromCurrency_;
}

void CurrencyConverter::setFromCurrency(const QString& currency)
{
    const QString normalized = currency.trimmed().toUpper();
    if (!isSupported(normalized) || normalized == fromCurrency_) {
        return;
    }
    fromCurrency_ = normalized;
    loadCachedRate();
    recompute();
    emit stateChanged();
    if (opened_) {
        requestRate();
    }
}

QString CurrencyConverter::toCurrency() const
{
    return toCurrency_;
}

void CurrencyConverter::setToCurrency(const QString& currency)
{
    const QString normalized = currency.trimmed().toUpper();
    if (!isSupported(normalized) || normalized == toCurrency_) {
        return;
    }
    toCurrency_ = normalized;
    loadCachedRate();
    recompute();
    emit stateChanged();
    if (opened_) {
        requestRate();
    }
}

QString CurrencyConverter::amountText() const
{
    return amountText_;
}

void CurrencyConverter::setAmountText(const QString& amount)
{
    if (amount == amountText_) {
        return;
    }
    amountText_ = amount;
    recompute();
    emit stateChanged();
}

QString CurrencyConverter::resultText() const
{
    return resultText_;
}

QString CurrencyConverter::rateText() const
{
    return rateText_;
}

QString CurrencyConverter::statusText() const
{
    return statusText_;
}

QStringList CurrencyConverter::currencyCodes() const
{
    return supportedCurrencies();
}

bool CurrencyConverter::loading() const
{
    return loading_;
}

bool CurrencyConverter::hasRate() const
{
    return hasRate_;
}

QString CurrencyConverter::currencyName(const QString& code) const
{
    const CurrencyInfo* info = findCurrency(code.trimmed().toUpper());
    return info ? QString::fromUtf8(info->name) : code;
}

QString CurrencyConverter::currencySymbol(const QString& code) const
{
    const CurrencyInfo* info = findCurrency(code.trimmed().toUpper());
    return info ? QString::fromUtf8(info->symbol) : QString();
}

void CurrencyConverter::open()
{
    opened_ = true;
    loadCachedRate();
    if (!hasRate_ || rateDate_.isEmpty()
        || QDateTime::currentSecsSinceEpoch() - QDateTime::fromString(rateDate_, Qt::ISODate).toSecsSinceEpoch() > 21600) {
        requestRate();
    }
    emit stateChanged();
}

void CurrencyConverter::refresh()
{
    opened_ = true;
    requestRate();
}

void CurrencyConverter::swapCurrencies()
{
    const QString previousFrom = fromCurrency_;
    fromCurrency_ = toCurrency_;
    toCurrency_ = previousFrom;
    loadCachedRate();
    recompute();
    emit stateChanged();
    if (opened_) {
        requestRate();
    }
}

bool CurrencyConverter::parseDecimal(const QString& input, mpq_class& result)
{
    QString normalized = input.trimmed();
    if (normalized.startsWith(QLatin1Char('+'))) {
        normalized.remove(0, 1);
    }
    if (normalized.isEmpty() || !QRegularExpression(QStringLiteral("^-?(?:\\d+(?:\\.\\d*)?|\\.\\d+)$")).match(normalized).hasMatch()) {
        return false;
    }

    const bool negative = normalized.startsWith(QLatin1Char('-'));
    if (negative) {
        normalized.remove(0, 1);
    }
    const QStringList parts = normalized.split(QLatin1Char('.'));
    const QString integerPart = parts.value(0).isEmpty() ? QStringLiteral("0") : parts.value(0);
    const QString fractionPart = parts.value(1);
    const QByteArray digits = (integerPart + fractionPart).toLatin1();
    mpz_class numerator;
    if (mpz_set_str(numerator.get_mpz_t(), digits.constData(), 10) != 0) {
        return false;
    }

    mpz_class denominator = 1;
    if (!fractionPart.isEmpty()) {
        for (qsizetype i = 0; i < fractionPart.size(); ++i) {
            denominator *= 10;
        }
    }
    result = mpq_class(numerator, denominator);
    if (negative) {
        result = -result;
    }
    return true;
}

QString CurrencyConverter::formatDecimal(const mpq_class& value, int fractionalDigits)
{
    const bool negative = value < 0;
    mpz_class numerator = value.get_num();
    if (negative) {
        numerator = -numerator;
    }
    const mpz_class denominator = value.get_den();
    const mpz_class integerPart = numerator / denominator;
    mpz_class remainder = numerator % denominator;
    QString result = QString::fromLatin1(integerPart.get_str(10).c_str());

    if (remainder != 0 && fractionalDigits > 0) {
        QString fraction;
        for (int i = 0; i < fractionalDigits && remainder != 0; ++i) {
            remainder *= 10;
            const mpz_class digit = remainder / denominator;
            remainder %= denominator;
            fraction += QChar::fromLatin1(static_cast<char>('0' + digit.get_si()));
        }
        if (!fraction.isEmpty()) {
            result += QLatin1Char('.') + fraction;
        }
    }

    result = trimDecimal(result);
    return negative && result != QLatin1String("0") ? QLatin1Char('-') + result : result;
}

QStringList CurrencyConverter::supportedCurrencies()
{
    QStringList result;
    result.reserve(static_cast<qsizetype>(std::size(kCurrencies)));
    for (const CurrencyInfo& currency : kCurrencies) {
        result.append(QString::fromLatin1(currency.code));
    }
    return result;
}

QString CurrencyConverter::cacheKey(const QString& from, const QString& to)
{
    return QStringLiteral("currency/%1/%2").arg(from, to);
}

bool CurrencyConverter::isSupported(const QString& code) const
{
    return findCurrency(code) != nullptr;
}

void CurrencyConverter::loadCachedRate()
{
    QSettings settings(QStringLiteral("Yesko"), QStringLiteral("yesko-win-calc"));
    settings.beginGroup(cacheKey(fromCurrency_, toCurrency_));
    const QString cachedRate = settings.value(QStringLiteral("rate")).toString();
    const QString cachedDate = settings.value(QStringLiteral("date")).toString();
    settings.endGroup();

    mpq_class parsedRate;
    if (!cachedRate.isEmpty() && parseDecimal(cachedRate, parsedRate) && parsedRate > 0) {
        applyRate(cachedRate, cachedDate, true);
    } else {
        hasRate_ = false;
        rate_.clear();
        rateDate_.clear();
        rateText_ = QStringLiteral("—");
        resultText_ = QStringLiteral("—");
    }
}

void CurrencyConverter::saveCachedRate(const QString& date)
{
    QSettings settings(QStringLiteral("Yesko"), QStringLiteral("yesko-win-calc"));
    settings.beginGroup(cacheKey(fromCurrency_, toCurrency_));
    settings.setValue(QStringLiteral("rate"), rate_);
    settings.setValue(QStringLiteral("date"), date);
    settings.setValue(QStringLiteral("fetchedAt"), QDateTime::currentSecsSinceEpoch());
    settings.endGroup();
}

void CurrencyConverter::requestRate()
{
    if (pendingReply_) {
        pendingReply_->abort();
        pendingReply_.clear();
    }

    if (fromCurrency_ == toCurrency_) {
        applyRate(QStringLiteral("1"), QDate::currentDate().toString(Qt::ISODate), false);
        return;
    }

    loading_ = true;
    setStatus(QStringLiteral("Updating rates…"));
    emit stateChanged();

    const QUrl url(QStringLiteral("https://api.frankfurter.dev/v2/rate/%1/%2").arg(fromCurrency_, toCurrency_));
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("yesko-win-calc/0.1"));
    QNetworkReply* requestedReply = networkManager_.get(request);
    pendingReply_ = requestedReply;
    connect(requestedReply, &QNetworkReply::finished, this, [this, requestedReply]() {
        if (pendingReply_ != requestedReply) {
            requestedReply->deleteLater();
            return;
        }
        QNetworkReply* reply = requestedReply;
        pendingReply_.clear();

        const QByteArray payload = reply->readAll();
        const bool requestSucceeded = reply->error() == QNetworkReply::NoError;
        QString errorMessage = reply->errorString();
        reply->deleteLater();

        if (requestSucceeded) {
            const QJsonDocument document = QJsonDocument::fromJson(payload);
            const QJsonObject object = document.object();
            const QJsonValue rateValue = object.value(QStringLiteral("rate"));
            const QString rateString = rateValue.isDouble()
                ? QLocale::c().toString(rateValue.toDouble(), 'f', 12)
                : rateValue.toString();
            const QString date = object.value(QStringLiteral("date")).toString();
            mpq_class parsedRate;
            if (!rateString.isEmpty() && parseDecimal(rateString, parsedRate) && parsedRate > 0) {
                applyRate(rateString, date, false);
                saveCachedRate(date);
                return;
            }
            errorMessage = QStringLiteral("Invalid rate response");
        }

        loading_ = false;
        if (hasRate_) {
            setStatus(QStringLiteral("Offline • cached %1").arg(rateDate_));
        } else {
            setStatus(QStringLiteral("Rate unavailable • %1").arg(errorMessage));
        }
        emit stateChanged();
    });
}

void CurrencyConverter::applyRate(const QString& rate, const QString& date, bool fromCache)
{
    rate_ = rate;
    rateDate_ = date;
    hasRate_ = true;
    loading_ = false;
    if (fromCurrency_ == toCurrency_) {
        setStatus(QStringLiteral("Same currency"));
    } else if (fromCache) {
        setStatus(QStringLiteral("Cached • %1").arg(rateDate_));
    } else {
        setStatus(QStringLiteral("Updated • %1").arg(rateDate_));
    }
    recompute();
    emit stateChanged();
}

void CurrencyConverter::recompute()
{
    mpq_class amount;
    mpq_class rate;
    if (!hasRate_ || !parseDecimal(amountText_, amount) || !parseDecimal(rate_, rate)) {
        resultText_ = QStringLiteral("—");
        rateText_ = QStringLiteral("—");
        return;
    }

    resultText_ = formatDecimal(amount * rate);
    rateText_ = QStringLiteral("1 %1 = %2 %3")
        .arg(fromCurrency_, formatDecimal(rate), toCurrency_);
}

void CurrencyConverter::setStatus(const QString& status)
{
    statusText_ = status;
}
