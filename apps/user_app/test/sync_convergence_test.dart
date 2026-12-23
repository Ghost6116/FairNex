import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/core/sync/outbox.dart';
import 'package:user_app/core/sync/sync_runner.dart';

import 'support/fake_sync_server.dart';
import 'support/faulty_network.dart';
import 'support/sync_device.dart';

/// Devices of one person type while the network does its worst. Afterwards everybody must agree, and
/// nothing that somebody typed last may be lost.
void main() {
  // Change it to look for other orders of events. A failure names the round.
  const seed = 20261223;
  const rounds = 150;

  void endUpEqual({
    required int devices,
    required int tabs,
    bool hasBackup = false,
  }) {
    final debugPrintBefore = debugPrint;
    debugPrint = (text, {wrapWidth}) {};
    addTearDown(() => debugPrint = debugPrintBefore);

    for (var round = 0; round < rounds; round++) {
      fakeAsync((time) {
        final random = Random(seed + round);
        final world = _World(time, random, devices, tabs);
        try {
          for (var step = 0; step < 25; step++) {
            if (hasBackup && step == 8) world.backUp();
            if (hasBackup && step == 16) world.restore();
            world
              ..doSomething()
              ..checkWhatWaits();
          }
          world.calmDown();
          // What was saved after the backup is lost on purpose.
          world.check(hasLastTyped: !hasBackup);
        } catch (_) {
          printOnFailure('Round $round:\n${world.story.join('\n')}');
          rethrow;
        } finally {
          world.end();
        }
      });
    }
  }

  test('one device', () => endUpEqual(devices: 1, tabs: 1));
  test('two tabs of one browser', () => endUpEqual(devices: 1, tabs: 2));
  test('two devices', () => endUpEqual(devices: 2, tabs: 1));
  test('three devices with two tabs', () => endUpEqual(devices: 3, tabs: 2));
  test(
    'two devices, and the server goes back to a backup',
    () => endUpEqual(devices: 2, tabs: 2, hasBackup: true),
  );

  test('the network has done its worst', () {
    expect(FaultyNetwork.faults.keys, {
      'request lost',
      'answer lost',
      'request late',
      'request repeated',
      'server trouble',
    });
  });
}

typedef _Values = (Object?, Object?, Object?);

class _World {
  _World(this._time, this._random, int deviceCount, this._tabCount) {
    for (var i = 0; i < deviceCount; i++) {
      final device = _Device(_server, _random);
      _devices.add(device);
      device.openTab();
    }
  }

  static const _person = 'ana';

  final FakeAsync _time;
  final Random _random;
  final int _tabCount;
  final _server = FakeSyncServer();
  final _devices = <_Device>[];
  late void Function() _restore;
  var _typed = 0;

  /// What happened, for the message of a failure.
  final story = <String>[];

  void doSomething() {
    final index = _random.nextInt(_devices.length);
    final device = _devices[index];
    switch (_random.nextInt(10)) {
      case < 4:
        _type(device, index);
      case 4:
        // The system ends the app, perhaps in the middle of a run.
        story.add('device $index restarts');
        device
          ..closeTabs()
          ..openTab();
      case 5 when device.tabs.length < _tabCount:
        story.add('device $index opens a tab');
        device.openTab();
      case 6:
        device.network.isOff = !device.network.isOff;
        story.add('device $index is off: ${device.network.isOff}');
      default:
        final seconds = _random.nextInt(40);
        story.add('$seconds seconds pass');
        _time.elapse(Duration(seconds: seconds));
    }
  }

  /// Every value is new, so an old one is easy to recognise.
  void _type(_Device device, int index) {
    final number = ++_typed;
    final code = '$number'.padLeft(3, '0');
    final profiles = device.device.profiles;
    // Half of the time it is a form with both fields, which also saves the one that stays as it is.
    final shown = _random.nextBool()
        ? _time.finish(device.device.profile()) as _Values?
        : null;
    final (key, value, save) = switch (_random.nextInt(3)) {
      0 => (
        0,
        'Name $code',
        profiles.save(
          displayName: 'Name $code',
          defaultCurrency: shown?.$2 as String?,
        ),
      ),
      1 => (
        1,
        _currency(number),
        profiles.save(
          displayName: shown?.$1 as String?,
          defaultCurrency: _currency(number),
        ),
      ),
      _ when _random.nextInt(4) == 0 => (2, null, profiles.saveLocale(null)),
      _ => (2, 'de-$code', profiles.saveLocale('de-$code')),
    };
    story.add('device $index types $value');
    device.lastTyped[key] = value;
    _time.finish(save);
  }

  static String _currency(int number) => String.fromCharCodes([
    0x41 + number ~/ 676 % 26,
    0x41 + number ~/ 26 % 26,
    0x41 + number % 26,
  ]);

  /// The network works again, and everybody opens the app once more.
  void calmDown() {
    for (final device in _devices) {
      device.network
        ..isOff = false
        ..isHealed = true;
    }
    // Until the last request from before has arrived.
    _time.elapse(const Duration(minutes: 10));
    for (var i = 0; i < 2; i++) {
      for (final device in _devices) {
        _time.finish(device.tabs.last.syncNow());
      }
    }
  }

  void backUp() {
    story.add('the server makes a backup');
    _restore = _server.backup();
  }

  void restore() {
    story.add('the server goes back to the backup');
    _restore();
  }

  /// What a person has typed stays on the screen until the server has it.
  void checkWhatWaits() {
    for (final device in _devices) {
      final change = _time.finish(device.device.change());
      if (change == null) continue;
      final (name, currency, locale) =
          _time.finish(device.device.profile())! as _Values;
      final shown = {
        'display_name': name,
        'default_currency': currency,
        'locale': locale,
      };
      final waiting = change.fields;
      expect({for (final key in waiting.keys) key: shown[key]}, waiting);
    }
  }

  void check({required bool hasLastTyped}) {
    final saved = savedProfile(_server, _person);
    story.add('the server has $saved');
    for (final device in _devices) {
      expect(_time.finish(device.device.change()), isNull);
      expect(_time.finish(device.device.profile()), saved);
      expect(device.tabs.last.status.waiting, 0);
    }

    if (!hasLastTyped) return;
    final (name, currency, locale) = saved! as _Values;
    for (final (key, value) in [name, currency, locale].indexed) {
      final lastTyped = {
        for (final device in _devices)
          if (device.lastTyped.containsKey(key)) device.lastTyped[key],
      };
      expect(value, lastTyped.isEmpty ? isNull : isIn(lastTyped));
    }
  }

  void end() {
    for (final device in _devices) {
      device.closeTabs();
    }
    _time.flushMicrotasks();
  }
}

class _Device {
  _Device(FakeSyncServer server, this._random)
    : device = SyncDevice(server, _World._person);

  final Random _random;
  final SyncDevice device;
  late final network = FaultyNetwork(device.connection, _random);
  final tabs = <SyncRunner>[];

  /// The last value that was typed here, by the place of the field in the profile.
  final lastTyped = <int, String?>{};

  void openTab() => tabs.add(
    SyncRunner(
      database: device.database,
      api: network,
      ownerId: device.userId,
      random: _random,
    ),
  );

  void closeTabs() {
    for (final tab in tabs) {
      tab.dispose();
    }
    tabs.clear();
  }
}
