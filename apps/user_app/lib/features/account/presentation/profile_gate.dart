import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/account/presentation/profile_waiting_screen.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

/// Shows [child] as soon as the app knows the profile of the person, and a waiting page until then. The
/// address stays the same.
///
/// Every page for people who are signed in belongs into one, or into the tabs, which have one. So nothing
/// that somebody has typed or opened is left when another person uses the device.
class ProfileGate extends ConsumerStatefulWidget {
  const ProfileGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends ConsumerState<ProfileGate> {
  /// Whose pages these are.
  late String? _userId = _readUserId();

  String? _readUserId() => ref.read(currentAccountProvider).userId;

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(
      currentAccountProvider.select((account) => account.userId),
    );
    final isKnown = ref.watch(profileSetupProvider) != ProfileSetup.unknown;
    if (userId != _userId) {
      // In a browser, another tab can change the person between two frames of this one. One frame without
      // the pages, and they start again from nothing. A new key would not do that for the tabs: go_router
      // moves them to their new place with everything in them.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _userId = _readUserId());
      });
      return const ProfileWaitingScreen();
    }
    return isKnown ? widget.child : const ProfileWaitingScreen();
  }
}
