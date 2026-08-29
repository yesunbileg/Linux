# Currency converter audit

The memory-row chevron is now a real Money Converter entry point. It opens a
dedicated in-window converter view rather than a placeholder memory menu.

## Reference projects and data source

- [Microsoft Calculator](https://github.com/microsoft/calculator) has a
  converter surface and currency conversion feature, but its retail currency
  data is retrieved from Bing and is not licensed for redistribution. The
  Linux port therefore reproduces the interaction pattern without copying
  that data source.
- [Qalculate/libqalculate](https://github.com/Qalculate/libqalculate) was
  reviewed for its daily currency-rate and arbitrary-precision approach. Its
  library is intentionally not added as a dependency: this project already
  has GMP/MPFR and needs to remain a small standalone Qt executable.
- [Frankfurter](https://frankfurter.dev/) is the runtime provider. Its public
  v2 API requires no API key and exposes rates, currency metadata, and a date
  for each rate. The current API includes MNT (Mongolian Tögrög) and common
  currencies used by this app.

## Implemented behavior

- Default pair: `MNT → USD`, amount `100000`.
- Currency picker with search over common currencies.
- Swap currencies.
- Live recalculation after the amount changes.
- Explicit refresh button.
- Rates fetched only when the converter is opened; calculator startup does not
  perform network I/O.
- Six-hour cache in the application's `QSettings` store.
- Stale cached values remain usable when the network is unavailable and are
  labeled `Offline • cached ...`.
- Amount × rate uses GMP rational arithmetic rather than a JavaScript
  floating-point expression.
- The API response date and current rate are shown in the view.

## Deliberate boundaries

- This is a reference-rate utility, not a trading or settlement quote.
- The first version ships a curated currency list; provider metadata can be
  expanded later without changing the converter view contract.
- The converter is calibration-ready but has not yet been compared against a
  Windows Calculator converter screenshot.
