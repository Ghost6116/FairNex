import 'package:app_ui/app_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/l10n/app_language.dart';
import 'package:user_app/core/l10n/currencies.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/log/app_log.dart';
import 'package:user_app/features/account/data/profile_repository.dart';
import 'package:user_app/features/account/domain/profile.dart';
import 'package:user_app/features/account/presentation/choices.dart';
import 'package:user_app/features/auth/domain/auth_providers.dart';

/// What a page needs to show the form.
typedef ProfileFormParts = ({
  /// The avatar with the initials of the typed name.
  Widget Function(double size) avatar,

  /// Name, email address, currency and language, in this order. The address is missing when it is not known.
  List<Widget> fields,

  /// Says that saving has failed.
  Widget? problem,

  /// Checks and saves the form.
  VoidCallback save,
  bool isSaving,
});

/// The form for the own profile, without a page around it. It works offline.
///
/// The language counts as soon as it is chosen, everything else with [ProfileFormParts.save].
class ProfileForm extends ConsumerStatefulWidget {
  const ProfileForm({
    required this.frame,
    this.onSaved,
    this.savesWithEnter = false,
    super.key,
  });

  /// Builds the page around the form.
  final Widget Function(BuildContext context, ProfileFormParts form) frame;

  /// Called when everything is saved, if the page is still open.
  final VoidCallback? onSaved;

  /// Whether Enter in the name saves the form. Otherwise it leads to the next field, so that nobody misses
  /// what else there is to choose.
  final bool savesWithEnter;

  @override
  ConsumerState<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<ProfileForm> {
  late final _name = TextEditingController(
    text: ref.read(currentProfileProvider)?.displayName,
  );
  final _nameFocus = FocusNode();

  /// Keeps the focus when a wider or narrower window moves the field.
  final _nameField = GlobalKey();

  /// What was chosen in this form.
  String? _chosenCurrency;

  NameProblem? _nameProblem;
  var _nameProblems = 0;
  var _isCurrencyMissing = false;
  var _currencyProblems = 0;
  var _isSaving = false;
  var _hasFailed = false;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  String? get _currency =>
      _chosenCurrency ??
      ref.read(currentProfileProvider)?.defaultCurrency ??
      ref.read(deviceCurrencyProvider);

  /// Another device has changed the name. As long as nobody has typed here, the form follows. Otherwise saving
  /// it would bring back the old name.
  void _onProfile(Profile? before, Profile? after) {
    final name = after?.displayName;
    if (name != null && _name.text == (before?.displayName ?? '')) {
      _name.text = name;
    }
  }

  Future<void> _chooseCurrency() async {
    // Otherwise the keyboard comes back after the choice.
    _nameFocus.unfocus();
    final currency = await chooseCurrency(context, ref, selected: _currency);
    if (currency != null && mounted) {
      setState(() => _chosenCurrency = currency);
    }
  }

  Future<void> _chooseLanguage() {
    _nameFocus.unfocus();
    return chooseLanguage(context, ref);
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final nameProblem = nameProblemOf(_name.text);
    final currency = _currency;
    setState(() {
      _nameProblem = nameProblem;
      _isCurrencyMissing = currency == null;
      _hasFailed = false;
      // Only the first field that is wrong takes the focus, and it does so by itself.
      if (nameProblem != null) {
        _nameProblems++;
      } else if (currency == null) {
        _currencyProblems++;
      } else {
        _isSaving = true;
      }
    });
    if (!_isSaving) return;

    final isNew = ref.read(profileSetupProvider) == ProfileSetup.missing;
    final isSaved = await saveProfile(
      ref.read(profileRepositoryProvider),
      displayName: _name.text,
      defaultCurrency: currency,
      // It may have been chosen on the welcome page, when there was no profile yet. Every later choice
      // reaches the profile by itself.
      locale: isNew ? ref.read(appLanguageProvider)?.languageCode : null,
    );
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _hasFailed = !isSaved;
    });
    if (isSaved && (ModalRoute.isCurrentOf(context) ?? false)) {
      widget.onSaved?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen<Profile?>(currentProfileProvider, _onProfile);
    final id = ref.watch(currentProfileProvider)?.id ?? '';
    ref.watch(deviceCurrencyProvider);
    final email = ref.watch(currentEmailProvider);
    final currency = _currency;

    return widget.frame(context, (
      avatar: (size) => ListenableBuilder(
        listenable: _name,
        builder: (context, _) =>
            PersonAvatar(id: id, name: _name.text, size: size),
      ),
      fields: [
        LabeledField(
          key: _nameField,
          label: l10n.nameLabel,
          errorText: switch (_nameProblem) {
            NameProblem.empty => l10n.nameEmpty,
            NameProblem.tooLong => l10n.nameTooLong(Profile.maxNameLength),
            null => null,
          },
          errorCount: _nameProblems,
          controller: _name,
          focusNode: _nameFocus,
          keyboardType: TextInputType.name,
          textInputAction: widget.savesWithEnter
              ? TextInputAction.done
              : TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          autocorrect: false,
          onChanged: (_) {
            if (_nameProblem != null) setState(() => _nameProblem = null);
          },
          onSubmitted: widget.savesWithEnter ? (_) => _save() : null,
        ),
        if (email != null)
          ReadOnlyField(
            label: l10n.emailLabel,
            value: email,
            helperText: l10n.emailHelp,
          ),
        SelectField(
          label: l10n.defaultCurrency,
          value: currency == null ? null : currencyLabel(l10n, currency),
          hintText: l10n.chooseCurrency,
          errorText: _isCurrencyMissing && currency == null
              ? l10n.currencyMissing
              : null,
          errorCount: _currencyProblems,
          onPressed: _chooseCurrency,
        ),
        SelectField(
          label: l10n.language,
          value: languageLabel(l10n, ref.watch(appLanguageProvider)),
          onPressed: _chooseLanguage,
        ),
      ],
      problem: _hasFailed
          ? Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                l10n.saveFailed,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.of(context).negative),
              ),
            )
          : null,
      save: _save,
      isSaving: _isSaving,
    ));
  }
}

/// Saves what is not null on this device. Returns whether that worked.
Future<bool> saveProfile(
  ProfileRepository? profiles, {
  String? displayName,
  String? defaultCurrency,
  String? locale,
}) async {
  try {
    await profiles!.save(
      displayName: displayName,
      defaultCurrency: defaultCurrency,
      locale: locale,
    );
    return true;
  } catch (error, stackTrace) {
    logProblem(
      'The profile could not be saved',
      code: '${error.runtimeType}',
      stackTrace: stackTrace,
    );
    return false;
  }
}
