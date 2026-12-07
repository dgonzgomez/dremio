import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Opens above the player's volume button: Dialogue boost and mute, each with a switch.
class VolumeCard extends StatelessWidget {
  const VolumeCard({
    super.key,
    required this.boost,
    required this.muted,
    required this.boostFocus,
    required this.muteFocus,
    required this.onBoost,
    required this.onMute,
    required this.onKey,
  });
  final bool boost, muted;
  final FocusNode boostFocus, muteFocus;
  final VoidCallback onBoost, onMute;
  final FocusOnKeyEventCallback onKey;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: onKey,
    child: Container(
      width: 270,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xeb121c15),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x1ff4f8f1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VolumeRow(focusNode: boostFocus, icon: Icons.record_voice_over_outlined, label: 'Dialogue boost', on: boost, onTap: onBoost),
          const SizedBox(height: 4),
          VolumeRow(focusNode: muteFocus, icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, label: 'Mute', on: muted, onTap: onMute),
        ],
      ),
    ),
  );
}

/// A row in the volume card: what it is, and a switch showing whether it's on.
class VolumeRow extends StatelessWidget {
  const VolumeRow({super.key, required this.focusNode, required this.icon, required this.label, required this.on, required this.onTap});
  final FocusNode focusNode;
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    scale: 1.02,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: active ? const Color(0xffd5ff91) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 19, color: active ? ink : white),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: text(14.5, color: active ? ink : white, weight: FontWeight.w500))),
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 38,
            height: 22,
            padding: const EdgeInsets.all(3),
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: on ? (active ? ink : green) : (active ? const Color(0x33070c09) : const Color(0xff2c3a30)),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: on ? (active ? const Color(0xffd5ff91) : ink) : (active ? ink : const Color(0xff8a998c)),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
