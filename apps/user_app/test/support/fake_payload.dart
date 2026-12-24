import 'package:user_app/core/sync/sync_api.dart';
import 'package:user_app/core/sync/sync_failure.dart';

/// Reads the values of a request with the strictness of the real server (docs/SYNC_CONTRACT.md, section 1).
/// Every method fails with `invalid_payload` when the value is missing or has another form.
class FakePayload {
  const FakePayload(this._values);

  final Json _values;

  static final invalid = SyncFailure.ofServer('PT422', 'invalid_payload');

  static const _maxAmount = 1000000000000;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final _randomId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static final _notInLine = RegExp(
    r'^\s|\s$|[\x00-\x1F\x7F-\x9F\u2028-\u202E\u2066-\u2069]',
  );
  static final _day = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');
  static final _locale = RegExp(r'^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$');
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+$');

  /// Not taken from expense_core: this side has to notice when the app knows other ones.
  static final _currencies = {
    ...'AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BHD BIF BMD BND BOB BRL BSD BTN BWP BYN BZD '
            'CAD CDF CHF CLP CNY COP CRC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL '
            'GHS GIP GMD GNF GTQ GYD HKD HNL HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR '
            'KMF KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR '
            'MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PYG QAR RON RSD RUB '
            'RWF SAR SBD SCR SDG SEK SGD SHP SLE SOS SRD SSP STN SVC SYP SZL THB TJS TMT TND TOP TRY '
            'TTD TWD TZS UAH UGX USD UYU UZS VED VES VND VUV WST XAF XCD XCG XOF XPF YER ZAR ZMW ZWG'
        .split(' '),
  };

  static bool isUuid(Object? value) => value is String && _uuid.hasMatch(value);

  bool has(String key) => _values.containsKey(key);

  Object? operator [](String key) => _values[key];

  /// Allows only these [keys].
  void allowOnly(Set<String> keys) =>
      _expect(_values.keys.every(keys.contains));

  String uuid(String key) => _text(key, _uuid.hasMatch);

  /// The path of a picture in the folder of [userId].
  String picture(String key, String userId) => _text(key, (path) {
    final [folder, ...names] = path.split('/');
    return folder == userId &&
        names.length == 1 &&
        names.single.endsWith('.jpg') &&
        _randomId.hasMatch(names.single.replaceFirst(RegExp(r'\.jpg$'), ''));
  });

  /// An id that a device has made up.
  String randomId(String key) => _text(key, _randomId.hasMatch);

  String code(String key) => _text(key, _currencies.contains);

  String oneOf(String key, Set<String> allowed) => _text(key, allowed.contains);

  String day(String key) => _text(key, (text) {
    if (!_day.hasMatch(text)) return false;
    final day = DateTime.tryParse('${text}T00:00:00Z');
    // Dart turns the 30th of February into a day in March.
    return day != null &&
        day.toIso8601String().startsWith(text) &&
        day.year >= 1900 &&
        day.year <= 2199;
  });

  String locale(String key) =>
      _text(key, (text) => text.length <= 35 && _locale.hasMatch(text));

  /// An address in the form in which it is stored.
  String email(String key) {
    final email = _withoutSpaces(_text(key)).toLowerCase();
    _expect(email.runes.length <= 254 && _email.hasMatch(email));
    return email;
  }

  /// A text of 1 to [longest] characters for one line.
  String line(String key, int longest) {
    final line = _withoutSpaces(_text(key));
    final length = line.runes.length;
    _expect(length >= 1 && length <= longest && !_notInLine.hasMatch(line));
    return line;
  }

  bool flag(String key) {
    final value = _values[key];
    return value is bool ? value : throw invalid;
  }

  /// Whole minor units.
  int amount(String key, {int min = 1, int max = _maxAmount}) {
    final value = _values[key];
    return value is int && value >= min && value <= max ? value : throw invalid;
  }

  /// A number that may also be null, but has to be there.
  int? amountOrNull(String key, {required int min, required int max}) {
    _expect(has(key));
    return _values[key] == null ? null : amount(key, min: min, max: max);
  }

  /// A list of [min] to 100 objects.
  List<FakePayload> objects(String key, {int min = 1}) => [
    for (final value in _list(key, min: min))
      if (value is Json) FakePayload(value) else throw invalid,
  ];

  /// A list of 1 to 100 different ids.
  Set<String> uuids(String key) {
    final values = _list(key, min: 1);
    _expect(values.every(isUuid));
    final ids = values.cast<String>().toSet();
    _expect(ids.length == values.length);
    return ids;
  }

  List<Object?> _list(String key, {required int min}) {
    final value = _values[key];
    if (value is! List<Object?>) throw invalid;
    _expect(value.length >= min && value.length <= 100);
    return value;
  }

  String _text(String key, [bool Function(String text)? isRight]) {
    final value = _values[key];
    if (value is! String) throw invalid;
    _expect(isRight?.call(value) ?? true);
    return value;
  }

  static String _withoutSpaces(String text) =>
      text.replaceAll(RegExp('^ +| +\$'), '');

  static void _expect(bool isRight) {
    if (!isRight) throw invalid;
  }
}
