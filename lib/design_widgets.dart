import 'package:flutter/material.dart';

import 'ui.dart';

// Bộ thành phần dùng chung: thay bố cục mà không chạm vào API nghiệp vụ.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, this.subtitle, {super.key, this.action});
  final String title, subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 25, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.6, color: ink),
          ),
        ),
        if (action != null) ...[const SizedBox(width: 12), action!],
      ],
    ),
  );
}

class SoftTabs extends StatelessWidget {
  const SoftTabs({super.key, required this.items, required this.selected, required this.onChanged});
  final List<(String, String, IconData)> items;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: const Color(0xFFEBEFEC), borderRadius: BorderRadius.circular(15)),
      child: Row(
        children: items.map((item) {
          final active = selected == item.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Material(
              color: active ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => onChanged(item.$1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.$3, size: 18, color: active ? Theme.of(context).colorScheme.primary : muted),
                      const SizedBox(width: 8),
                      Text(
                        item.$2,
                        style: TextStyle(color: active ? ink : muted, fontSize: 13, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    ),
  );
}

class FilterPill extends StatelessWidget {
  const FilterPill(this.label, {super.key, required this.selected, required this.onTap, this.count});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Material(
      color: selected ? Theme.of(context).colorScheme.primary : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(30),
        side: BorderSide(color: selected ? Theme.of(context).colorScheme.primary : line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? Colors.white : ink),
              ),
              if (count != null) ...[const SizedBox(width: 7), Text('$count', style: TextStyle(fontSize: 11, color: selected ? Colors.white70 : muted))],
            ],
          ),
        ),
      ),
    ),
  );
}

class SummaryStrip extends StatelessWidget {
  const SummaryStrip({super.key, required this.items});
  final List<(String, String, IconData, Color)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth < 600 ? 2 : items.length;
      final width = (box.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: items
            .map(
              (item) => SizedBox(
                width: width,
                child: Panel(
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Container(
                        width: 37,
                        height: 37,
                        decoration: BoxDecoration(color: item.$4.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
                        child: Icon(item.$3, size: 19, color: item.$4),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.5),
                            ),
                            const SizedBox(height: 3),
                            Text(item.$1, maxLines: 2, style: const TextStyle(fontSize: 11, color: muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );
}

class EmptyContent extends StatelessWidget {
  const EmptyContent(this.title, this.detail, {super.key, this.icon = Icons.search_rounded});
  final String title, detail;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 38),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(21),
            decoration: const BoxDecoration(color: Color(0xFFEAF1ED), shape: BoxShape.circle),
            child: Icon(icon, size: 31, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 7),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.5, color: muted),
          ),
        ],
      ),
    ),
  );
}

// Keep search fields mounted so collapsing a filter never clears its values.
class CollapsibleFilters extends StatefulWidget {
  const CollapsibleFilters({super.key, required this.title, required this.summary, required this.child});
  final String title;
  final String summary;
  final Widget child;

  @override
  State<CollapsibleFilters> createState() => _CollapsibleFiltersState();
}

class _CollapsibleFiltersState extends State<CollapsibleFilters> {
  bool? expanded;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = media.size.width < 700;
    final open = expanded ?? !compact;
    final usableHeight = media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final maxPanelHeight = (usableHeight * .30).clamp(64.0, 360.0).toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (open) FocusManager.instance.primaryFocus?.unfocus();
              setState(() => expanded = !open);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: Theme.of(context).colorScheme.primary, size: 19),
                  const SizedBox(width: 8),
                  Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                  Flexible(child: Text(widget.summary, textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 11))),
                  const SizedBox(width: 6),
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: muted),
                ],
              ),
            ),
          ),
        ),
        Visibility(
          visible: open,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: compact
                ? ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxPanelHeight),
                    child: SingleChildScrollView(
                      primary: false,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      child: widget.child,
                    ),
                  )
                : widget.child,
          ),
        ),
      ],
    );
  }
}
