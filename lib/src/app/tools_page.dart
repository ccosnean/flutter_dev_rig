import 'package:flutter/material.dart';

import 'dev_rig_tool.dart';

/// The page Dev Rig opens on: one button per tool.
class ToolsPage extends StatelessWidget {
  const ToolsPage({required this.tools, required this.onClose, super.key});

  final List<DevRigTool> tools;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Dev Rig'),
      actions: [
        IconButton(
          tooltip: 'Close Dev Rig',
          onPressed: onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
    body: SafeArea(
      child: tools.isEmpty
          ? const Center(child: Text('No tools added.'))
          : GridView(
              padding: const EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 160,
                mainAxisExtent: 72 + MediaQuery.textScalerOf(context).scale(48),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              children: [for (final tool in tools) _ToolButton(tool)],
            ),
    ),
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton(this.tool);

  final DevRigTool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => tool.onTap(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(tool.icon, size: 32, color: theme.colorScheme.primary),
                const SizedBox(height: 8),
                Flexible(
                  child: Text(
                    tool.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
