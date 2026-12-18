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
      'إضافة زبون': ['إضافة زبون', 'Ajouter un client', 'Add customer'],
    'إضافة منتج': ['إضافة منتج', 'Ajouter un produit', 'Add product'],
    'بحث': ['بحث', 'Rechercher', 'Search'],
    'حفظ': ['حفظ', 'Enregistrer', 'Save'],
    'إلغاء': ['إلغاء', 'Annuler', 'Cancel'],
    'حذف': ['حذف', 'Supprimer', 'Delete'],
    'تعديل': ['تعديل', 'Modifier', 'Edit'],
    'إغلاق': ['إغلاق', 'Fermer', 'Close'],
    'الاسم': ['الاسم', 'Nom', 'Name'],
    'الهاتف': ['الهاتف', 'Téléphone', 'Phone'],
    'العنوان': ['العنوان', 'Adresse', 'Address'],
    'الكمية': ['الكمية', 'Quantité', 'Quantity'],
    'السعر': ['السعر', 'Prix', 'Price'],
    'الإجمالي': ['الإجمالي', 'Total', 'Total'],
    'التاريخ': ['التاريخ', 'Date', 'Date'],
    'الحالة': ['الحالة', 'Statut', 'Status'],
    'المبلغ': ['المبلغ', 'Montant', 'Amount'],
    'معلومات المتجر': ['معلومات المتجر', 'Informations du magasin', 'Store information'],
    'الحساب والمزامنة السحابية': ['الحساب والمزامنة السحابية', 'Compte et synchronisation cloud', 'Account and cloud sync'],
    'لغة التطبيق': ['لغة التطبيق', 'Langue de l’application', 'App language'],
    'النسخة الاحتياطية السحابية': ['النسخة الاحتياطية السحابية', 'Sauvegarde cloud', 'Cloud backup'],
    'رفع النسخة التلقائية الآن': ['رفع النسخة التلقائية الآن', 'Envoyer la sauvegarde automatique', 'Upload automatic backup now'],
    'استرجاع النسخة من السحابة': ['استرجاع النسخة من السحابة', 'Restaurer depuis le cloud', 'Restore from cloud'],
    'النسخ الاحتياطي': ['النسخ الاحتياطي', 'Sauvegarde', 'Backup'],
    'الحماية': ['الحماية', 'Sécurité', 'Security'],
    'إدارة الصلاحية': ['إدارة الصلاحية', 'Gestion des dates d’expiration', 'Expiry management'],
    'الرصيد': ['الرصيد', 'Solde', 'Balance'],
    'المدفوع': ['المدفوع', 'Payé', 'Paid'],
    'المتبقي': ['المتبقي', 'Restant', 'Remaining'],
    'لا توجد بيانات': ['لا توجد بيانات', 'Aucune donnée', 'No data'],
    'تأكيد': ['تأكيد', 'Confirmer', 'Confirm'],
    'التالي': ['التالي', 'Suivant', 'Next'],
    'متابعة': ['متابعة', 'Continuer', 'Continue'],
    'المبيعات': ['المبيعات', 'Ventes', 'Sales'],
    'إعدادات': ['إعدادات', 'Paramètres', 'Settings'],
  };

  static String current(String arabic) {
    final language = AppLocale.language.value == 'system'
        ? WidgetsBinding.instance.platformDispatcher.locale.languageCode
        : AppLocale.language.value;
    final translations = _catalog[arabic];
    if (translations == null) return arabic;
    return language == 'fr' ? translations[1] : language == 'en' ? translations[2] : arabic;
  }

  static String of(BuildContext context, String arabic) => text(context, arabic);
}
