import 'dart:async';

import 'package:flutter/material.dart';

import '../design/inspector_style.dart';
import '../explorer/json_controller.dart';
import 'bar_parts.dart';
import 'copy_action.dart';
import 'row_selection.dart';

/// Floats over the bottom of a page: actions for the selected rows, or search.
class FloatingBar extends StatefulWidget {
  const FloatingBar({
    required this.selections,
    this.json,
    this.idleAction,
    super.key,
  });

  final List<RowSelection> selections;
  final JsonController? json;

  /// Shown while nothing is selected and there is no [json].
  final RowAction? idleAction;

  @override
  State<FloatingBar> createState() => FloatingBarState();
}

class FloatingBarState extends State<FloatingBar> {
  String? _message;
  Timer? _messageTimer;

  @override
  void initState() {
    super.initState();
    _listen(widget);
  }

  @override
  void didUpdateWidget(FloatingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final selection in oldWidget.selections) {
      selection.removeListener(_onSelectionChanged);
    }
    _listen(widget);
  }

  void _listen(FloatingBar widget) {
    for (final selection in widget.selections) {
      selection.addListener(_onSelectionChanged);
    }
  }

  /// A new selection matters more than the confirmation of the last copy.
  void _onSelectionChanged() {
    if (_message == null) return;
    if (widget.selections.every((selection) => selection.isEmpty)) return;
    _messageTimer?.cancel();
    setState(() => _message = null);
  }

  @override
  void dispose() {
    for (final selection in widget.selections) {
      selection.removeListener(_onSelectionChanged);
    }
    _messageTimer?.cancel();
    super.dispose();
  }

  Future<void> copy(
    String text,
    String confirmation, {
    bool clear = true,
  }) async {
    final copied = await writeClipboard(text);
    if (!mounted) return;
    if (copied && clear) {
      for (final selection in widget.selections) {
        selection.clear();
      }
    }
    _messageTimer?.cancel();
    setState(() => _message = copied ? confirmation : 'Clipboard unavailable');
    _messageTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _message = null);
    });
  }

  void _run(RowAction action) {
    if (action.text case final text?) {
      unawaited(copy(text(), action.label.replaceFirst('Copy', 'Copied')));
    } else {
      action.run!(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([...widget.selections, widget.json]),
    builder: (context, _) {
      final selection = widget.selections
          .where((selection) => !selection.isEmpty)
          .firstOrNull;
      final editing = widget.selections
          .where((selection) => selection.edit != null)
          .firstOrNull;
      final json = widget.json;
      final Widget child;
      if (_message case final message?) {
        child = _Message(message, key: const ValueKey('message'));
      } else if (editing case RowSelection(:final edit?)) {
        child = _EditBar(editing, edit, key: const ValueKey('edit'));
      } else if (selection != null) {
        child = _SelectionBar(
          key: const ValueKey('selection'),
          selection: selection,
          onRun: _run,
        );
      } else if (json == null) {
        child = switch (widget.idleAction) {
          final action? => _IdleActions(
            [action],
            onRun: _run,
            key: const ValueKey('action'),
          ),
          null => const SizedBox.shrink(),
        };
      } else if (json.isSearching) {
        child = _SearchBar(json, key: const ValueKey('search'));
      } else if (json.tree == null) {
        child = _IdleActions(
          [
            RowAction.copy('Copy text', Icons.copy, () => json.text),
            ?json.decodeText,
          ],
          onRun: _run,
          key: const ValueKey('action'),
        );
      } else {
        child = _IdleBar(
          json,
          key: const ValueKey('idle'),
          onCopy: () => copy(json.text, 'JSON copied'),
        );
      }
      return MorphingBar(child: child);
    },
  );
}

/// Finishes a change. It stays above the keyboard, however long the part is.
class _EditBar extends StatelessWidget {
  const _EditBar(this.selection, this.edit, {super.key});

  final RowSelection selection;

  /// The bar is still on screen for a moment after [selection] dropped it.
  final PendingEdit edit;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: BarSurface(
        // Using the bar shouldn't close the keyboard.
        child: TextFieldTapRegion(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: ListenableBuilder(
              listenable: edit,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (edit.symbols.isNotEmpty)
                    Row(
                      children: [
                        for (final (before, after) in edit.symbols)
                          Expanded(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 48),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => edit.type(before, after),
                              child: Text(
                                '${before.trim()}${after.isEmpty ? '' : ' $after'}',
                                semanticsLabel: 'Insert ${before.trim()}$after',
                                style: inspectorMono.copyWith(fontSize: 15),
                              ),
                            ),
                          ),
                      ],
                    ),
                  Row(
                    spacing: 4,
                    children: [
                      Expanded(
                        child: BarAction(
                          Icons.close,
                          'Cancel',
                          onTap: selection.cancelEdit,
                        ),
                      ),
                      Expanded(
                        child: BarAction(
                          Icons.check,
                          'Apply',
                          isMain: true,
                          onTap: edit.canApply ? selection.applyEdit : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  /// Keeps what [selection] says now, as the bar is built again while it fades
  /// out, when nothing is selected.
  _SelectionBar({
    required RowSelection selection,
    required this.onRun,
    super.key,
  }) : title = selection.title,
       detail = selection.detail,
       actions = selection.actions,
       more = selection.moreActions,
       onClear = selection.clear;

  final String title;
  final String? detail;
  final List<RowAction> actions;
  final List<RowAction> more;
  final VoidCallback onClear;
  final void Function(RowAction action) onRun;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: BarSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: inspectorMono.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (detail case final detail?)
                          Text(
                            detail,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Clear selection',
                    constraints: barIconConstraints,
                    onPressed: onClear,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                spacing: 4,
                children: [
                  for (final (index, action) in actions.indexed)
                    Expanded(
                      child: BarAction(
                        action.icon,
                        action.label,
                        isMain: index == 0,
                        onTap: () => onRun(action),
                      ),
                    ),
                  if (more.isNotEmpty)
                    Expanded(child: _MoreButton(more, onRun)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton(this.actions, this.onRun);

  final List<RowAction> actions;
  final void Function(RowAction action) onRun;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final action in actions)
        MenuItemButton(
          style: MenuItemButton.styleFrom(minimumSize: const Size(200, 48)),
          leadingIcon: Icon(action.icon, size: 18),
          onPressed: () => onRun(action),
          child: Text(action.label),
        ),
    ],
    builder: (context, menu, _) => BarAction(
      Icons.more_horiz,
      'More',
      onTap: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: BarSurface(
      radius: 22,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(message)),
          ],
        ),
      ),
    ),
  );
}

class _IdleActions extends StatelessWidget {
  const _IdleActions(this.actions, {required this.onRun, super.key});

  final List<RowAction> actions;
  final void Function(RowAction action) onRun;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    heightFactor: 1,
    child: BarSurface(
      radius: 24,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final action in actions)
            Flexible(
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => onRun(action),
                icon: Icon(action.icon, size: 18),
                label: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _IdleBar extends StatelessWidget {
  const _IdleBar(this.json, {required this.onCopy, super.key});

  final JsonController json;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    heightFactor: 1,
    child: BarSurface(
      radius: 24,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.only(left: 18, right: 10),
            ),
            onPressed: json.openSearch,
            icon: const Icon(Icons.search, size: 20),
            label: const Text('Find'),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'JSON actions',
            icon: const Icon(Icons.more_horiz),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: json.expandAll,
                child: const Text('Expand all'),
              ),
              PopupMenuItem(
                value: json.collapseAll,
                child: const Text('Collapse all'),
              ),
              PopupMenuItem(
                value: json.toggleWrap,
                child: Text(
                  json.wrap ? 'Disable wrapping' : 'Wrap long values',
                ),
              ),
              PopupMenuItem(value: onCopy, child: const Text('Copy JSON')),
            ],
          ),
        ],
      ),
    ),
  );
}

