class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    required this.createdAt,
    this.balance = 0,
    this.lastActivity,
  });

  final int? id;
  final String name;
  final String phone;
  final String note;
  final DateTime createdAt;
  final double balance;
  final DateTime? lastActivity;

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
        id: map['id'] as int?,
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        note: map['note'] as String? ?? '',
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.now(),
        balance: (map['balance'] as num?)?.toDouble() ?? 0,
        lastActivity: DateTime.tryParse(map['last_activity'] as String? ?? ''),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name.trim(),
        'phone': phone.trim(),
        'note': note.trim(),
        'created_at': createdAt.toIso8601String(),
      };

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? note,
    DateTime? createdAt,
    double? balance,
    DateTime? lastActivity,
  }) =>
      Customer(
        id: id ?? this.id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
        balance: balance ?? this.balance,
        lastActivity: lastActivity ?? this.lastActivity,
      );
}
