enum AdjustmentType {
  bonus('Bonus', 1),
  deduction('Deduction', -1),
  advance('Advance given', -1),
  payment('Salary paid', -1);

  const AdjustmentType(this.label, this.sign);
  final String label;
  final int sign; // effect on the amount still payable
}

/// A money entry against an employee, besides hours worked.
class Adjustment {
  Adjustment({
    this.id,
    required this.userId,
    required this.date,
    required this.type,
    required this.amountPaise,
    this.note = '',
  });

  final int? id;
  final int userId;
  final String date;
  final AdjustmentType type;
  final int amountPaise;
  final String note;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'user_id': userId,
        'date': date,
        'type': type.name,
        'amount_paise': amountPaise,
        'note': note,
      };

  factory Adjustment.fromMap(Map<String, Object?> m) => Adjustment(
        id: m['id'] as int?,
        userId: m['user_id'] as int,
        date: m['date'] as String,
        type: AdjustmentType.values.byName(m['type'] as String),
        amountPaise: m['amount_paise'] as int,
        note: (m['note'] as String?) ?? '',
      );
}
