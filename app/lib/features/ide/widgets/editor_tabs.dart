
import 'package:flutter/material.dart';

import '../models/editor_tab_model.dart';

class EditorTabs extends StatelessWidget {
  final List<EditorTabModel> tabs;
  final String? activeTabId;
  final ValueChanged<String> onTabSelected;
  final ValueChanged<String> onTabClosed;

  const EditorTabs({
    super.key,
    required this.tabs,
    required this.activeTabId,
    required this.onTabSelected,
    required this.onTabClosed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.35),
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor,
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tabs.length,
        separatorBuilder: (_, __) => VerticalDivider(
          width: 1,
          thickness: 1,
          color: theme.dividerColor,
        ),
        itemBuilder: (context, index) {
          final tab = tabs[index];
          final isActive = tab.id == activeTabId;

          return Material(
            color: isActive
                ? theme.colorScheme.surface
                : Colors.transparent,
            child: InkWell(
              onTap: () => onTabSelected(tab.id),
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 110,
                  maxWidth: 190,
                ),
                padding: const EdgeInsets.only(
                  left: 12,
                  right: 7,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: isActive
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _iconForFile(tab.name),
                      size: 15,
                      color: isActive
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        tab.name,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: isActive
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),

                    if (tab.isDirty)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.circle,
                          size: 8,
                          color: theme.colorScheme.primary,
                        ),
                      ),

                    InkWell(
                      onTap: () => onTabClosed(tab.id),
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _iconForFile(String fileName) {
    final lowerName = fileName.toLowerCase();

    if (lowerName.endsWith('.c') ||
        lowerName.endsWith('.h') ||
        lowerName.endsWith('.cpp') ||
        lowerName.endsWith('.hpp')) {
      return Icons.code;
    }

    if (lowerName.endsWith('.s') ||
        lowerName.endsWith('.asm')) {
      return Icons.memory_outlined;
    }

    if (lowerName.endsWith('.md') ||
        lowerName.endsWith('.txt')) {
      return Icons.article_outlined;
    }

    return Icons.description_outlined;
  }
}
