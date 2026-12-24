import 'dart:math' as math;

import 'package:app_ui/src/app_icons.dart';
import 'package:app_ui/src/labeled_field.dart';
import 'package:app_ui/src/page_or_dialog.dart';
import 'package:app_ui/src/row_button.dart';
import 'package:app_ui/src/search_text.dart';
import 'package:app_ui/src/tokens/app_colors.dart';
import 'package:app_ui/src/tokens/app_layout.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// One row of [showPicker].
@immutable
class PickerOption<T> {
  /// Creates a row.
  const PickerOption({
    required this.value,
    required this.label,
    this.detail,
    this.searchTerms = const [],
  });

  /// What the row stands for.
  final T value;

  /// The text of the row.
  final String label;

  /// A second, quieter text below the [label].
  final String? detail;

  /// More words that the search finds the row by. [label] and [detail] are always searched.
  final List<String> searchTerms;
}

/// The words of the search field of [showPicker].
@immutable
class PickerSearch {
  /// Creates the words.
  const PickerSearch({required this.label, required this.nothingFound});

  /// Name of the field.
  final String label;

  /// Shown when no row fits.
  final String nothingFound;
}

/// Lets the person choose one of [options]: on a page of its own on phones, in a dialog where the window is
/// large enough.
///
/// Returns the chosen option, or null when the person closes the list. Without [search] there is no search
/// field. The search ignores case and accents. A list with a search is long, so the [selected] row is at its
/// top: otherwise nobody would see which one it is.
Future<PickerOption<T>?> showPicker<T>(
  BuildContext context, {
  required String title,
  required List<PickerOption<T>> options,
  required T? selected,
  PickerSearch? search,
}) => showPageOrDialog(
  context,
  builder: (context) => _Picker(
    title: title,
    options: options,
    selected: selected,
    searchWords: search,
  ),
);

class _Picker<T> extends StatefulWidget {
  const _Picker({
    required this.title,
    required this.options,
    required this.selected,
    required this.searchWords,
  });

  final String title;
  final List<PickerOption<T>> options;
  final T? selected;
  final PickerSearch? searchWords;

  @override
  State<_Picker<T>> createState() => _PickerState();
}

class _PickerState<T> extends State<_Picker<T>> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _searchKey = GlobalKey();
  late final List<PickerOption<T>> _options = widget.searchWords == null
      ? widget.options
      : [
          for (final isAtTop in [true, false])
            ...widget.options.where((row) => _isSelected(row) == isAtTop),
        ];
  late final Map<PickerOption<T>, String> _texts = {
    for (final option in widget.options)
      option: searchable(
        [option.label, ?option.detail, ...option.searchTerms].join(' '),
      ),
  };

  bool _isSelected(PickerOption<T> option) => option.value == widget.selected;

  /// The best matches are right below the search field. In a low window, the title above it makes room.
  void _showBestMatches() {
    final field = _searchKey.currentContext!.findRenderObject()!;
    final top = RenderAbstractViewport.of(field)
        .getOffsetToReveal(field, 0)
        .offset;
    _scroll.jumpTo(math.min(top, _scroll.position.maxScrollExtent));
    setState(() {});
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.searchWords;
    final found = search(
      _options,
      _query.text,
      textOf: (option) => _texts[option]!,
    );

    return PageOrDialogFrame.list(
      title: widget.title,
      controller: _scroll,
      slivers: [
        if (words != null)
          // Comes back as soon as somebody scrolls up a little.
          SliverFloatingHeader(
            child: ColoredBox(
              key: _searchKey,
              color: PageOrDialogFrame.backgroundOf(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: LabeledField(
                  label: words.label,
                  controller: _query,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  prefix: const Icon(AppIcons.search),
                  suffix: _query.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _query.clear();
                            _showBestMatches();
                          },
                          tooltip: MaterialLocalizations.of(context)
                              .clearButtonTooltip,
                          icon: const Icon(AppIcons.close),
                        ),
                  onChanged: (_) => _showBestMatches(),
                ),
              ),
            ),
          ),
        if (found.isEmpty && words != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sectionGap),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  words.nothingFound,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: AppColors.of(context).textSecondary),
                ),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: found.length,
          itemBuilder: (context, index) =>
              _Row(found[index], isSelected: _isSelected(found[index])),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.option, {required this.isSelected});

  final PickerOption<Object?> option;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;

    return MergeSemantics(
      child: Semantics(
        selected: isSelected,
        child: TextButton(
          onPressed: () => Navigator.pop(context, option),
          style: rowButtonStyle(
            context,
            minHeight: AppSizes.settingsRow,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            background: isSelected ? colors.primaryContainer : null,
          ),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: isSelected
                          ? text.titleSmall?.copyWith(color: colors.onContainer)
                          : null,
                    ),
                    if (option.detail case final detail?)
                      Text(
                        detail,
                        style: text.bodySmall?.copyWith(
                          color: isSelected
                              ? colors.onContainer
                              : colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSelected) Icon(AppIcons.check, color: colors.onContainer),
            ],
          ),
        ),
      ),
    );
  }
}
