import 'package:flutter/widgets.dart';

/// Something the floating bar offers for the selected rows.
final class RowAction {
  /// Runs [run]. The selection stays.
  const RowAction(this.label, this.icon, void Function(BuildContext) this.run)
    : text = null;

  /// Copies [text], confirms it in the bar and clears the selection.
  const RowAction.copy(this.label, this.icon, String Function() this.text)
    : run = null;

  final String label;
  final IconData icon;
  final void Function(BuildContext context)? run;
  final String Function()? text;
}

/// A change to the selected rows that isn't applied yet.
abstract interface class PendingEdit implements Listenable {
  bool get canApply;

  /// What the bar can type around the cursor, as a start and an end.
  List<(String, String)> get symbols;

  void type(String before, String after);
}

/// Selected rows, and what can be done with them.
abstract interface class RowSelection implements Listenable {
  bool get isEmpty;

  /// Says what is selected, such as a JSONPath or a line count.
  String get title;

  /// An optional reading of the selected value, such as a date in local time.
  String? get detail;

  /// The first is the main action.
  List<RowAction> get actions;

  /// Less common actions, shown in a menu.
  List<RowAction> get moreActions;

  void clear();

  /// Set while rows are being edited.
  PendingEdit? get edit;

  void applyEdit();

  void cancelEdit();
}
