/// Column kinds found in supplier purchase invoices.
///
/// [purchasePrice] and [sellPrice] are deliberately separate kinds: a purchase
/// invoice import must never read the selling price as the cost. [unitPrice]
/// is the generic "P.U / prix unitaire / سعر الوحدة" column, which on a
/// supplier invoice is the purchase price unless an explicit purchase column
/// exists.
enum InvoiceColumn { name, quantity, purchasePrice, unitPrice, sellPrice, total, tax }

/// Per-row information columns of "one row per item" spreadsheets, where the
/// invoice number, date and supplier are columns instead of cells above the
/// table. Kept apart from [InvoiceColumn] so these never affect price logic.
enum InvoiceMeta { invoiceNumber, date, supplier, barcode, expiry }

class ColumnHit {
  final InvoiceColumn kind;
  final int tokenIndex;
  final int length;
  const ColumnHit(this.kind, this.tokenIndex, this.length);
}

class InvoiceColumns {
  InvoiceColumns._();

  static final RegExp _marks = RegExp(r'[\u064B-\u065F\u0670\u0640]');
  static final RegExp _separators = RegExp(r'[^a-z0-9\u0600-\u06FF]+');

  static const _latinAccents = <String, String>{
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i',
    'ï': 'i', 'ñ': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
  };

