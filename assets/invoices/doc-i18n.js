/* Document translation layer for the Metjari invoice / report templates.
   The templates keep their original Arabic markup and design. When the user picks
   French or English before printing, this script runs AFTER the template has been
   rendered and translates the visible labels, switches the page to left-to-right and
   mirrors the few layout rules that depend on direction, so the visual design stays
   the same. window.__DOC_LANG is set by the app ('ar' | 'fr' | 'en'). */
(function () {
  var LANG = window.__DOC_LANG || 'ar';
  if (LANG !== 'fr' && LANG !== 'en') return;
  var I = LANG === 'fr' ? 0 : 1;
  var AR = /[\u0600-\u06FF]/;

  /* Whole-text matches only (short words that may also occur inside user data). */
  var EXACT = {
    'الرقم': ['N°', 'No.'], 'الكمية': ['Qté', 'Qty'], 'المنتج': ['Produit', 'Product'],
    'الزبون': ['Client', 'Customer'], 'الفواتير': ['Factures', 'Invoices'], 'المخزون': ['Stock', 'Inventory'],
    'فاتورة': ['Facture', 'Invoice'], 'صنف': ['Article', 'Item'], 'منتج': ['Produit', 'Product'],
    'المورد': ['Fournisseur', 'Supplier'], 'زبون': ['Client', 'Customer'],
    'زبون نقدي': ['Client comptant', 'Cash customer'], 'زبون عادي': ['Client ordinaire', 'Regular customer'],
    'متجري': ['Metjari', 'Metjari'], 'خسائر المخزون': ['Pertes de stock', 'Inventory losses'], 'أخرى': ['Autres', 'Other'],
    'مخلصة': ['Réglée', 'Settled'], 'دفع جزئي': ['Paiement partiel', 'Partial payment'],
    'غير مخلصة': ['Non réglée', 'Unsettled'], 'نقداً - مخلصة': ['Espèces - réglée', 'Cash - settled'],
    'بيع بالدين / دفع جزئي': ['Vente à crédit / paiement partiel', 'Credit sale / partial payment'],
    'نقداً / تحويل بنكي': ['Espèces / virement bancaire', 'Cash / bank transfer'],
    'مكتملة': ['Complète', 'Complete'], 'غير محدد': ['Non défini', 'Not specified']
  };

  /* Phrases translated wherever they appear (matched at Arabic-word boundaries, longest first). */
  var LABELS = {
    'رقم الفاتورة:': ['N° de facture :', 'Invoice no.:'], 'التاريخ:': ['Date :', 'Date:'],
    'رقم الطلب:': ['N° de commande :', 'Order no.:'], 'طريقة الدفع:': ['Mode de paiement :', 'Payment method:'],
    'العنوان:': ['Adresse :', 'Address:'], 'الهاتف:': ['Tél :', 'Phone:'], 'هاتف:': ['Tél :', 'Phone:'],
    'رقم الهاتف:': ['Téléphone :', 'Phone:'], 'البريد الإلكتروني:': ['E-mail :', 'Email:'],
    'الرقم الجبائي (NIF):': ['N° d’identification fiscale (NIF) :', 'Tax ID (NIF):'],
    'السجل التجاري (RC):': ['Registre du commerce (RC) :', 'Trade register (RC):'],
    'السجل التجاري:': ['Registre du commerce :', 'Trade register:'],
    'الوقت:': ['Heure :', 'Time:'], 'الصندوق:': ['Caisse :', 'Register:'], 'الكاشير:': ['Caissier :', 'Cashier:'],
    'الزبون:': ['Client :', 'Customer:'], 'المدفوع:': ['Payé :', 'Paid:'],
    'خصومات المرتجعات:': ['Déductions de retours :', 'Return deductions:'],
    'المتبقي:': ['Reste à payer :', 'Remaining:'], 'حالة التسديد:': ['Statut du règlement :', 'Payment status:'],
    'المبلغ بالأحرف:': ['Montant en lettres :', 'Amount in words:'],
    'الحساب البنكي (RIB):': ['Compte bancaire (RIB) :', 'Bank account (RIB):'],
    'الفاتورة موجهة إلى (الزبون):': ['Facture destinée au client :', 'Invoice issued to (customer):'],
    'الفاتورة موجهة إلى (العميل):': ['Facture destinée au client :', 'Invoice issued to (customer):'],
    'الفاتورة موجهة إلى (المورد):': ['Facture destinée au fournisseur :', 'Invoice issued to (supplier):'],
    'المجموع خارج الرسم': ['Total hors taxes', 'Total excluding tax'],
    'الرسم على القيمة المضافة': ['Taxe sur la valeur ajoutée', 'Value added tax'],
    'المجموع الإجمالي المتضمن الرسم': ['Total toutes taxes comprises', 'Total including tax'],
    'المبلغ الإجمالي المستحق': ['Montant total dû', 'Total amount due'],
    'المبلغ المدفوع:': ['Montant payé :', 'Amount paid:'],
    'المبلغ المتبقي (الباقي):': ['Montant restant :', 'Amount remaining:'],
    'حالة الدفع:': ['Statut du paiement :', 'Payment status:'],
    'دين / غير مكتملة': ['Crédit / incomplet', 'Credit / incomplete'],
    'عدد المواد:': ['Nombre d’articles :', 'Number of items:'],
    'مواد (إجمالي': ['articles (total', 'items (total'], 'قطعة)': ['pièces)', 'pieces)'],
    'تعيين المواد والخدمات / الوصف': ['Désignation des articles et services', 'Description of goods and services'],
    'سعر الوحدة': ['Prix unitaire', 'Unit price'], 'الإجمالي': ['Total', 'Total'], 'المجموع': ['Total', 'Total'],
    'الكمية × السعر': ['Qté × Prix', 'Qty × Price'],
    'الختم والتوقيع الإداري': ['Cachet et signature', 'Stamp and signature'],
    'معلومات المتجر': ['Informations du magasin', 'Store information'],
    'فاتورة مبيعات مبسطة | تذكرة صندوق': ['Facture de vente simplifiée | Ticket de caisse', 'Simplified sales invoice | Receipt'],
    'فاتورة بيع': ['Facture de vente', 'Sales invoice'],
    'متجري – التقرير الشهري': ['Metjari – Rapport mensuel', 'Metjari – Monthly report'],
    'التقرير الشهري': ['Rapport mensuel', 'Monthly report'],
    'شكراً لتعاملكم معنا - تم توليد الفاتورة عبر نظام متجري': ['Merci de votre confiance - facture générée par le système Metjari', 'Thank you for your business - invoice generated by Metjari'],
    'شكراً لزيارتكم! متجري يرحب بكم دائماً': ['Merci de votre visite ! Metjari vous souhaite toujours la bienvenue', 'Thank you for visiting! Metjari always welcomes you'],
    'يرجى الاحتفاظ بالفاتورة للاستبدال أو الاسترجاع خلال 48 ساعة': ['Veuillez conserver la facture pour tout échange ou retour sous 48 heures', 'Please keep the invoice for exchange or return within 48 hours'],
    'متجري لإدارة المبيعات والتجارة': ['Metjari - gestion des ventes et du commerce', 'Metjari - sales and trade management'],
    'سوبرماركت ومتجر التجزئة العام': ['Supermarché et commerce de détail', 'Supermarket and general retail store'],
    'متجري - نظام إدارة المبيعات والمخازن': ['Metjari - système de gestion des ventes et des stocks', 'Metjari - sales and inventory management system'],
    'متجري - تطبيق إدارة المبيعات ونقاط البيع': ['Metjari - application de gestion des ventes et de caisse', 'Metjari - sales and point-of-sale management app'],
    'د.ج': ['DA', 'DZD'], 'دج': ['DA', 'DZD'],
    /* monthly report */
    'المبيعات اليومية': ['Ventes quotidiennes', 'Daily sales'],
    'أفضل المنتجات مبيعًا': ['Produits les plus vendus', 'Best-selling products'],
    'المصاريف حسب النوع': ['Dépenses par type', 'Expenses by type'],
    'الزبائن والديون والموردون': ['Clients, dettes et fournisseurs', 'Customers, debts and suppliers'],
    'أفضل الزبائن': ['Meilleurs clients', 'Top customers'],
    'صافي الربح بعد تكلفة البضاعة والمصاريف التشغيلية': ['Bénéfice net après coût des marchandises et charges d’exploitation', 'Net profit after cost of goods and operating expenses'],
    'إجمالي المبيعات': ['Total des ventes', 'Total sales'], 'صافي الربح': ['Bénéfice net', 'Net profit'],
    'عدد الفواتير': ['Nombre de factures', 'Number of invoices'],
    'المصاريف التشغيلية': ['Charges d’exploitation', 'Operating expenses'],
    'لا توجد مبيعات منتجات': ['Aucune vente de produits', 'No product sales'],
    'لا توجد مصاريف مسجلة': ['Aucune dépense enregistrée', 'No expenses recorded'],
    'قيمة المخزون': ['Valeur du stock', 'Stock value'],
    'منتجات منخفضة الكمية': ['Produits à faible quantité', 'Low-stock products'],
    'دفعات قاربت الانتهاء': ['Lots proches de l’expiration', 'Batches nearing expiry'],
    'دفعات منتهية': ['Lots expirés', 'Expired batches'],
    'زبائن جدد': ['Nouveaux clients', 'New customers'],
    'ديون الزبائن الحالية': ['Dettes actuelles des clients', 'Current customer debts'],
    'مستحقات الموردين': ['Sommes dues aux fournisseurs', 'Amounts due to suppliers'],
    'متوسط الفاتورة': ['Facture moyenne', 'Average invoice'],
    'لا توجد بيانات': ['Aucune donnée', 'No data'],
    'تم إنشاؤه بواسطة تطبيق متجري •': ['Généré par l’application Metjari •', 'Generated by the Metjari app •']
  };

  /* "<number> <unit>" nodes such as "3 منتج" or "1,200 دج". */
  var UNITS = {
    'منتج': ['produit(s)', 'product(s)'], 'دفعة': ['lot(s)', 'batch(es)'], 'وحدة': ['unité(s)', 'unit(s)'],
    'دج': ['DA', 'DZD'], 'د.ج': ['DA', 'DZD']
  };

  function esc(k) { return k.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }
  var keys = Object.keys(LABELS).sort(function (a, b) { return b.length - a.length; });
  var B = '(?<![\\u0600-\\u06FF])', A = '(?![\\u0600-\\u06FF])';
  var RE = new RegExp(keys.map(function (k) {
    var f = k.charAt(0), l = k.charAt(k.length - 1);
    return (AR.test(f) ? B : '') + esc(k) + (AR.test(l) ? A : '');
  }).join('|'), 'g');

  function tr(text) {
    var t = text.trim();
    if (!t || !AR.test(t)) return text;
    var lead = text.match(/^\s*/)[0], trail = text.match(/\s*$/)[0];
    if (Object.prototype.hasOwnProperty.call(EXACT, t)) return lead + EXACT[t][I] + trail;
    var nu = t.match(/^([\d.,\s]+)\s+(\S+)$/);
    if (nu && Object.prototype.hasOwnProperty.call(UNITS, nu[2])) return lead + nu[1].trim() + ' ' + UNITS[nu[2]][I] + trail;
    return text.replace(RE, function (m) { return LABELS[m][I]; });
  }

  function walk(root) {
    var w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null), n, list = [];
    while ((n = w.nextNode())) {
      var p = n.parentNode && n.parentNode.nodeName;
      if (p === 'SCRIPT' || p === 'STYLE') continue;
      list.push(n);
    }
    list.forEach(function (node) {
      var v = tr(node.nodeValue);
      if (v !== node.nodeValue) node.nodeValue = v;
    });
  }

  function run() {
    var root = document.documentElement;
    root.setAttribute('lang', LANG);
    root.setAttribute('dir', 'ltr');
    var css = [
      'html,body{direction:ltr}',
      /* keep the same visual placement as the Arabic design, only the reading direction changes */
      '.hdr .brand .txt{direction:ltr}',
      '.info{flex-direction:row-reverse}',
      '.seller{border-inline-start:0 !important;padding-inline-start:0 !important;border-inline-end:.5mm solid #C9A24B;padding-inline-end:4mm}',
      'table.items td.desc{text-align:left}',
      '.totals{margin-left:auto}',
      '.bottom{flex-direction:row-reverse}',
      '.rib,.sign h4{text-align:left}',
      '.client.supplier-card .supplier-fields{direction:ltr;text-align:left}',
      '.logo .name{direction:ltr}',
      'th{text-align:left}',
      '.seller::before{content:"' + LABELS['معلومات المتجر'][I] + '"}'
    ].join('\n');
    var st = document.createElement('style');
    st.id = 'doc-i18n-style';
    st.appendChild(document.createTextNode(css));
    (document.body || root).appendChild(st);
    walk(document.body);
    document.title = tr(document.title);
  }
  run();
})();
