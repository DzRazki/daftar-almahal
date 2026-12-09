enum EntryType { debt, payment }

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.customerId,
    required this.type,
    required this.amount,
    this.note = '',
    required this.createdAt,
  });

  final int? id;
  final int customerId;
  final EntryType type;
  final double amount;
  final String note;
  final DateTime createdAt;

  bool get isDebt => type == EntryType.debt;

  factory LedgerEntry.fromMap(Map<String, Object?> map) => LedgerEntry(
        id: map['id'] as int?,
        customerId: map['customer_id'] as int,
        type: (map['type'] as String? ?? 'debt') == 'payment'
            ? EntryType.payment
            : EntryType.debt,
        amount: (map['amount'] as num).toDouble(),
        note: map['note'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'customer_id': customerId,
        'type': type.name,
        'amount': amount,
        'note': note.trim(),
        'created_at': createdAt.toIso8601String(),
      };
}
