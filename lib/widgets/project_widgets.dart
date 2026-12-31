import 'package:material_ui/material_ui.dart';

import '../models/project.dart';
import '../utils/format.dart';
import '../utils/money.dart';

(String, Color) healthStyle(BuildContext context, ProjectHealth health) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (health) {
    ProjectHealth.over => ('Over estimate', Theme.of(context).colorScheme.error),
    ProjectHealth.nearLimit => (
        'Near limit',
        dark ? const Color(0xFFFFB95C) : const Color(0xFF9A5B00)
      ),
    ProjectHealth.onTrack => (
        'On track',
        dark ? const Color(0xFF7DDB95) : const Color(0xFF1B7F3B)
      ),
    ProjectHealth.noEstimate => (
        'No estimate',
        Theme.of(context).colorScheme.outline
      ),
  };
}

class HealthChip extends StatelessWidget {
  const HealthChip(this.health, {super.key});
  final ProjectHealth health;

  @override
  Widget build(BuildContext context) {
    final (text, color) = healthStyle(context, health);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99)),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Hours and money: used, estimated and remaining.
class EstimateBar extends StatelessWidget {
  const EstimateBar(this.data, {super.key});
  final ProjectData data;

  @override
  Widget build(BuildContext context) {
    final color = healthStyle(context, data.health).$2;
    final left = data.remainingSeconds;
    final budget = data.project.budgetPaise;
    final money = budget - data.costPaise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
              minHeight: 10,
              color: color,
              value: data.used.clamp(0.0, 1.0).toDouble()),
        ),
        const SizedBox(height: 8),
        if (data.estSeconds == 0) ...[
          Text('Hours worked: ${hm(data.seconds)}'),
          const Text('Add estimated hours to see hours remaining.'),
        ] else ...[
          Text('Hours: ${hm(data.seconds)} used of ${hm(data.estSeconds)}'),
          Text(
              left >= 0
                  ? '${hm(left)} remaining'
                  : '${hm(-left)} over the estimate',
              style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ],
        const SizedBox(height: 4),
        if (budget == 0) ...[
          Text('Cost so far: ${rupees(data.costPaise)}'),
          const Text('Add an estimated cost to see money remaining.'),
        ] else ...[
          Text('Cost: ${rupees(data.costPaise)} used of ${rupees(budget)}'),
          Text(
              money >= 0
                  ? '${rupees(money)} remaining'
                  : '${rupees(-money)} over the estimate',
              style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ],
      ],
    );
  }
}
