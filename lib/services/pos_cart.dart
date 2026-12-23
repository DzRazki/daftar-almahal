/// سلة بيع نقطة البيع (منطق صرف بلا واجهة، قابل للاختبار).
class PosCartLine {
  final String productId;
  final String name;
  final double unitPrice;
  double qty;
  PosCartLine({required this.productId, required this.name, required this.unitPrice, this.qty = 1});

  double get lineTotal => double.parse((unitPrice * qty).toStringAsFixed(2));
}

class PosCart {
  final Map<String, PosCartLine> _lines = {};

  List<PosCartLine> get lines => _lines.values.toList();
  bool get isEmpty => _lines.isEmpty;

  double get total =>
      double.parse(_lines.values.fold<double>(0, (s, l) => s + l.lineTotal).toStringAsFixed(2));

  void add(String productId, String name, double unitPrice, {double qty = 1}) {
    final existing = _lines[productId];
    if (existing != null) {
      existing.qty += qty;
    } else {
      _lines[productId] = PosCartLine(productId: productId, name: name, unitPrice: unitPrice, qty: qty);
    }
  }

  void setQty(String productId, double qty) {
    if (qty <= 0) {
      _lines.remove(productId);
    } else {
      _lines[productId]?.qty = qty;
    }
  }

  void remove(String productId) => _lines.remove(productId);
  void clear() => _lines.clear();

  /// بنود الأمر كما يتوقعها الخادم. لا سعر فيها: السعر يحدده الخادم دائماً.
  List<Map<String, Object?>> toItems() =>
      _lines.values.map((l) => {'product_id': l.productId, 'qty': l.qty}).toList();
}

/// سياسة المنع دون إنترنت: لا يُباع الصنف إذا كان المخزون المعروف بعد البيع
/// سينزل تحت الحد الأدنى الذي حدده الأدمن لهذا الصنف. ترجع نص السبب أو null إذا مسموح.
String? offlineBlockReason(
  PosCart cart,
  ({double stock, double minOffline})? Function(String productId) lookup,
) {
  for (final line in cart.lines) {
    final info = lookup(line.productId);
    if (info == null) return 'الصنف ${line.name} غير موجود في نسخة الأصناف المحفوظة';
    if (info.stock - line.qty < info.minOffline) {
      return 'لا يمكن بيع «${line.name}» دون إنترنت لأن مخزونه منخفض';
    }
  }
  return null;
}
