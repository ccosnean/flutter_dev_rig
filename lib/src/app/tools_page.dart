import 'package:flutter/material.dart';

import '../core/product.dart';
import 'dev_rig_tool.dart';

/// The page Dev Rig opens on: a list of the tools.
class ToolsPage extends StatelessWidget {
  const ToolsPage({required this.tools, required this.onClose, super.key});

  final List<DevRigTool> tools;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(devRigName),
      actions: [
        IconButton(
          tooltip: 'Close Dev Rig',
          onPressed: onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: tools.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'No tools added.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : _ToolList(tools),
                ),
              ),
              // At the bottom of the page, or after a list that is longer.
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _Footnote(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ToolList extends StatelessWidget {
  const _ToolList(this.tools);

  final List<DevRigTool> tools;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, tool) in tools.indexed) ...[
          // Starts under the titles.
          if (index > 0) const Divider(indent: 68),
          _ToolRow(tool),
        ],
      ],
    ),
  );
}

class _ToolRow extends StatelessWidget {
  const _ToolRow(this.tool);

  final DevRigTool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => tool.onTap(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(tool.icon, size: 22, color: scheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  tool.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (tool.opensPage) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  size: 22,
                  color: scheme.onSurfaceVariant.withValues(alpha: .7),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tells which version of Dev Rig this is, not of the app.
class _Footnote extends StatelessWidget {
  const _Footnote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Text(
        '$devRigName $devRigVersion',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