class _SearchBar extends StatefulWidget {
  const _SearchBar(this.json, {super.key});

  final JsonController json;

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  late final _text = TextEditingController(text: widget.json.query);
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    // Autofocus would do nothing once the page has the focus. Coming back from a
    // selection shouldn't raise the keyboard.
    if (widget.json.query.isEmpty) _focus.requestFocus();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String term) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 120),
      () => widget.json.find(term),
    );
  }

  @override
  Widget build(BuildContext context) {
    final json = widget.json;
    final hasMatches = json.matches.isNotEmpty;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: BarSurface(
        radius: 24,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                onChanged: _changed,
                onSubmitted: (_) {
                  json.nextMatch(1);
                  _focus.requestFocus();
                },
                decoration: const InputDecoration(
                  hintText: 'Find keys or values',
                  hintMaxLines: 1,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            if (json.query.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  hasMatches
                      ? '${json.matchIndex + 1}/${json.matches.length}${json.matches.length == 500 ? '+' : ''}'
                      : '0',
                  style: inspectorMono,
                ),
              ),
            IconButton(
              tooltip: 'Previous JSON match',
              constraints: barIconConstraints,
              onPressed: hasMatches ? () => json.nextMatch(-1) : null,
              icon: const Icon(Icons.keyboard_arrow_up),
            ),
            IconButton(
              tooltip: 'Next JSON match',
              constraints: barIconConstraints,
              onPressed: hasMatches ? () => json.nextMatch(1) : null,
              icon: const Icon(Icons.keyboard_arrow_down),
            ),
            IconButton(
              tooltip: 'Close search',
              constraints: barIconConstraints,
              onPressed: json.closeSearch,
              icon: const Icon(Icons.close, size: 20),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
