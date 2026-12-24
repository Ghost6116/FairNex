import 'dart:async';
import 'dart:collection';

import 'package:app_ui/app_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:user_app/core/config/app_version.dart';
import 'package:user_app/core/l10n/generated/app_localizations.dart';
import 'package:user_app/core/log/app_log.dart';

/// The licences of all free software in the app: a list of the packages, and the texts of each one.
///
/// Flutter has a page for that too, but it looks unfinished in wide windows, and large text does not fit.
class LicencesScreen extends StatefulWidget {
  const LicencesScreen({super.key});

  @override
  State<LicencesScreen> createState() => _LicencesScreenState();
}

/// The licences of each package, by its name.
typedef _Packages = Map<String, List<LicenseEntry>>;

class _LicencesScreenState extends State<LicencesScreen> {
  late Future<_Packages> _packages = _load();

  static Future<_Packages> _load() async {
    final packages = SplayTreeMap<String, List<LicenseEntry>>((a, b) {
      final order = a.toLowerCase().compareTo(b.toLowerCase());
      return order == 0 ? a.compareTo(b) : order;
    });
    try {
      await for (final licence in LicenseRegistry.licenses) {
        for (final package in licence.packages) {
          (packages[package] ??= []).add(licence);
        }
      }
    } catch (error, stackTrace) {
      logProblem(
        'The licences could not be loaded',
        code: '${error.runtimeType}',
        stackTrace: stackTrace,
      );
      rethrow;
    }
    return packages;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.licences)),
      body: FutureBuilder(
        future: _packages,
        builder: (context, loading) => switch (loading) {
          AsyncSnapshot(connectionState: ConnectionState.waiting) => _Message(
            above: const ExcludeSemantics(child: CircularProgressIndicator()),
            text: l10n.licencesLoading,
          ),
          AsyncSnapshot(:final data?) => _PackageList(data),
          _ => _Message(
            text: l10n.licencesFailed,
            below: FilledButton(
              onPressed: () => setState(() {
                _packages = _load();
              }),
              child: Text(l10n.tryAgain, textAlign: TextAlign.center),
            ),
          ),
        },
      ),
    );
  }
}

/// Shown while there is no list.
class _Message extends StatelessWidget {
  const _Message({required this.text, this.above, this.below});

  final Widget? above;
  final String text;
  final Widget? below;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.formPaddingMobile),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: FormFrame.maxWidth),
        child: Column(
          spacing: AppSpacing.listGap,
          children: [
            ?above,
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(text, textAlign: TextAlign.center),
            ),
            ?below,
          ],
        ),
      ),
    ),
  );
}

class _PackageList extends StatelessWidget {
  const _PackageList(this.packages);

  final _Packages packages;

  /// The same as on the Account page: in longer rows, name and arrow are too far apart.
  static const double _width = 640;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final names = packages.keys.toList();
    final padding = MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded
        ? AppSpacing.contentPaddingWeb
        : AppSpacing.screenPaddingMobile;

    return LayoutBuilder(
      builder: (context, constraints) => CustomScrollView(
        slivers: [
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(
                padding,
                AppSpacing.listGap,
                // The whole window scrolls, not only the column.
                (constraints.maxWidth - padding - _width).clamp(
                  padding,
                  double.infinity,
                ),
                padding,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppSpacing.listGap,
                      ),
                      child: Text(
                        AppLocalizations.of(context).appInfo(appVersion),
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ),
                  ),
                  // Like a SettingsCard, but it builds only the rows that somebody sees.
                  DecoratedSliver(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      border: Border.all(color: colors.borderSubtle),
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    sliver: SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      sliver: SliverList.builder(
                        itemCount: names.length,
                        itemBuilder: (context, index) {
                          final name = names[index];

                          return SettingsTile(
                            label: name,
                            onTap: () => unawaited(
                              _showTexts(context, name, packages[name]!),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showTexts(
  BuildContext context,
  String package,
  List<LicenseEntry> licences,
) {
  final paragraphs = [
    for (final (index, licence) in licences.indexed) ...[
      // A line between two licences.
      if (index > 0) null,
      ...licence.paragraphs,
    ],
  ];

  return showPageOrDialog(
    context,
    builder: (context) => PageOrDialogFrame.list(
      title: package,
      // So that the keyboard can scroll it. Nothing in it can have the focus.
      controller: PrimaryScrollController.of(context),
      slivers: [
        const SliverPadding(padding: EdgeInsets.only(top: 8)),
        SliverList.builder(
          itemCount: paragraphs.length,
          itemBuilder: (context, index) => switch (paragraphs[index]) {
            null => const Divider(height: 32),
            LicenseParagraph(:final text, :final indent) => Padding(
              padding: EdgeInsetsDirectional.only(
                start: indent > 0 ? indent * 16 : 0,
                bottom: 12,
              ),
              child: Text(
                text,
                textAlign: indent == LicenseParagraph.centeredIndent
                    ? TextAlign.center
                    : null,
              ),
            ),
          },
        ),
      ],
    ),
  );
}
