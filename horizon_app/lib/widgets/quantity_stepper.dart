import 'package:flutter/material.dart';

import '../theme.dart';

class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.label,
    required this.quantity,
    required this.onDecrease,
    required this.onIncrease,
    this.decreaseLabel,
    this.removeOnDecrease = false,
  });

  final String label;
  final int quantity;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;
  final String? decreaseLabel;
  final bool removeOnDecrease;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: Corners.control,
        border: Border.all(color: colors.onSurfaceVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(
            icon: removeOnDecrease
                ? Icons.remove_shopping_cart_outlined
                : Icons.remove,
            label: decreaseLabel ?? 'Decrease $label',
            onPressed: onDecrease,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28, maxWidth: 72),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '$quantity',
                semanticsLabel: '$label: $quantity',
                textAlign: TextAlign.center,
                style: mono.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          _button(
            icon: Icons.add,
            label: 'Increase $label',
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }

  Widget _button({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    style: IconButton.styleFrom(
      minimumSize: const Size.square(48),
      visualDensity: VisualDensity.standard,
    ),
  );
}
