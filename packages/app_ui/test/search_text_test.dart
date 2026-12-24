import 'package:app_ui/src/search_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (text, expected) in [
    ('EUR · Euro (€)', 'eur euro €'),
    ('Złoty', 'zloty'),
    ('São Tomé', 'sao tome'),
    // The same letters, but with accents that are characters of their own.
    ('Sa\u0303o Tome\u0301', 'sao tome'),
    ('ÜBERZIEHEN', 'uberziehen'),
    ('Straße', 'strasse'),
    ("Pa'anga", 'paanga'),
    ('Paʻanga', 'paanga'),
    ('  a -  b ', 'a b'),
    ('Рубль', 'рубль'),
    ('円', '円'),
    ('...', ''),
  ]) {
    test('"$text" is searched as "$expected"', () {
      expect(searchable(text), expected);
    });
  }

  group('search', () {
    const items = [
      'AUD Australian dollar',
      'EUR Euro €',
      'PLN Polish złoty',
      'USD US dollar',
    ];
    List<String> find(String query) => search(items, query, textOf: searchable);

    test('without words finds everything, in the same order', () {
      expect(find(''), items);
      expect(find(' . '), items);
    });

    test('ignores case, accents and the order of the words', () {
      expect(find('ZLOTY'), ['PLN Polish złoty']);
      expect(find('dollar us'), ['AUD Australian dollar', 'USD US dollar']);
      expect(find('€'), ['EUR Euro €']);
    });

    test('puts the beginnings of words first', () {
      expect(find('us'), ['USD US dollar', 'AUD Australian dollar']);
    });

    test('needs every word', () {
      expect(find('us euro'), isEmpty);
      expect(find('xyz'), isEmpty);
    });
  });
}
