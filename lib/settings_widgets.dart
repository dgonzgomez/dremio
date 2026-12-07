import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// The light green a focused pill or choice turns.
const _lit = Color(0xffd5ff91);
const _border = Color(0x0ff4f8f1);

/// A card's look when focused: a green edge on a slightly greener surface, so its contents stay readable.
BoxDecoration _cardDecoration(bool active, {double radius = 16, bool highlighted = false}) => BoxDecoration(
  color: active ? const Color(0xff1a2a1e) : surface,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: active ? const Color(0x8cbdff59) : (highlighted ? const Color(0x59bdff59) : _border)),
  boxShadow: active ? const [BoxShadow(color: Color(0x40bdff59), blurRadius: 24, spreadRadius: -12, offset: Offset(0, 14))] : null,
);

/// An overview tile: icon, name and the current state in two short lines.
class SettingsTile extends StatelessWidget {
  const SettingsTile({super.key, required this.icon, required this.title, required this.lines, required this.onTap, this.focusNode, this.autofocus = false, this.dot = false});
  final IconData icon;
  final String title;
  final List<String> lines;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final bool autofocus;

  /// A green dot before the first line, for something waiting (an update).
  final bool dot;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    autofocus: autofocus,
    onTap: onTap,
    scale: 1.04,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 14),
      decoration: _cardDecoration(active, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: const Color(0x1fbdff59), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 19, color: green),
          ),
          const SizedBox(height: 12),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: text(16, weight: FontWeight.w500)),
          const SizedBox(height: 5),
          for (final (i, line) in lines.indexed)
            Row(
              children: [
                if (i == 0 && dot) ...[
                  Container(width: 7, height: 7, decoration: const BoxDecoration(color: green, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: text(12, color: muted, height: 1.45)),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// A category in the list on the left of a settings page. The open one is marked with a green bar.
class CategoryItem extends StatelessWidget {
  const CategoryItem({super.key, required this.icon, required this.label, required this.selected, required this.focusNode, required this.onFocus, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onFocus, onTap;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    onFocus: (focused) {
      if (focused) onFocus();
    },
    scale: 1.02,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 130),
      height: 38,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: active ? _lit : (selected ? const Color(0x1abdff59) : Colors.transparent),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          if (selected && !active)
            Positioned(
              left: -12,
              child: Container(
                width: 3,
                height: 16,
                decoration: const BoxDecoration(color: green, borderRadius: BorderRadius.horizontal(right: Radius.circular(3))),
              ),
            ),
          Row(
            children: [
              Icon(icon, size: 18, color: active ? ink : (selected ? white : const Color(0xffb9c5ba))),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text(14, color: active ? ink : (selected ? white : const Color(0xffb9c5ba)), weight: active || selected ? FontWeight.w500 : FontWeight.w400),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// A plain card holding a group of controls. Not focusable itself.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.highlighted = false, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14)});
  final Widget child;
  final bool highlighted;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: _cardDecoration(false, highlighted: highlighted),
    child: child,
  );
}

/// An on/off setting: the whole card is the control, with its name and a switch.
class ToggleCard extends StatelessWidget {
  const ToggleCard({super.key, required this.label, required this.on, required this.onTap, this.focusNode, this.autofocus = false});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    autofocus: autofocus,
    onTap: onTap,
    scale: 1.02,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _cardDecoration(active),
      child: Row(
        children: [
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: text(14, weight: FontWeight.w500)),
          ),
          const SizedBox(width: 12),
          SettingsSwitch(on: on),
        ],
      ),
    ),
  );
}

class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    width: 42,
    height: 24,
    padding: const EdgeInsets.all(3),
    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(color: on ? green : const Color(0xff2c3a30), borderRadius: BorderRadius.circular(12)),
    child: Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(color: on ? ink : const Color(0xff8a998c), shape: BoxShape.circle),
    ),
  );
}

/// Pick one of a few choices in place: focus slides across, Select picks.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.selected, required this.onPick, this.focusNodes});
  final List<String> options;
  final String selected;
  final ValueChanged<String> onPick;
  final List<FocusNode>? focusNodes;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: const Color(0x99070c09), borderRadius: BorderRadius.circular(14)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, option) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Lift(
            focusNode: focusNodes?[i],
            onTap: () => onPick(option),
            scale: 1.04,
            builder: (context, active) {
              final on = option == selected;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: active ? _lit : (on ? green : Colors.transparent), borderRadius: BorderRadius.circular(11)),
                child: Text(option, style: text(12.5, color: active || on ? ink : const Color(0xffcdd8cd), weight: FontWeight.w500)),
              );
            },
          ),
        ],
      ],
    ),
  );
}

/// A small label chip, e.g. "Default" on the default add-on.
class SettingsChip extends StatelessWidget {
  const SettingsChip({super.key, required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(12)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: ink), const SizedBox(width: 4)],
        Text(label, style: text(11, color: ink, weight: FontWeight.w600)),
      ],
    ),
  );
}
