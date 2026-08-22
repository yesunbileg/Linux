#pragma once

#include <QNetworkAccessManager>
#include <QPointer>
#include <QStringList>

#include <gmpxx.h>

class QNetworkReply;

class CurrencyConverter final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString fromCurrency READ fromCurrency WRITE setFromCurrency NOTIFY stateChanged)
    Q_PROPERTY(QString toCurrency READ toCurrency WRITE setToCurrency NOTIFY stateChanged)
    Q_PROPERTY(QString amountText READ amountText WRITE setAmountText NOTIFY stateChanged)
    Q_PROPERTY(QString resultText READ resultText NOTIFY stateChanged)
    Q_PROPERTY(QString rateText READ rateText NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(QStringList currencyCodes READ currencyCodes CONSTANT)
    Q_PROPERTY(bool loading READ loading NOTIFY stateChanged)
    Q_PROPERTY(bool hasRate READ hasRate NOTIFY stateChanged)

public:
    explicit CurrencyConverter(QObject* parent = nullptr);

    QString fromCurrency() const;
    void setFromCurrency(const QString& currency);
    QString toCurrency() const;
    void setToCurrency(const QString& currency);
    QString amountText() const;
    void setAmountText(const QString& amount);
    QString resultText() const;
    QString rateText() const;
    QString statusText() const;
    QStringList currencyCodes() const;
    bool loading() const;
    bool hasRate() const;

    Q_INVOKABLE QString currencyName(const QString& code) const;
    Q_INVOKABLE QString currencySymbol(const QString& code) const;
    Q_INVOKABLE void open();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void swapCurrencies();

signals:
    void stateChanged();

private:
    static bool parseDecimal(const QString& input, mpq_class& result);
    static QString formatDecimal(const mpq_class& value, int fractionalDigits = 10);
    static QStringList supportedCurrencies();
    static QString cacheKey(const QString& from, const QString& to);

    bool isSupported(const QString& code) const;
    void loadCachedRate();
    void saveCachedRate(const QString& date);
    void requestRate();
    void applyRate(const QString& rate, const QString& date, bool fromCache);
    void recompute();
    void setStatus(const QString& status);

    QNetworkAccessManager networkManager_;
    QPointer<QNetworkReply> pendingReply_;

    QString fromCurrency_ = QStringLiteral("MNT");
    QString toCurrency_ = QStringLiteral("USD");
    QString amountText_;
    QString rate_;
    QString rateDate_;
    QString resultText_ = QStringLiteral("—");
    QString rateText_ = QStringLiteral("—");
    QString statusText_ = QStringLiteral("Open converter to load rates");
    bool loading_ = false;
    bool hasRate_ = false;
    bool opened_ = false;
};