  /// Lower-cases, removes French accents and Arabic marks, unifies Arabic
  /// letter variants and converts Arabic-Indic / Persian digits.
  static String normalize(String value) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final rune in value.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final arabic = arabicDigits.indexOf(char);
      final persian = persianDigits.indexOf(char);
      if (arabic >= 0) {
        buffer.write(arabic);
      } else if (persian >= 0) {
        buffer.write(persian);
      } else {
        buffer.write(_latinAccents[char] ?? char);
      }
    }
    return buffer
        .toString()
        .replaceAll(_marks, '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
  }

  static List<String> tokens(String value) =>
      normalize(value).split(_separators).where((token) => token.isNotEmpty).toList();

  // Natural-language aliases. They are normalized and tokenized once below.
  static const _aliasSource = <InvoiceColumn, List<String>>{
    InvoiceColumn.name: [
      'designation', 'désignation', 'libellé', 'libelle', 'article', 'articles',
      'produit', 'produits', 'product', 'products', 'description', 'item', 'items',
      'nom article', 'nom produit', 'designation article', 'designation produit', 'libelle article', 'libelle produit', 'product name', 'item name', 'article name', 'description article',
      'اسم الصنف', 'الصنف', 'صنف', 'المنتج', 'اسم المنتج', 'البيان', 'الوصف',
      'السلعة', 'اسم السلعة', 'المنتوج', 'اسم المنتوج', 'المادة', 'اسم المادة', 'المرجع والوصف', 'التعيين', 'تعيين',
    ],
    InvoiceColumn.quantity: [
      'qte', 'qté', 'quantite', 'quantité', 'quantity', 'qty', 'qte commandee', 'qte livree', 'quantite livree', 'quantite recue', 'nombre', 'nbr', 'nbre', 'nb', 'units', 'pcs',
      'الكمية', 'كمية', 'العدد', 'عدد', 'الكمية المستلمة', 'الكمية المشتراة', 'الكمية المطلوبة', 'كمية الشراء',
    ],
    InvoiceColumn.purchasePrice: [
      'prix achat', "prix d'achat", 'prix dachat', 'prix achat ht', 'prix achat unitaire', 'prix unitaire achat', 'prix d acquisition', 'prix acquisition', 'prix net achat', 'pa', 'p a', 'p a ht', 'p u a', 'pua', 'pa ht', 'pa unitaire', 'paht', 'pa ttc', 'pattc',
      'purchase price', 'purchase cost', 'purchase unit price', 'unit purchase price', 'buy price', 'buying price', 'cost price', 'cost', 'unit cost',
      'cout', 'coût', 'cout unitaire', 'prix de revient',
      'سعر الشراء', 'ثمن الشراء', 'سعر شراء الوحدة', 'سعر الوحدة شراء', 'سعر الشراء للوحدة', 'سعر الاقتناء', 'ثمن الاقتناء', 'سعر التكلفة', 'التكلفة', 'تكلفة الوحدة', 'تكلفة الشراء',
    ],
    InvoiceColumn.sellPrice: [
      'prix vente', 'prix de vente', 'prix public', 'pv', 'p v', 'pvp',
      'selling price', 'sale price', 'sales price', 'retail price', 'sell price',
      'سعر البيع', 'ثمن البيع', 'سعر المستهلك', 'سعر التجزئة',
    ],
    InvoiceColumn.unitPrice: [
      'prix unitaire', 'prix unit', 'prix unitaire ht', 'prix unitaire ttc', 'pu', 'p u', 'p u ht', 'pu ht', 'prix ht', 'prix', 'unit price', 'price',
      'puht', 'pu ttc', 'puttc', 'prix ttc', 'prix net', 'pu net',
      'سعر الوحدة', 'ثمن الوحدة', 'سعر الواحدة', 'سعر القطعة', 'سعر', 'الثمن', 'السعر',
    ],
    InvoiceColumn.total: [
      'total', 'total ht', 'total ttc', 'totaux', 'montant', 'montant ht', 'montant ttc',
      'sous total', 'amount', 'line total', 'subtotal',
      'الاجمالي', 'اجمالي', 'المجموع', 'مجموع', 'المبلغ', 'اجمالي السطر', 'مجموع السطر', 'المبلغ الاجمالي', 'القيمة الاجمالية',
    ],
    InvoiceColumn.tax: [
      'tva', 'taxe', 'tax', 'vat', 'الضريبه', 'ضريبه',
    ],
  };

  static final List<({InvoiceColumn kind, List<String> tokens})> _aliases = [
    for (final entry in _aliasSource.entries)
      for (final alias in entry.value) (kind: entry.key, tokens: tokens(alias)),
  ];

  /// When one header cell mentions several kinds ("Total TVA"), the more
  /// specific / harmful-to-confuse kind wins.
  static const _priority = <InvoiceColumn>[
    InvoiceColumn.tax,
    InvoiceColumn.sellPrice,
    InvoiceColumn.purchasePrice,
    InvoiceColumn.total,
    InvoiceColumn.unitPrice,
    InvoiceColumn.quantity,
    InvoiceColumn.name,
  ];

  /// Finds every known column label in [tokens], longest alias first.
  static List<ColumnHit> scan(List<String> tokens) {
    final hits = <ColumnHit>[];
    var i = 0;
    while (i < tokens.length) {
      ColumnHit? best;
      for (final alias in _aliases) {
        final length = alias.tokens.length;
        if (length == 0 || i + length > tokens.length) continue;
        var matches = true;
        for (var k = 0; k < length; k++) {
          if (tokens[i + k] != alias.tokens[k]) {
            matches = false;
            break;
          }
        }
        if (matches && (best == null || length > best.length)) {
          best = ColumnHit(alias.kind, i, length);
        }
      }
      if (best == null) {
        i++;
      } else {
        hits.add(best);
        i += best.length;
      }
    }
    return hits;
  }

  /// Classifies one spreadsheet header cell, or null when it is not a known label.
  static InvoiceColumn? classifyCell(String text) {
    final cellTokens = tokens(text);
    final hits = scan(cellTokens);
    if (hits.isEmpty) return null;
    final kinds = hits.map((hit) => hit.kind).toSet();
    // "Code article", "Réf. produit", "Barcode"... are identifiers, not the
    // product name: reading them as the name column fills the invoice with codes.
    // A combined "Référence et désignation" / "المرجع والوصف" column is still the name.
    if (kinds.length == 1 &&
        kinds.contains(InvoiceColumn.name) &&
        cellTokens.any(_codeWords.contains) &&
        !cellTokens.any(_nameWords.contains)) {
      return null;
    }
    // "Montant payé", "Reste à payer": money columns, but not the line total.
    if (kinds.contains(InvoiceColumn.total) && cellTokens.any(_paymentWords.contains)) {
      return null;
    }
    for (final kind in _priority) {
      if (kinds.contains(kind)) return kind;
    }
    return null;
  }

  static const _paymentWords = <String>{
    'paye', 'payee', 'paid', 'paiement', 'reglement', 'acompte', 'versement', 'avance',
    'reste', 'solde', 'restant', 'remaining', 'balance',
    'مدفوع', 'المدفوع', 'المتبقي', 'الدفع', 'دفعه',
  };
  static const _expiryWords = <String>{
    'peremption', 'expiration', 'expiry', 'expire', 'expires', 'exp', 'dlc', 'dluo',
    'انتهاء', 'الانتهاء', 'الصلاحيه', 'صلاحيه',
  };
  static const _barcodeWords = <String>{'barre', 'barres', 'barcode', 'ean', 'gtin', 'باركود', 'الباركود'};
  static const _supplierWords = <String>{'fournisseur', 'supplier', 'vendor', 'المورد', 'مورد'};
  static const _contactWords = <String>{
    'telephone', 'tel', 'phone', 'mobile', 'fax', 'adresse', 'address', 'mail', 'email',
    'هاتف', 'الهاتف', 'عنوان', 'العنوان',
  };
  static const _invoiceWords = <String>{'facture', 'invoice', 'bill', 'فاتوره', 'الفاتوره'};
  static const _numberWords = <String>{'n', 'no', 'num', 'numero', 'number', 'nr', 'ref', 'reference', 'id', 'رقم'};
  static const _dateWords = <String>{'date', 'تاريخ', 'التاريخ'};

  /// Classifies a header cell of a "one row per item" sheet as invoice number,
  /// invoice date, supplier name, barcode or expiry date. Null otherwise.
  static InvoiceMeta? classifyMetaCell(String text) {
    final cellTokens = tokens(text);
    if (cellTokens.isEmpty) return null;
    bool has(Set<String> words) => cellTokens.any(words.contains);
    if (has(_expiryWords)) return InvoiceMeta.expiry;
    if (has(_barcodeWords)) return InvoiceMeta.barcode;
    if (has(_supplierWords)) return has(_contactWords) ? null : InvoiceMeta.supplier;
    if (has(_invoiceWords) && (has(_numberWords) || cellTokens.length == 1)) {
      return InvoiceMeta.invoiceNumber;
    }
    if (cellTokens.length <= 3 && has(_dateWords)) return InvoiceMeta.date;
    return null;
  }

  static const _codeWords = <String>{
    'code', 'ref', 'reference', 'barcode', 'ean', 'gtin', 'sku', 'barre',
    'كود', 'رمز', 'الرمز', 'مرجع', 'المرجع', 'باركود', 'الباركود', 'الرقم',
  };

  /// Words that make a header cell a real description even beside a code word.
  static const _nameWords = <String>{
    'designation', 'libelle', 'description', 'nom', 'name',
    'الوصف', 'وصف', 'البيان', 'اسم', 'والوصف',
  };

  /// Words that may follow "Total", "Sous", "Net"... on a genuine summary line
  /// ("Total HT", "Sous-total", "Net à payer"). A product that merely starts
  /// with one of those words ("Total Quartz 5W30", "Sous-vêtement") is not one.
  static const _summaryFillers = <String>{
    'total', 'totaux', 'sous', 'grand', 'net', 'ht', 'ttc', 'tva', 'tax', 'taxe', 'taxes',
    'vat', 'a', 'payer', 'de', 'du', 'des', 'la', 'le', 'en', 'lettres', 'lettre',
    'general', 'generale', 'global', 'partiel', 'hors', 'facture', 'marchandise',
    'marchandises', 'produits', 'amount', 'due', 'of', 'the', 'sub', 'incl', 'excl',
    'da', 'dzd', 'dinars', 'dinar',
  };

  static final RegExp _arabicTaxWord = RegExp(r'^(ال)?ض[رز][يبى]{1,3}[هةي]?$');
  static final RegExp _arabicTotalWord = RegExp(r'^(ال)?(مجمو[عغ]|مجمع|اجمال[يى]|فرعي|كلي|كلى)$');

  static bool _isArabicSummaryWord(String token) =>
      _arabicTaxWord.hasMatch(token) || _arabicTotalWord.hasMatch(token);

  /// Text that marks a totals / tax / discount line rather than a product row.
  static bool isSummaryLabel(String text) {
    final normalized = normalize(text).trim();
    if (normalized.isEmpty) return false;
    final textTokens = tokens(text);
    final first = textTokens.isEmpty ? '' : textTokens.first;
    // OCR garbles Arabic tax/total words ("الضريبية", "الضربية", "المجموع" with
    // a dropped letter) and bidi reordering can move them after the numbers,
    // so short lines are also checked word by word with a tolerant pattern.
    final words = textTokens.where((token) => !RegExp(r'^[\d.,%()]+$').hasMatch(token)).toList();
    if (words.isNotEmpty && words.length <= 3 && words.any(_isArabicSummaryWord)) return true;
    const starters = {
      'total', 'totaux', 'tva', 'taxe', 'timbre', 'remise', 'montant', 'net', 'sous',
      'subtotal', 'grand', 'discount', 'vat', 'tax', 'shipping',
      'الاجمالي', 'اجمالي', 'المجموع', 'مجموع', 'الضريبه', 'المبلغ', 'خصم', 'الخصم', 'طابع',
    };
    // These start real product names too (Total Quartz, Sous-vêtement,
    // Grand-Mère, Net...): they only count as a summary when the rest of the
    // line is just filler words and numbers.
    const ambiguousStarters = {'total', 'totaux', 'sous', 'net', 'grand'};
    if (starters.contains(first)) {
      if (!ambiguousStarters.contains(first)) return true;
      final rest = textTokens.skip(1).where((token) => !RegExp(r'^\d+$').hasMatch(token));
      return rest.every(_summaryFillers.contains);
    }
    return normalized.contains('net a payer') ||
        normalized.contains('sous total') ||
        normalized.contains('المبلغ المستحق') ||
        normalized.contains('total ttc') ||
        normalized.contains('total ht');
  }
}
