import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/core/core.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../network/design/inspector_style.dart';
import '../network/widgets/inspector_fields.dart';
import '../network/widgets/inspector_page.dart';
import '../network/widgets/row_selection.dart';
import 'build_facts.dart';

/// Everything known about this build and the device it runs on. Tap rows to
/// select and copy them.
class BuildInfoPage extends StatefulWidget {
  const BuildInfoPage({this.details, super.key});

  final FutureOr<Map<String, String>> Function()? details;

  @override
  State<BuildInfoPage> createState() => _BuildInfoPageState();
}

class _BuildInfoPageState extends State<BuildInfoPage> {
  final _fields = FieldsController();
  PackageInfo? _app;
  String? _error;
  Facts _details = const {};
  Facts _bundle = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadApp());
    unawaited(_loadDetails());
    unawaited(_loadBundle());
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  Future<void> _loadApp() async {
    try {
      final app = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _app = app);
    } on MissingPluginException {
      // The native side isn't there after a hot restart.
      if (!mounted) return;
      setState(
        () => _error =
            'Not available. Stop the app and run it again to add '
            'the package_info_plus plugin.',
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = 'Not available: $error');
    }
  }

  Future<void> _loadDetails() async {
    Facts details;
    try {
      details = await widget.details?.call() ?? const {};
    } on Object catch (error) {
      details = {'Details': 'Failed: $error'};
    }
    if (mounted) setState(() => _details = details);
  }

  Future<void> _loadBundle() async {
    final bundle = await bundleFacts();
    if (mounted) setState(() => _bundle = bundle);
  }

  Map<String, List<InspectorField>> _sections(BuildContext context) {
    List<InspectorField> fields(Facts facts) => [
      for (final MapEntry(:key, :value) in facts.entries)
        if (value.isNotEmpty) InspectorField(key, value),
    ];
    return {
      'App': [
        if (_app case final app?) ...fields(appFacts(app)),
        if (_error case final error?) InspectorField('App', error),
        for (final MapEntry(:key, :value) in _details.entries)
          InspectorField(
            key,
            value.isEmpty ? 'Not set' : value,
            // These are the app's own.
            policy: const RedactionPolicy.none(),
          ),
      ],
      'Build': fields(buildFacts()),
      'Device': fields(deviceFacts(context)),
      'Screen': fields(screenFacts(context)),
      'Bundle': fields(_bundle),
    }..removeWhere((_, fields) => fields.isEmpty);
  }

  String get _report => [
    for (final MapEntry(key: title, value: fields) in _fields.sections.entries)
      [
        title,
        for (final field in fields) '${field.label}: ${field.value}',
      ].join('\n'),
  ].join('\n\n');

  @override
  Widget build(BuildContext context) {
    final sections = _fields.sections = _sections(context);
    return Scaffold(
      body: SafeArea(
        // The page scrolls under the home indicator.
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => InspectorPage(
            title: 'Build info',
            fields: _fields,
            idleAction: RowAction.copy('Copy all', Icons.copy, () => _report),
            content: (onSelected) => [
              SliverPadding(
                // Keeps values near their labels in wide windows.
                padding: EdgeInsets.symmetric(
                  horizontal: math.max(0, (constraints.maxWidth - 760) / 2),
                ),
                sliver: SliverList.list(
                  children: [
                    _Summary(_app),
                    for (final title in sections.keys) ...[
                      _Heading(title),
                      FieldTable(
                        title: title,
                        controller: _fields,
                        onSelected: onSelected,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Less tall than a [SectionHeading], which has to be tapped.
class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.app);

  final PackageInfo? app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              InspectorPill(buildMode, color: scheme.primary),
              if (appFlavor case final flavor?)
                InspectorPill(flavor, color: scheme.tertiary),
            ],
          ),
          // Keeps its height until the platform answers.
          Text(
            app == null ? '' : '${app!.version} (${app!.buildNumber})',
            style: inspectorMono.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
