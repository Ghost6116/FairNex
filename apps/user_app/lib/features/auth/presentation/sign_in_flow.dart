import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';
import 'package:user_app/features/auth/domain/lost_sign_in.dart';
import 'package:user_app/features/auth/domain/sign_in_code.dart';
import 'package:user_app/features/auth/domain/sign_in_failure.dart';

part 'sign_in_flow.g.dart';

/// Where the last code went, and when the next one may follow.
@immutable
class SentCode {
  const SentCode({this.address, this.secondsToWait = 0});

  /// The email address, or null as long as no code was sent.
  final String? address;

  /// Seconds until the server sends another code to [address].
  final int secondsToWait;
}

/// What the steps of the sign-in share.
///
/// It lives only in the memory and only while a sign-in page is open. The email address must not get
/// into an address of the app, a log or a storage.
@riverpod
class SignInFlow extends _$SignInFlow {
  /// What stands in the field for the email address. It outlives the page, so a narrower window does not
  /// lose it.
  String typedEmail = '';

  /// One running countdown for each address that has to wait for its next mail.
  final _countdowns = <String, Timer>{};

  /// Number of the newest request. A late answer to an older one must not bring its address back.
  var _request = 0;

  @override
  SentCode build() {
    ref.onDispose(() {
      for (final countdown in _countdowns.values) {
        countdown.cancel();
      }
    });
    return const SentCode();
  }

  /// Sends a code to [email], or throws a [SignInFailure].
  Future<void> sendCode(String email) async {
    final address = _addressIn(email);
    final request = ++_request;
    // The server would refuse a second mail so soon, and the code from the first one is still good.
    if (!_countdowns.containsKey(address)) {
      await ref.read(authRepositoryProvider).requestCode(address);
      if (!ref.mounted) return;
      _startCountdown(address);
    }
    if (request == _request) _show(address);
  }

  /// Goes on with a code that [email] got earlier, for example before the app started again.
  ///
  /// For a person whom the server has just refused another mail, so the wait starts now.
  void useEarlierCode(String email) {
    final address = _addressIn(email);
    _request++;
    _startCountdown(address);
    _show(address);
  }

  /// Signs in with the [code] from the mail, or throws a [SignInFailure].
  Future<void> confirmCode(String code) async {
    await ref
        .read(authRepositoryProvider)
        .confirmCode(email: state.address!, code: code);
    if (ref.mounted) ref.read(lostSignInProvider.notifier).renewed();
  }

  /// Only what is wrong for sure. The server decides about the rest.
  static final _pattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// The address as the server keeps it: in lower case.
  static String _addressIn(String email) {
    final address = email.trim().toLowerCase();
    if (_pattern.hasMatch(address)) return address;
    throw const SignInFailure(SignInProblem.invalidEmail);
  }

  void _startCountdown(String address) {
    _countdowns[address]?.cancel();
    _countdowns[address] = Timer.periodic(const Duration(seconds: 1), (timer) {
      // A phone skips ticks while another app is open, but `tick` counts them all the same.
      if (timer.tick >= SignInCode.waitForNext.inSeconds) {
        _countdowns.remove(address)!.cancel();
      }
      if (address == state.address) _show(address);
    });
  }

  void _show(String address) {
    final countdown = _countdowns[address];
    state = SentCode(
      address: address,
      secondsToWait: countdown == null
          ? 0
          : SignInCode.waitForNext.inSeconds - countdown.tick,
    );
  }
}
