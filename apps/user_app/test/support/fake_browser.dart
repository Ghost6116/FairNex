import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The history of a browser tab: what the app writes into it, and the back button.
class FakeBrowser {
  /// A tab in which the person has opened [url]. Create it before the app starts.
  FakeBrowser(this._tester, String url) : _entries = [(url, null)] {
    _tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      _onCall,
    );
  }

  final WidgetTester _tester;
  final List<(String url, Object? state)> _entries;
  var _index = 0;

  /// Every address that was ever in the address bar.
  final seen = <String>[];

  /// Whether the back button has led to the page before the app.
  bool hasLeft = false;

  /// The addresses that the back button leads to, and the open one.
  List<String> get history => [
    for (final (url, _) in _entries.take(_index + 1)) url,
  ];

  /// Presses the back button. With [settles], it waits until nothing moves any more.
  Future<void> back({bool settles = true}) async {
    if (_index == 0) {
      hasLeft = true;
      return;
    }
    final (url, state) = _entries[--_index];
    await _tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': url, 'state': state}),
      ),
      (_) {},
    );
    if (settles) await _tester.pumpAndSettle();
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method != 'routeInformationUpdated') return null;
    final arguments = call.arguments as Map<Object?, Object?>;
    final entry = ('${arguments['uri']}', arguments['state']);
    seen.add(entry.$1);
    if (arguments['replace']! as bool) {
      _entries[_index] = entry;
    } else {
      _entries
        ..removeRange(++_index, _entries.length)
        ..add(entry);
    }
    return null;
  }
}
