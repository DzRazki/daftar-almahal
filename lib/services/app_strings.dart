import 'package:flutter/widgets.dart';
import 'app_locale.dart';

/// Small runtime translation catalog used by screens while the app is
/// migrated to generated ARB localization. Arabic remains the source language.
class AppStrings {
  AppStrings._();

  static String text(BuildContext context, String arabic) {
    final language = AppLocale.language.value == 'system'
        ? Localizations.localeOf(context).languageCode
        : AppLocale.language.value;
    final translations = _catalog[arabic];
    if (translations == null) return arabic;
    return language == 'fr' ? (translations[1] ?? arabic)
        : language == 'en' ? (translations[2] ?? arabic) : arabic;
  }

  static const Map<String, List<String>> _catalog = {
    'الرئيسية': ['الرئيسية', 'Accueil', 'Home'],
    'التقارير': ['التقارير', 'Rapports', 'Reports'],
    'الفواتير': ['الفواتير', 'Factures', 'Invoices'],
    'المزيد': ['المزيد', 'Plus', 'More'],
    'الإعدادات': ['الإعدادات', 'Paramètres', 'Settings'],
    'الأرباح الصافية': ['الأرباح الصافية', 'Bénéfice net', 'Net profit'],
    'إجمالي المبيعات': ['إجمالي المبيعات', 'Ventes totales', 'Total sales'],
    'عدد الفواتير': ['عدد الفواتير', 'Nombre de factures', 'Invoice count'],
    'الخدمات الرئيسية': ['الخدمات الرئيسية', 'Services principaux', 'Main services'],
    'الزبائن': ['الزبائن', 'Clients', 'Customers'],
    'نقطة البيع': ['نقطة البيع', 'Point de vente', 'Point of sale'],
    'المخزون': ['المخزون', 'Stock', 'Inventory'],
    'الموردون': ['الموردون', 'Fournisseurs', 'Suppliers'],
    'المصاريف': ['المصاريف', 'Dépenses', 'Expenses'],
    'آخر العمليات': ['آخر العمليات', 'Opérations récentes', 'Recent activity'],
    'عرض الكل': ['عرض الكل', 'Tout afficher', 'View all'],
    'لا توجد عمليات بعد': ['لا توجد عمليات بعد', 'Aucune opération pour le moment', 'No activity yet'],
    'تنبيه': ['تنبيه', 'Alerte', 'Alert'],
    'تحذير': ['تحذير', 'Attention', 'Warning'],
    'منتجات منخفضة المخزون': ['منتجات منخفضة المخزون', 'produits en stock faible', 'low-stock products'],
    'منتجات منتهية الصلاحية': ['منتجات منتهية الصلاحية', 'produits expirés', 'expired products'],
    'منتجات قاربت على الانتهاء': ['منتجات قاربت على الانتهاء', 'produits bientôt périmés', 'products nearing expiry'],
    'دفعة زبون': ['دفعة زبون', 'Paiement client', 'Customer payment'],
    'فاتورة بيع': ['فاتورة بيع', 'Facture de vente', 'Sales invoice'],
  };

  static String current(String arabic) {\n    final language = AppLocale.language.value == 'system'\n        ? WidgetsBinding.instance.platformDispatcher.locale.languageCode\n        : AppLocale.language.value;\n    final translations = _catalog[arabic];\n    if (translations == null) return arabic;\n    return language == 'fr' ? translations[1] : language == 'en' ? translations[2] : arabic;\n  }\n\n  static String of(BuildContext context, String arabic) => text(context, arabic);
}
