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
    return _translate(arabic, language);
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
    'الحساب السحابي': ['الحساب السحابي', 'Compte cloud', 'Cloud account'],
    'حساب متجري': ['حساب متجري', 'Compte Metjari', 'Metjari account'],
    'الحساب متصل': ['الحساب متصل', 'Compte connecté', 'Account connected'],
    'أنشئ حساباً لحماية إمكانية استرجاع بيانات متجرك عند تغيير الهاتف.': ['أنشئ حساباً لحماية إمكانية استرجاع بيانات متجرك عند تغيير الهاتف.', 'Créez un compte pour récupérer les données de votre magasin lorsque vous changez de téléphone.', 'Create an account to restore your store data when you change phones.'],
    'تسجيل الخروج': ['تسجيل الخروج', 'Se déconnecter', 'Sign out'],
    'تسجيل الدخول': ['تسجيل الدخول', 'Se connecter', 'Sign in'],
    'إنشاء حساب': ['إنشاء حساب', 'Créer un compte', 'Create account'],
    'إنشاء حساب باستخدام Google': ['إنشاء حساب باستخدام Google', 'Créer un compte avec Google', 'Create account with Google'],
    'المتابعة باستخدام Google': ['المتابعة باستخدام Google', 'Continuer avec Google', 'Continue with Google'],
    'أو باستخدام البريد الإلكتروني': ['أو باستخدام البريد الإلكتروني', 'Ou avec une adresse e-mail', 'Or use email'],
    'اسم المتجر': ['اسم المتجر', 'Nom du magasin', 'Store name'],
    'أدخل اسم المتجر.': ['أدخل اسم المتجر.', 'Saisissez le nom du magasin.', 'Enter store name.'],
    'البريد الإلكتروني': ['البريد الإلكتروني', 'Adresse e-mail', 'Email'],
    'أدخل بريداً إلكترونياً صحيحاً.': ['أدخل بريداً إلكترونياً صحيحاً.', 'Saisissez une adresse e-mail valide.', 'Enter a valid email address.'],
    'كلمة المرور': ['كلمة المرور', 'Mot de passe', 'Password'],
    'كلمة المرور يجب أن تكون 8 أحرف على الأقل.': ['كلمة المرور يجب أن تكون 8 أحرف على الأقل.', 'Le mot de passe doit contenir au moins 8 caractères.', 'Password must be at least 8 characters.'],
    'أدخل كلمة المرور.': ['أدخل كلمة المرور.', 'Saisissez le mot de passe.', 'Enter password.'],
    'النسخ السحابي يستخدم ملف النسخة التلقائية الوحيد فقط. تبقى قاعدة البيانات المحلية هي الأساس ويعمل التطبيق دون إنترنت.': ['النسخ السحابي يستخدم ملف النسخة التلقائية الوحيد فقط. تبقى قاعدة البيانات المحلية هي الأساس ويعمل التطبيق دون إنترنت.', 'La sauvegarde cloud utilise uniquement le fichier de sauvegarde automatique. La base locale reste la référence et l’application fonctionne hors ligne.', 'Cloud backup uses only the single automatic backup file. The local database remains primary and the app works offline.'],
    'الحساب مرتبط. يرفع التطبيق ملف النسخة الاحتياطية التلقائية الوحيد إلى مساحة خاصة بحسابك بعد تحديثه، ويمكن استعادته على هاتف آخر.': ['الحساب مرتبط. يرفع التطبيق ملف النسخة الاحتياطية التلقائية الوحيد إلى مساحة خاصة بحسابك بعد تحديثه، ويمكن استعادته على هاتف آخر.', 'Compte associé. L’application téléverse le fichier de sauvegarde automatique unique vers votre espace privé après sa mise à jour. Vous pouvez le restaurer sur un autre téléphone.', 'Account linked. The app uploads the single automatic backup file to your private account space after it updates, and it can be restored on another phone.'],
    'مراجعة بيانات المتجر المستوردة': ['مراجعة بيانات المتجر المستوردة', 'Vérifier les informations du magasin importées', 'Review imported store information'],
    'ستُملأ الحقول التالية فقط. لن تُحفظ البيانات حتى تضغط زر حفظ معلومات المتجر.': ['ستُملأ الحقول التالية فقط. لن تُحفظ البيانات حتى تضغط زر حفظ معلومات المتجر.', 'Seuls les champs suivants seront remplis. Les données ne seront pas enregistrées avant d’appuyer sur Enregistrer les informations du magasin.', 'Only the following fields will be filled. Data will not be saved until you tap Save store information.'],
    'تطبيق على الحقول': ['تطبيق على الحقول', 'Appliquer aux champs', 'Apply to fields'],
    'تم ملء الحقول المستخرجة. راجعها ثم اضغط حفظ معلومات المتجر.': ['تم ملء الحقول المستخرجة. راجعها ثم اضغط حفظ معلومات المتجر.', 'Les champs extraits ont été remplis. Vérifiez-les puis enregistrez les informations du magasin.', 'Extracted fields filled. Review them, then save store information.'],
    'راجع الحقول التي تظهر عليها رسالة خطأ قبل الحفظ.': ['راجع الحقول التي تظهر عليها رسالة خطأ قبل الحفظ.', 'Vérifiez les champs signalés avant l’enregistrement.', 'Review fields showing an error before saving.'],
    'تم حفظ معلومات المتجر': ['تم حفظ معلومات المتجر', 'Informations du magasin enregistrées', 'Store information saved'],
    'تعذر قراءة الصورة': ['تعذر قراءة الصورة', 'Impossible de lire l’image', 'Could not read image'],
    'اختيار': ['اختيار', 'Choisir', 'Choose'],
    'استيراد معلومات المتجر من صورة أو Excel': ['استيراد معلومات المتجر من صورة أو Excel', 'Importer les informations du magasin depuis une image ou Excel', 'Import store information from image or Excel'],
    'استخراج البيانات ثم مراجعتها قبل الحفظ': ['استخراج البيانات ثم مراجعتها قبل الحفظ', 'Extraire les données puis les vérifier avant l’enregistrement', 'Extract data and review before saving'],
    'المعلومات الأساسية': ['المعلومات الأساسية', 'Informations générales', 'Basic information'],
    'اسم المتجر مطلوب': ['اسم المتجر مطلوب', 'Le nom du magasin est obligatoire', 'Store name is required'],
    'البيانات القانونية والبنكية (اختيارية)': ['البيانات القانونية والبنكية (اختيارية)', 'Informations légales et bancaires (facultatif)', 'Legal and bank details (optional)'],
    'الضريبة على القيمة المضافة': ['الضريبة على القيمة المضافة', 'Taxe sur la valeur ajoutée', 'Value added tax'],
    'نسبة TVA (%)': ['نسبة TVA (%)', 'Taux de TVA (%)', 'VAT rate (%)'],
    'تُضاف إلى مجموع أسعار البيع في نهاية الفاتورة. أدخل 0 إذا لم تطبق الضريبة.': ['تُضاف إلى مجموع أسعار البيع في نهاية الفاتورة. أدخل 0 إذا لم تطبق الضريبة.', 'Ajoutée au total des prix de vente à la fin de la facture. Saisissez 0 si la taxe ne s’applique pas.', 'Added to the total selling prices at the end of the invoice. Enter 0 if tax does not apply.'],
    'أدخل نسبة صحيحة بين 0 و100': ['أدخل نسبة صحيحة بين 0 و100', 'Saisissez un taux entre 0 et 100', 'Enter a rate between 0 and 100'],
    'العبارات التي تظهر في الفواتير': ['العبارات التي تظهر في الفواتير', 'Textes affichés sur les factures', 'Invoice wording'],
    'صور الفواتير': ['صور الفواتير', 'Images de facture', 'Invoice images'],
    'شعار المتجر': ['شعار المتجر', 'Logo du magasin', 'Store logo'],
    'ختم المتجر': ['ختم المتجر', 'Tampon du magasin', 'Store stamp'],
    'التوقيع': ['التوقيع', 'Signature', 'Signature'],
    'حفظ معلومات المتجر': ['حفظ معلومات المتجر', 'Enregistrer les informations du magasin', 'Save store information'],
    'تُستخدم هذه المعلومات تلقائياً في الفواتير الجديدة. الفواتير السابقة لا تتغير.': ['تُستخدم هذه المعلومات تلقائياً في الفواتير الجديدة. الفواتير السابقة لا تتغير.', 'Ces informations seront utilisées automatiquement sur les nouvelles factures. Les anciennes factures ne seront pas modifiées.', 'This information is used automatically on new invoices. Previous invoices will not change.'],
    'استيراد فواتير من Excel': ['استيراد فواتير من Excel', 'Importer des factures depuis Excel', 'Import invoices from Excel'],
    'يقرأ التطبيق جميع أوراق ملف XLSX. يمكن أن تمثل كل ورقة مورداً وفاتورته؛ اسم المورد يُقرأ من حقل المورد أو من اسم الورقة.': ['يقرأ التطبيق جميع أوراق ملف XLSX. يمكن أن تمثل كل ورقة مورداً وفاتورته؛ اسم المورد يُقرأ من حقل المورد أو من اسم الورقة.', 'L’application lit toutes les feuilles du fichier XLSX. Chaque feuille peut représenter un fournisseur et sa facture ; le nom du fournisseur est lu dans le champ fournisseur ou dans le nom de la feuille.', 'The app reads all sheets in the XLSX file. Each sheet can represent a supplier and its invoice; the supplier name is read from the supplier field or sheet name.'],
    'اختيار ملف Excel': ['اختيار ملف Excel', 'Choisir un fichier Excel', 'Choose Excel file'],
    'جارٍ فحص جميع أوراق Excel...': ['جارٍ فحص جميع أوراق Excel...', 'Analyse de toutes les feuilles Excel...', 'Checking all Excel sheets...'],
    'ستراجع كل فاتورة في نموذج الشراء قبل حفظها. لن تُحفظ البيانات من هذه الشاشة مباشرة.': ['ستراجع كل فاتورة في نموذج الشراء قبل حفظها. لن تُحفظ البيانات من هذه الشاشة مباشرة.', 'Chaque facture sera vérifiée dans le formulaire d’achat avant l’enregistrement. Les données ne sont pas enregistrées directement depuis cet écran.', 'Each invoice will be reviewed in the purchase form before saving. Data is not saved directly from this screen.'],
    'متابعة مراجعة الفواتير': ['متابعة مراجعة الفواتير', 'Continuer la vérification des factures', 'Continue reviewing invoices'],
    'استيراد فاتورة من صورة': ['استيراد فاتورة من صورة', 'Importer une facture depuis une image', 'Import invoice from image'],
    'صوّر الفاتورة أو اختر صورة محفوظة. تتم القراءة على الهاتف دون إرسال الصورة إلى خادم خارجي.': ['صوّر الفاتورة أو اختر صورة محفوظة. تتم القراءة على الهاتف دون إرسال الصورة إلى خادم خارجي.', 'Photographiez la facture ou choisissez une image enregistrée. La lecture se fait sur le téléphone sans envoyer l’image à un serveur externe.', 'Take a photo of the invoice or choose a saved image. Reading happens on the phone without sending the image to an external server.'],
    'تصوير': ['تصوير', 'Prendre une photo', 'Take photo'],
    'من المعرض': ['من المعرض', 'Depuis la galerie', 'From gallery'],
    'جارٍ قراءة الفاتورة...': ['جارٍ قراءة الفاتورة...', 'Lecture de la facture...', 'Reading invoice...'],
    'بيانات المورد المستخرجة — راجعها قبل تحديث الملف': ['بيانات المورد المستخرجة — راجعها قبل تحديث الملف', 'Informations du fournisseur extraites — vérifiez avant mise à jour', 'Extracted supplier details — review before updating'],
    'اسم المورد': ['اسم المورد', 'Nom du fournisseur', 'Supplier name'],
    'رقم الهاتف': ['رقم الهاتف', 'Numéro de téléphone', 'Phone number'],
    'الرقم الجبائي NIF': ['الرقم الجبائي NIF', 'Identifiant fiscal NIF', 'Tax ID NIF'],
    'السجل التجاري RC': ['السجل التجاري RC', 'Registre du commerce RC', 'Commercial register RC'],
    'رقم الفاتورة المستخرج (قابل للتعديل)': ['رقم الفاتورة المستخرج (قابل للتعديل)', 'Numéro de facture extrait (modifiable)', 'Extracted invoice number (editable)'],
    'الأصناف المقترحة — راجع كل قيمة': ['الأصناف المقترحة — راجع كل قيمة', 'Articles proposés — vérifiez chaque valeur', 'Suggested items — review each value'],
    'إضافة صنف': ['إضافة صنف', 'Ajouter un article', 'Add item'],
    'لم يتم التعرف على أسطر المنتجات بوضوح. يمكنك إضافتها يدوياً.': ['لم يتم التعرف على أسطر المنتجات بوضوح. يمكنك إضافتها يدوياً.', 'Les lignes de produits n’ont pas été reconnues clairement. Vous pouvez les ajouter manuellement.', 'Product lines were not recognized clearly. You can add them manually.'],
    'اسم الصنف': ['اسم الصنف', 'Nom de l’article', 'Item name'],
    'تحقق من الكمية والسعر والإجمالي قبل الحفظ': ['تحقق من الكمية والسعر والإجمالي قبل الحفظ', 'Vérifiez la quantité, le prix et le total avant l’enregistrement', 'Check quantity, price, and total before saving'],
    'عرض النص الكامل المستخرج': ['عرض النص الكامل المستخرج', 'Afficher tout le texte extrait', 'Show full extracted text'],
    'النص المقروء من الفاتورة': ['النص المقروء من الفاتورة', 'Texte lu depuis la facture', 'Text read from invoice'],
    'مراجعة الفاتورة في نموذج الشراء': ['مراجعة الفاتورة في نموذج الشراء', 'Vérifier la facture dans le formulaire d’achat', 'Review invoice in purchase form'],
    'استيراد معلومات المتجر': ['استيراد معلومات المتجر', 'Importer les informations du magasin', 'Import store information'],
    'استخرج بيانات متجرك من صورة أو ملف Excel. القراءة تتم على الهاتف، ولا يتم حفظ أي معلومة قبل مراجعتها والضغط على حفظ معلومات المتجر.': ['استخرج بيانات متجرك من صورة أو ملف Excel. القراءة تتم على الهاتف، ولا يتم حفظ أي معلومة قبل مراجعتها والضغط على حفظ معلومات المتجر.', 'Extrayez les informations du magasin depuis une image ou un fichier Excel. La lecture se fait sur le téléphone ; rien n’est enregistré avant vérification et validation.', 'Extract store details from an image or Excel file. Reading happens on the phone; nothing is saved until reviewed and confirmed.'],
    'استيراد ملف Excel (.xlsx)': ['استيراد ملف Excel (.xlsx)', 'Importer un fichier Excel (.xlsx)', 'Import Excel file (.xlsx)'],
    'جارٍ استخراج البيانات...': ['جارٍ استخراج البيانات...', 'Extraction des données...', 'Extracting data...'],
    'راجع البيانات وعدّلها قبل المتابعة': ['راجع البيانات وعدّلها قبل المتابعة', 'Vérifiez et modifiez les données avant de continuer', 'Review and edit data before continuing'],
    'اعتماد البيانات ومراجعتها في صفحة المتجر': ['اعتماد البيانات ومراجعتها في صفحة المتجر', 'Valider les données et les vérifier sur la page du magasin', 'Apply data and review on store page'],
    'عرض النص المستخرج من الصورة': ['عرض النص المستخرج من الصورة', 'Afficher le texte extrait de l’image', 'View text extracted from image'],
    'استيراد بيانات الموردين': ['استيراد بيانات الموردين', 'Importer les données des fournisseurs', 'Import supplier data'],
    'استيراد معلومات الموردين مثل معلومات المتجر': ['استيراد معلومات الموردين مثل معلومات المتجر', 'Importer les informations des fournisseurs comme celles du magasin', 'Import supplier information like store information'],
    'الصورة لمورد واحد في كل مرة، وExcel لمورد واحد أو قائمة موردين كاملة. راجع البيانات قبل الحفظ.': ['الصورة لمورد واحد في كل مرة، وExcel لمورد واحد أو قائمة موردين كاملة. راجع البيانات قبل الحفظ.', 'Une image à la fois pour un fournisseur ; Excel pour un fournisseur ou une liste complète. Vérifiez les données avant l’enregistrement.', 'One supplier per image; Excel can contain one supplier or a full list. Review before saving.'],
    'تصوير بيانات مورد': ['تصوير بيانات مورد', 'Photographier les données du fournisseur', 'Capture supplier details'],
    'اختيار صورة من المعرض': ['اختيار صورة من المعرض', 'Choisir une image de la galerie', 'Choose image from gallery'],
    'استيراد قائمة من Excel': ['استيراد قائمة من Excel', 'Importer une liste depuis Excel', 'Import list from Excel'],
    'الموردون المكتشفون: ': ['الموردون المكتشفون: ', 'Fournisseurs détectés : ', 'Suppliers detected: '],
    'مراجعة وحفظ ': ['مراجعة وحفظ ', 'Vérifier et enregistrer ', 'Review and save '],
    'مورد': ['مورد', 'Fournisseur', 'Supplier'],
    'تعديل العملية': ['تعديل العملية', 'Modifier l’opération', 'Edit transaction'],
    'تسجيل دين جديد': ['تسجيل دين جديد', 'Enregistrer une nouvelle dette', 'Record new debt'],
    'تسجيل دفعة': ['تسجيل دفعة', 'Enregistrer un paiement', 'Record payment'],
    'ملاحظة (اختياري)': ['ملاحظة (اختياري)', 'Remarque (facultatif)', 'Note (optional)'],
    'أدخل مبلغاً صحيحاً أكبر من صفر': ['أدخل مبلغاً صحيحاً أكبر من صفر', 'Saisissez un montant supérieur à zéro', 'Enter an amount greater than zero'],
    'حذف العملية؟': ['حذف العملية؟', 'Supprimer l’opération ?', 'Delete transaction?'],
    'سيتم تحديث رصيد الزبون بعد الحذف.': ['سيتم تحديث رصيد الزبون بعد الحذف.', 'Le solde du client sera mis à jour après la suppression.', 'The customer balance will update after deletion.'],
    'أضف رقم هاتف الزبون أولاً': ['أضف رقم هاتف الزبون أولاً', 'Ajoutez d’abord le numéro de téléphone du client', 'Add the customer\'s phone number first'],
    'تعذر فتح واتساب': ['تعذر فتح واتساب', 'Impossible d’ouvrir WhatsApp', 'Could not open WhatsApp'],
    'حذف الزبون؟': ['حذف الزبون؟', 'Supprimer le client ?', 'Delete customer?'],
    'سيتم حذف الزبون وجميع عملياته نهائياً.': ['سيتم حذف الزبون وجميع عملياته نهائياً.', 'Le client et toutes ses opérations seront supprimés définitivement.', 'The customer and all transactions will be permanently deleted.'],
    'حذف نهائياً': ['حذف نهائياً', 'Supprimer définitivement', 'Delete permanently'],
    'الزبون غير موجود': ['الزبون غير موجود', 'Client introuvable', 'Customer not found'],
    'تصدير كشف الحساب PDF': ['تصدير كشف الحساب PDF', 'Exporter le relevé PDF', 'Export account statement PDF'],
    'تذكير واتساب': ['تذكير واتساب', 'Rappel WhatsApp', 'WhatsApp reminder'],
    'تسجيل دين': ['تسجيل دين', 'Enregistrer une dette', 'Record debt'],
    'الرصيد الحالي': ['الرصيد الحالي', 'Solde actuel', 'Current balance'],
    'سجل العمليات': ['سجل العمليات', 'Historique des opérations', 'Transaction history'],
    'لا توجد عمليات مسجلة بعد': ['لا توجد عمليات مسجلة بعد', 'Aucune opération enregistrée', 'No transactions recorded yet'],
    'دين': ['دين', 'Dette', 'Debt'],
    'دفعة': ['دفعة', 'Paiement', 'Payment'],
    'اضغط على العملية لتعديلها، أو اضغط مطولاً لحذفها.': ['اضغط على العملية لتعديلها، أو اضغط مطولاً لحذفها.', 'Touchez une opération pour la modifier, ou maintenez pour la supprimer.', 'Tap a transaction to edit it, or long-press to delete it.'],
    'تعذر تحميل البيانات: ': ['تعذر تحميل البيانات: ', 'Impossible de charger les données : ', 'Could not load data: '],
    'غير مسجل.': ['غير مسجل.', 'non enregistré.', 'not registered.'],
    'باركود غير مسجل': ['باركود غير مسجل', 'Code-barres non enregistré', 'Unregistered barcode'],
    'هل تريد إضافة منتج جديد وربط هذا الباركود به الآن؟': ['هل تريد إضافة منتج جديد وربط هذا الباركود به الآن؟', 'Voulez-vous ajouter un produit et associer ce code-barres maintenant ?', 'Add a new product and link this barcode now?'],
    'تجاهل': ['تجاهل', 'Ignorer', 'Ignore'],
    'أدخل كمية صحيحة لا تتجاوز المتوفر (': ['أدخل كمية صحيحة لا تتجاوز المتوفر (', 'Saisissez une quantité valide ne dépassant pas le stock disponible (', 'Enter a valid quantity not exceeding available stock ('],
    'اسم المنتج *': ['اسم المنتج *', 'Nom du produit *', 'Product name *'],
    'سعر الشراء': ['سعر الشراء', 'Prix d’achat', 'Purchase price'],
    'سعر البيع *': ['سعر البيع *', 'Prix de vente *', 'Selling price *'],
    'الكمية الافتتاحية': ['الكمية الافتتاحية', 'Quantité initiale', 'Opening quantity'],
    'الباركود المرتبط': ['الباركود المرتبط', 'Code-barres associé', 'Linked barcode'],
    'أدخل كمية وسعر وحدة صحيحين': ['أدخل كمية وسعر وحدة صحيحين', 'Saisissez une quantité et un prix unitaire valides', 'Enter a valid quantity and unit price'],
    'أدخل مبلغاً مدفوعاً صحيحاً': ['أدخل مبلغاً مدفوعاً صحيحاً', 'Saisissez un montant payé valide', 'Enter a valid payment amount'],
    'فاتورة بيع جديدة': ['فاتورة بيع جديدة', 'Nouvelle facture de vente', 'New sales invoice'],
    'مسح باركود المنتج': ['مسح باركود المنتج', 'Scanner le code-barres du produit', 'Scan product barcode'],
    'أضف منتجات إلى المخزون أولاً': ['أضف منتجات إلى المخزون أولاً', 'Ajoutez d’abord des produits au stock', 'Add products to inventory first'],
    'إضافة المنتجات': ['إضافة المنتجات', 'Ajouter des produits', 'Add products'],
    'المنتج': ['المنتج', 'Produit', 'Product'],
    'سعر الوحدة': ['سعر الوحدة', 'Prix unitaire', 'Unit price'],
    'محتويات الفاتورة': ['محتويات الفاتورة', 'Contenu de la facture', 'Invoice contents'],
    'لم تتم إضافة منتجات بعد': ['لم تتم إضافة منتجات بعد', 'Aucun produit ajouté', 'No products added yet'],
    'حذف المنتج': ['حذف المنتج', 'Supprimer le produit', 'Remove product'],
    'بيانات الدفع': ['بيانات الدفع', 'Informations de paiement', 'Payment details'],
    'الزبون (اختياري)': ['الزبون (اختياري)', 'Client (facultatif)', 'Customer (optional)'],
    'بيع نقدي / بدون زبون': ['بيع نقدي / بدون زبون', 'Vente au comptant / sans client', 'Cash sale / no customer'],
    'المبلغ المدفوع': ['المبلغ المدفوع', 'Montant payé', 'Amount paid'],
    'تأكيد البيع وحفظ الفاتورة': ['تأكيد البيع وحفظ الفاتورة', 'Confirmer la vente et enregistrer la facture', 'Confirm sale and save invoice'],
    'جارٍ تسجيل البيع...': ['جارٍ تسجيل البيع...', 'Enregistrement de la vente...', 'Recording sale...'],
    'اختر الصنف حسب سعر البيع': ['اختر الصنف حسب سعر البيع', 'Choisir l’article selon le prix de vente', 'Choose item by selling price'],
    'سعر البيع: ': ['سعر البيع: ', 'Prix de vente : ', 'Selling price: '],
    'إضافة صنف جديد بسعر مختلف': ['إضافة صنف جديد بسعر مختلف', 'Ajouter un nouvel article avec un prix différent', 'Add new item with a different price'],
    'تاريخ انتهاء الصلاحية': ['تاريخ انتهاء الصلاحية', 'Date d’expiration', 'Expiry date'],
    'أدخل اسم الصنف الجديد': ['أدخل اسم الصنف الجديد', 'Saisissez le nom du nouvel article', 'Enter the new item name'],
    'أدخل قيمة صحيحة': ['أدخل قيمة صحيحة', 'Saisissez une valeur valide', 'Enter a valid value'],
    'الصنف ': ['الصنف ', 'Article ', 'Item '],
    'اختيار صنف أو إضافة صنف جديد': ['اختيار صنف أو إضافة صنف جديد', 'Choisir ou ajouter un article', 'Select or add an item'],
    '+ صنف جديد': ['+ صنف جديد', '+ Nouvel article', '+ New item'],
    'اسم الصنف الجديد *': ['اسم الصنف الجديد *', 'Nom du nouvel article *', 'New item name *'],
    'سعر البيع (اختياري)': ['سعر البيع (اختياري)', 'Prix de vente (facultatif)', 'Selling price (optional)'],
    'الكمية *': ['الكمية *', 'Quantité *', 'Quantity *'],
    'سعر الشراء للوحدة *': ['سعر الشراء للوحدة *', 'Prix d’achat unitaire *', 'Unit purchase price *'],
    'الباركود (اختياري)': ['الباركود (اختياري)', 'Code-barres (facultatif)', 'Barcode (optional)'],
    'مسح الباركود بالكاميرا': ['مسح الباركود بالكاميرا', 'Scanner le code-barres avec la caméra', 'Scan barcode with camera'],
    'تحديد تاريخ الصلاحية (اختياري)': ['تحديد تاريخ الصلاحية (اختياري)', 'Définir la date d’expiration (facultatif)', 'Set expiry date (optional)'],
    'فاتورة شراء جديدة': ['فاتورة شراء جديدة', 'Nouvelle facture d’achat', 'New purchase invoice'],
    'تعذر تحميل الأصناف': ['تعذر تحميل الأصناف', 'Impossible de charger les articles', 'Could not load items'],
    'رقم الفاتورة (اختياري)': ['رقم الفاتورة (اختياري)', 'Numéro de facture (facultatif)', 'Invoice number (optional)'],
    'تُسجّل الفاتورة غير مخلصة، ويتم تسديدها لاحقاً من قسم المصاريف.': ['تُسجّل الفاتورة غير مخلصة، ويتم تسديدها لاحقاً من قسم المصاريف.', 'La facture est enregistrée comme impayée et sera réglée ultérieurement dans la section Dépenses.', 'The invoice is recorded as unpaid and can be settled later in Expenses.'],
    'إضافة صنف آخر': ['إضافة صنف آخر', 'Ajouter un autre article', 'Add another item'],
    'حفظ فاتورة الشراء': ['حفظ فاتورة الشراء', 'Enregistrer la facture d’achat', 'Save purchase invoice'],
    'أدخل كمية مرتجعة واحدة على الأقل': ['أدخل كمية مرتجعة واحدة على الأقل', 'Saisissez au moins une quantité à retourner', 'Enter at least one return quantity'],
    'مرتجع إلى المورد': ['مرتجع إلى المورد', 'Retour au fournisseur', 'Return to supplier'],
    'لا توجد فواتير شراء لهذا المورد': ['لا توجد فواتير شراء لهذا المورد', 'Aucune facture d’achat pour ce fournisseur', 'No purchase invoices for this supplier'],
    'فاتورة الشراء الأصلية': ['فاتورة الشراء الأصلية', 'Facture d’achat d’origine', 'Original purchase invoice'],
    'سبب المرتجع': ['سبب المرتجع', 'Motif du retour', 'Return reason'],
    'تالف': ['تالف', 'Endommagé', 'Damaged'],
    'منتهي الصلاحية': ['منتهي الصلاحية', 'Expiré', 'Expired'],
    'خطأ في الطلب': ['خطأ في الطلب', 'Erreur de commande', 'Order error'],
    'سبب آخر': ['سبب آخر', 'Autre motif', 'Other reason'],
    'الأصناف والكميات المرتجعة': ['الأصناف والكميات المرتجعة', 'Articles et quantités retournés', 'Returned items and quantities'],
    'لا توجد أصناف في الفاتورة المحددة': ['لا توجد أصناف في الفاتورة المحددة', 'Aucun article dans la facture sélectionnée', 'No items in selected invoice'],
    'لا توجد كمية متبقية من هذا الصنف في الدفعات المرتبطة بالفاتورة': ['لا توجد كمية متبقية من هذا الصنف في الدفعات المرتبطة بالفاتورة', 'Aucune quantité restante pour cet article dans les lots liés à la facture', 'No remaining quantity for this item in invoice batches'],
    'دفعة المخزون': ['دفعة المخزون', 'Lot de stock', 'Inventory batch'],
    'الكمية المرتجعة': ['الكمية المرتجعة', 'Quantité retournée', 'Return quantity'],
    'تسوية قيمة المرتجع': ['تسوية قيمة المرتجع', 'Règlement du montant retourné', 'Return amount settlement'],
    'يُخصم المرتجع أولاً من مستحقات الفاتورة الأصلية إن وُجدت. وتُسوّى أي زيادة بالطريقة المحددة أدناه.': ['يُخصم المرتجع أولاً من مستحقات الفاتورة الأصلية إن وُجدت. وتُسوّى أي زيادة بالطريقة المحددة أدناه.', 'Le retour est d’abord déduit du montant dû sur la facture d’origine, le cas échéant. Tout excédent est réglé selon la méthode ci-dessous.', 'The return is first deducted from the original invoice balance, if any. Any excess is settled using the method below.'],
    'طريقة تسوية المبلغ': ['طريقة تسوية المبلغ', 'Mode de règlement', 'Settlement method'],
    'استرداد نقدي من المورد': ['استرداد نقدي من المورد', 'Remboursement en espèces du fournisseur', 'Cash refund from supplier'],
    'خصم من فاتورة شراء لاحقة': ['خصم من فاتورة شراء لاحقة', 'Déduction d’une prochaine facture d’achat', 'Deduct from a future purchase invoice'],
    'الفاتورة اللاحقة لتطبيق الخصم': ['الفاتورة اللاحقة لتطبيق الخصم', 'Facture ultérieure à déduire', 'Future invoice for deduction'],
    'تأكيد المرتجع': ['تأكيد المرتجع', 'Confirmer le retour', 'Confirm return'],
    'تعديل رقم الفاتورة': ['تعديل رقم الفاتورة', 'Modifier le numéro de facture', 'Edit invoice number'],
    'رقم الفاتورة': ['رقم الفاتورة', 'Numéro de facture', 'Invoice number'],
    'تعذر إنشاء ملف PDF: ': ['تعذر إنشاء ملف PDF: ', 'Impossible de créer le PDF : ', 'Could not create PDF: '],
    'تفاصيل المرتجع': ['تفاصيل المرتجع', 'Détails du retour', 'Return details'],
    'تفاصيل فاتورة الشراء': ['تفاصيل فاتورة الشراء', 'Détails de la facture d’achat', 'Purchase invoice details'],
    'مشاركة PDF': ['مشاركة PDF', 'Partager le PDF', 'Share PDF'],
    'تعذر تحميل تفاصيل المستند': ['تعذر تحميل تفاصيل المستند', 'Impossible de charger les détails du document', 'Could not load document details'],
    'المورد': ['المورد', 'Fournisseur', 'Supplier'],
    'سبب الإرجاع': ['سبب الإرجاع', 'Motif du retour', 'Return reason'],
    'طريقة التسوية': ['طريقة التسوية', 'Mode de règlement', 'Settlement method'],
    'خصم من فاتورة لاحقة': ['خصم من فاتورة لاحقة', 'Déduction sur une facture ultérieure', 'Deduct from a later invoice'],
    'حالة التسوية': ['حالة التسوية', 'État du règlement', 'Settlement status'],
    'مكتملة': ['مكتملة', 'Terminé', 'Complete'],
    'جزئية / غير مكتملة': ['جزئية / غير مكتملة', 'Partiel / incomplet', 'Partial / incomplete'],
    'ملاحظات': ['ملاحظات', 'Remarques', 'Notes'],
    'حالة الدفع': ['حالة الدفع', 'État du paiement', 'Payment status'],
    'خصم المرتجعات': ['خصم المرتجعات', 'Déduction des retours', 'Returns deduction'],
    'قيمة المرتجع': ['قيمة المرتجع', 'Montant du retour', 'Return amount'],
    'إجمالي الفاتورة': ['إجمالي الفاتورة', 'Total de la facture', 'Invoice total'],
    'الأصناف المرتجعة': ['الأصناف المرتجعة', 'Articles retournés', 'Returned items'],
    'الأصناف المطلوبة': ['الأصناف المطلوبة', 'Articles commandés', 'Purchased items'],
    'لا توجد أصناف مسجلة': ['لا توجد أصناف مسجلة', 'Aucun article enregistré', 'No items recorded'],
    'صنف': ['صنف', 'Article', 'Item'],
    'الكمية: ': ['الكمية: ', 'Quantité : ', 'Quantity: '],
    ' • سعر الشراء: ': [' • سعر الشراء: ', ' • Prix d’achat : ', ' • Purchase price: '],
    'الصلاحية: ': ['الصلاحية: ', 'Expiration : ', 'Expiry: '],
    'دفعات الفاتورة': ['دفعات الفاتورة', 'Lots de la facture', 'Invoice batches'],
    'المبلغ المسترد نقداً': ['المبلغ المسترد نقداً', 'Montant remboursé en espèces', 'Cash refund amount'],
    'تفاصيل الخصومات من الفواتير': ['تفاصيل الخصومات من الفواتير', 'Détails des déductions sur factures', 'Invoice deduction details'],
    'فتح / طباعة PDF': ['فتح / طباعة PDF', 'Ouvrir / imprimer le PDF', 'Open / print PDF'],
    'تصدير ومشاركة PDF': ['تصدير ومشاركة PDF', 'Exporter et partager le PDF', 'Export and share PDF'],
    'مسح منتجات الفاتورة': ['مسح منتجات الفاتورة', 'Scanner les articles de la facture', 'Scan invoice items'],
    'إنهاء (': ['إنهاء (', 'Terminer (', 'Finish ('],
    'وجّه الكاميرا نحو الباركود حتى يتم التقاطه تلقائياً': ['وجّه الكاميرا نحو الباركود حتى يتم التقاطه تلقائياً', 'Pointez la caméra vers le code-barres pour le scanner automatiquement', 'Point the camera at the barcode to scan it automatically'],
    'التقارير الشهرية وكشف PDF': ['التقارير الشهرية وكشف PDF', 'Rapports mensuels et relevés PDF', 'Monthly reports and PDF statements'],
    'لغة الهاتف': ['لغة الهاتف', 'Langue du téléphone', 'Phone language'],
    'اختر العربية أو الفرنسية أو الإنجليزية، أو اتبع لغة الهاتف': ['اختر العربية أو الفرنسية أو الإنجليزية، أو اتبع لغة الهاتف', 'Choisissez l’arabe, le français ou l’anglais, ou suivez la langue du téléphone', 'Choose Arabic, French or English, or follow the phone language'],
    'بيانات المتجر والشعار والختم والتوقيع للفواتير': ['بيانات المتجر والشعار والختم والتوقيع للفواتير', 'Données du magasin, logo, tampon et signature pour les factures', 'Store details, logo, stamp and signature for invoices'],
    'إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً': ['إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً', 'Créez un compte ou connectez-vous pour restaurer les données du magasin plus tard', 'Create an account or sign in to restore store data later'],
    'النسخ الاحتياطي والحفظ': ['النسخ الاحتياطي والحفظ', 'Sauvegarde et enregistrement', 'Backup & save'],
    'النسخة التلقائية، الحفظ خارج التطبيق، الرفع السحابي والاسترجاع في مكان واحد': ['النسخة التلقائية، الحفظ خارج التطبيق، الرفع السحابي والاسترجاع في مكان واحد', 'Sauvegarde automatique, enregistrement externe, envoi cloud et restauration au même endroit', 'Automatic backup, saving outside the app, cloud upload and restore in one place'],
    'حسابات الزبائن': ['حسابات الزبائن', 'Comptes clients', 'Customer accounts'],
    'الزبون': ['الزبون', 'Client', 'Customer'],
    'الرصيد (دج)': ['الرصيد (دج)', 'Solde (DA)', 'Balance'],
    'تعذر إنشاء ملف Excel': ['تعذر إنشاء ملف Excel', 'Impossible de créer le fichier Excel', 'Could not create Excel file'],
    'تقرير حسابات الزبائن - دفتر المحل': ['تقرير حسابات الزبائن - دفتر المحل', 'Rapport des comptes clients - Daftar Almahal', 'Customer accounts report - Daftar Almahal'],
    'تصدير حسابات الزبائن إلى Excel': ['تصدير حسابات الزبائن إلى Excel', 'Exporter les comptes clients vers Excel', 'Export customer accounts to Excel'],
    'إنشاء ملف XLSX قابل للفتح والتعديل': ['إنشاء ملف XLSX قابل للفتح والتعديل', 'Créer un fichier XLSX modifiable', 'Create an editable XLSX file'],
    'عرض حركة الديون والدفعات وتصدير تقرير شهري': ['عرض حركة الديون والدفعات وتصدير تقرير شهري', 'Consulter les dettes et paiements et exporter un rapport mensuel', 'View debts and payments and export a monthly report'],
    'مدة التنبيه قبل انتهاء الصلاحية': ['مدة التنبيه قبل انتهاء الصلاحية', 'Délai d’alerte avant expiration', 'Alert period before expiry'],
    'تحديد عدد الأيام لعرض المنتجات القريبة من الانتهاء في الرئيسية والمخزون': ['تحديد عدد الأيام لعرض المنتجات القريبة من الانتهاء في الرئيسية والمخزون', 'Définir le nombre de jours pour afficher les produits proches de l’expiration sur l’accueil et dans le stock', 'Set how many days ahead to show near-expiry products on Home and Inventory'],
    'إشعار يومي بالصلاحية': ['إشعار يومي بالصلاحية', 'Notification quotidienne d’expiration', 'Daily expiry notification'],
    'مفعّل - مدة التنبيه {n} يوم': ['مفعّل - مدة التنبيه {n} يوم', 'Activée - alerte {n} jours avant', 'Enabled - alert {n} days ahead'],
    'متوقف': ['متوقف', 'Désactivée', 'Off'],
    'تعيين أو تغيير رمز PIN': ['تعيين أو تغيير رمز PIN', 'Définir ou changer le code PIN', 'Set or change PIN'],
    'قفل التطبيق عند فتحه من جديد': ['قفل التطبيق عند فتحه من جديد', 'Verrouiller l’application à chaque ouverture', 'Lock the app each time it opens'],
    'إلغاء رمز PIN': ['إلغاء رمز PIN', 'Supprimer le code PIN', 'Remove PIN'],
    'ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.': ['ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.', 'Remarque : conservez une sauvegarde en lieu sûr. La restauration remplace les données actuelles.', 'Note: keep a backup in a safe place. Restoring replaces the current data.'],
    'تنبيه صلاحية المنتجات': ['تنبيه صلاحية المنتجات', 'Alerte d’expiration des produits', 'Product expiry alert'],
    'عدد الأيام قبل انتهاء الصلاحية': ['عدد الأيام قبل انتهاء الصلاحية', 'Nombre de jours avant l’expiration', 'Days before expiry'],
    'مثال: 30 يوماً للتنبيه قبل الانتهاء': ['مثال: 30 يوماً للتنبيه قبل الانتهاء', 'Exemple : 30 jours avant l’expiration', 'Example: 30 days before expiry'],
    'تم ضبط تنبيه الصلاحية قبل {n} يوم': ['تم ضبط تنبيه الصلاحية قبل {n} يوم', 'Alerte d’expiration réglée à {n} jours', 'Expiry alert set to {n} days'],
    'تعيين رمز PIN': ['تعيين رمز PIN', 'Définir le code PIN', 'Set PIN'],
    'رمز من 4 إلى 6 أرقام': ['رمز من 4 إلى 6 أرقام', 'Code de 4 à 6 chiffres', '4 to 6 digit code'],
    'تأكيد الرمز': ['تأكيد الرمز', 'Confirmer le code', 'Confirm code'],
    'تأكد من إدخال 4 إلى 6 أرقام متطابقة': ['تأكد من إدخال 4 إلى 6 أرقام متطابقة', 'Saisissez 4 à 6 chiffres identiques dans les deux champs', 'Enter 4 to 6 matching digits'],
    'تم تعيين رمز PIN. سيُطلب عند فتح التطبيق مجدداً.': ['تم تعيين رمز PIN. سيُطلب عند فتح التطبيق مجدداً.', 'Code PIN défini. Il sera demandé à la prochaine ouverture de l’application.', 'PIN set. It will be required the next time the app opens.'],
    'تم إلغاء رمز PIN': ['تم إلغاء رمز PIN', 'Code PIN supprimé', 'PIN removed'],
    'تأكيد رمز PIN': ['تأكيد رمز PIN', 'Confirmer le code PIN', 'Confirm PIN'],
    'أدخل رمز PIN للمتابعة': ['أدخل رمز PIN للمتابعة', 'Saisissez le code PIN pour continuer', 'Enter your PIN to continue'],
    'محاولات كثيرة. أعد المحاولة بعد {n} ثانية.': ['محاولات كثيرة. أعد المحاولة بعد {n} ثانية.', 'Trop de tentatives. Réessayez dans {n} secondes.', 'Too many attempts. Try again in {n} seconds.'],
    'رمز PIN غير صحيح.': ['رمز PIN غير صحيح.', 'Code PIN incorrect.', 'Incorrect PIN.'],
    'رمز PIN غير صحيح. أوقفنا المحاولات لمدة {n} ثانية.': ['رمز PIN غير صحيح. أوقفنا المحاولات لمدة {n} ثانية.', 'Code PIN incorrect. Nouvelles tentatives bloquées pendant {n} secondes.', 'Incorrect PIN. Attempts are paused for {n} seconds.'],
    'تعذرت العملية: {e}': ['تعذرت العملية: {e}', 'Échec de l’opération : {e}', 'Operation failed: {e}'],
    'الحفظ والمشاركة': ['الحفظ والمشاركة', 'Enregistrer et partager', 'Save & share'],
    'السحابة': ['السحابة', 'Cloud', 'Cloud'],
    'الاسترجاع': ['الاسترجاع', 'Restauration', 'Restore'],
    'النسخة التلقائية موجودة': ['النسخة التلقائية موجودة', 'Sauvegarde automatique disponible', 'Automatic backup available'],
    'لم تُنشأ نسخة تلقائية بعد': ['لم تُنشأ نسخة تلقائية بعد', 'Aucune sauvegarde automatique pour le moment', 'No automatic backup yet'],
    'جارٍ فحص النسخة...': ['جارٍ فحص النسخة...', 'Vérification de la sauvegarde...', 'Checking backup...'],
    'الحجم': ['الحجم', 'Taille', 'Size'],
    'آخر نسخة': ['آخر نسخة', 'Dernière sauvegarde', 'Last backup'],
    'غير معروف': ['غير معروف', 'Inconnu', 'Unknown'],
    'المسار الداخلي': ['المسار الداخلي', 'Chemin interne', 'Internal path'],
    'سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.': ['سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.', 'L’application créera la sauvegarde dans son espace de données après l’initialisation de la base.', 'The app will create the backup in its data space after the database is initialized.'],
    'بايت': ['بايت', 'o', 'B'],
    'كيلوبايت': ['كيلوبايت', 'Ko', 'KB'],
    'ميغابايت': ['ميغابايت', 'Mo', 'MB'],
    'لم يُسجّل رفع ناجح من هذا الهاتف بعد.': ['لم يُسجّل رفع ناجح من هذا الهاتف بعد.', 'Aucun envoi réussi enregistré depuis ce téléphone.', 'No successful upload recorded from this phone yet.'],
    'آخر رفع ناجح': ['آخر رفع ناجح', 'Dernier envoi réussi', 'Last successful upload'],
    'حفظ / مشاركة النسخة التلقائية خارج التطبيق': ['حفظ / مشاركة النسخة التلقائية خارج التطبيق', 'Enregistrer / partager la sauvegarde automatique hors de l’application', 'Save / share the automatic backup outside the app'],
    'انسخ النسخة إلى التنزيلات أو Google Drive عبر نافذة المشاركة، دون نقل أو حذف النسخة الأصلية.': ['انسخ النسخة إلى التنزيلات أو Google Drive عبر نافذة المشاركة، دون نقل أو حذف النسخة الأصلية.', 'Copiez la sauvegarde vers Téléchargements ou Google Drive via la fenêtre de partage, sans déplacer ni supprimer l’originale.', 'Copy the backup to Downloads or Google Drive via the share sheet, without moving or deleting the original.'],
    'إنشاء نسخة احتياطية يدوية': ['إنشاء نسخة احتياطية يدوية', 'Créer une sauvegarde manuelle', 'Create a manual backup'],
    'تصدير نسخة JSON مستقلة يمكنك حفظها في مكان تختاره': ['تصدير نسخة JSON مستقلة يمكنك حفظها في مكان تختاره', 'Exporter un fichier JSON indépendant à enregistrer où vous voulez', 'Export a standalone JSON file you can save anywhere you choose'],
    'يرفع ملف JSON التلقائي نفسه ويستبدل النسخة السابقة بعد نجاح الرفع والتحقق.': ['يرفع ملف JSON التلقائي نفسه ويستبدل النسخة السابقة بعد نجاح الرفع والتحقق.', 'Envoie le même fichier JSON automatique et remplace la version précédente après un envoi vérifié.', 'Uploads the same automatic JSON file and replaces the previous copy after a verified upload.'],
    'يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.': ['يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.', 'Nécessite la confirmation du PIN et votre accord avant de remplacer les données du téléphone.', 'Requires PIN confirmation and your approval before replacing phone data.'],
    'استرجاع نسخة احتياطية': ['استرجاع نسخة احتياطية', 'Restaurer une sauvegarde', 'Restore a backup'],
    'استيراد ملف JSON محفوظ سابقاً': ['استيراد ملف JSON محفوظ سابقاً', 'Importer un fichier JSON enregistré précédemment', 'Import a previously saved JSON file'],
    'استرجاع النسخة الاحتياطية؟': ['استرجاع النسخة الاحتياطية؟', 'Restaurer la sauvegarde ?', 'Restore backup?'],
    'سيتم استبدال بيانات التطبيق الحالية بالبيانات الموجودة في الملف. يُنصح بإنشاء نسخة احتياطية أولاً.': ['سيتم استبدال بيانات التطبيق الحالية بالبيانات الموجودة في الملف. يُنصح بإنشاء نسخة احتياطية أولاً.', 'Les données actuelles de l’application seront remplacées par celles du fichier. Il est conseillé de créer d’abord une sauvegarde.', 'The current app data will be replaced by the data in the file. Creating a backup first is recommended.'],
    'استرجاع النسخة السحابية؟': ['استرجاع النسخة السحابية؟', 'Restaurer la sauvegarde cloud ?', 'Restore cloud backup?'],
    'سيتم استبدال بيانات هذا الهاتف بمحتوى ملف النسخة التلقائية المحفوظ في حسابك. ستُنشأ نسخة أمان محلية قبل الاستبدال.': ['سيتم استبدال بيانات هذا الهاتف بمحتوى ملف النسخة التلقائية المحفوظ في حسابك. ستُنشأ نسخة أمان محلية قبل الاستبدال.', 'Les données de ce téléphone seront remplacées par le fichier de sauvegarde automatique de votre compte. Une copie de sécurité locale sera créée avant le remplacement.', 'This phone’s data will be replaced by the automatic backup file saved in your account. A local safety copy is created before replacing.'],
    'تم استرجاع البيانات بنجاح': ['تم استرجاع البيانات بنجاح', 'Données restaurées avec succès', 'Data restored successfully'],
    'تم رفع ملف النسخة التلقائية الوحيد والتحقق منه في السحابة.': ['تم رفع ملف النسخة التلقائية الوحيد والتحقق منه في السحابة.', 'Le fichier de sauvegarde automatique a été envoyé et vérifié dans le cloud.', 'The automatic backup file was uploaded and verified in the cloud.'],
    'تم تنزيل النسخة السحابية واسترجاع بيانات المتجر بنجاح.': ['تم تنزيل النسخة السحابية واسترجاع بيانات المتجر بنجاح.', 'Sauvegarde cloud téléchargée et données du magasin restaurées avec succès.', 'Cloud backup downloaded and store data restored successfully.'],
    'سجّل الدخول إلى حساب متجري أولاً وتأكد من وجود النسخة التلقائية.': ['سجّل الدخول إلى حساب متجري أولاً وتأكد من وجود النسخة التلقائية.', 'Connectez-vous d’abord à votre compte Metjari et vérifiez que la sauvegarde automatique existe.', 'Sign in to your Metjari account first and make sure the automatic backup exists.'],
    'النسخة الاحتياطية التلقائية من متجري': ['النسخة الاحتياطية التلقائية من متجري', 'Sauvegarde automatique de Metjari', 'Automatic backup from Metjari'],
    'نسخة احتياطية من دفتر المحل': ['نسخة احتياطية من دفتر المحل', 'Sauvegarde de Daftar Almahal', 'Daftar Almahal backup'],
    'استرجاع': ['استرجاع', 'Restaurer', 'Restore'],
    'إضافة زبون جديد': ['إضافة زبون جديد', 'Ajouter un client', 'Add new customer'],
    'أدخل بيانات الزبون لحفظ حسابه ومتابعة معاملاته': ['أدخل بيانات الزبون لحفظ حسابه ومتابعة معاملاته', 'Saisissez les informations du client pour enregistrer son compte et suivre ses opérations', 'Enter customer details to save their account and track transactions'],
    'اسم الزبون *': ['اسم الزبون *', 'Nom du client *', 'Customer name *'],
    'ملاحظة': ['ملاحظة', 'Remarque', 'Note'],
    'تحديث': ['تحديث', 'Actualiser', 'Refresh'],
    'زبون جديد': ['زبون جديد', 'Nouveau client', 'New customer'],
    'ابحث باسم الزبون أو رقم الهاتف': ['ابحث باسم الزبون أو رقم الهاتف', 'Rechercher par nom ou numéro de téléphone', 'Search by customer name or phone number'],
    'الديون على عاتق الزبائن': ['الديون على عاتق الزبائن', 'Dettes des clients', 'Customer debts'],
    'لا يوجد زبائن بعد': ['لا يوجد زبائن بعد', 'Aucun client pour le moment', 'No customers yet'],
    'لا توجد نتائج مطابقة': ['لا توجد نتائج مطابقة', 'Aucun résultat correspondant', 'No matching results'],
    'اضغط على «زبون جديد» لإضافة أول زبون': ['اضغط على «زبون جديد» لإضافة أول زبون', 'Appuyez sur « Nouveau client » pour ajouter le premier client', 'Tap “New customer” to add your first customer'],
    'لا يوجد رقم هاتف': ['لا يوجد رقم هاتف', 'Aucun numéro de téléphone', 'No phone number'],
    'تعذر تحميل قائمة الزبائن': ['تعذر تحميل قائمة الزبائن', 'Impossible de charger la liste des clients', 'Could not load customer list'],
    "النسخة الاحتياطية": ["النسخة الاحتياطية","Sauvegarde","Backup"],
    "اللغة العربية": ["اللغة العربية","Arabe","Arabic"],
    "العربية": ["العربية","Arabe","Arabic"],
    "الإنجليزية": ["الإنجليزية","Anglais","English"],
    "الفرنسية": ["الفرنسية","Français","French"],
    "يرجى التحقق من البيانات المطلوبة": ["يرجى التحقق من البيانات المطلوبة","Veuillez vérifier les champs obligatoires","Please check the required fields"],
    "تعذر الحفظ: $error": ["تعذر الحفظ: $error","Échec de l’enregistrement : $error","Could not save: $error"],
    "جارٍ الحفظ...": ["جارٍ الحفظ...","Enregistrement...","Saving..."],
    "حفظ البيانات": ["حفظ البيانات","Enregistrer les données","Save data"],

    ' غير مسجل.':
    ' غير مسجل. هل تريد إضافة منتج جديد وربط هذا الباركود به الآن؟':
    ' هي ':
    'QR / الباركود':
    'أبريل':
    'أدخل بيانات المنتج وسيتم ربطه بالباركود الممسوح':
    'أدخل رمز PIN لفتح التطبيق':
    'أدخل مبلغاً صحيحاً':
    'أضف المورد أولاً':
    'أغسطس':
    'أكتوبر':
    'أكد بريدك الإلكتروني أولاً من رسالة Supabase.':
    'أكمل تسجيل الدخول في Google، وسيعود التطبيق تلقائياً.':
    'إتلاف المنتج المنتهي':
    'إتلاف من شاشة المخزون':
    'إتلاف وتسجيل الخسارة':
    'إجمالي الدفعات المحصلة':
    'إجمالي الديون المسجلة':
    'إخراج كمية':
    'إخراج مخزون':
    'إخفاء':
    'إخفاء المنتج من التصنيفات':
    'إدارة المخزون':
    'إدارة الموردين':
    'إدارة متجرك بسهولة':
    'إدخال كمية':
    'إدخال مخزون':
    'إرجاع للمورد':
    'إزالة من التصنيفات':
    'إضافة منتج بالباركود':
    'إضافة مورد':
    'إنشاء الحساب':
    'ابحث عن مورد بالاسم أو الهاتف':
    'اختر المنتج لإضافته مباشرة إلى الفاتورة، أو امسح QR / الباركود من أعلى الشاشة.':
    'اختر تاريخاً من الشهر المطلوب':
    'اختر شكل الفاتورة':
    'اختر لغة التطبيق':
    'استبدال بكمية جديدة':
    'استبدال من شاشة المخزون':
    'استخرج التطبيق البيانات التالية من الصورة. لن يتم تحديثها إلا بموافقتك:':
    'استيراد فواتير الموردين من Excel':
    'استيراد معلومات الموردين من صورة أو Excel':
    'استيراد منتجات Excel':
    'اسم المتجر *':
    'اسم المورد *':
    'اسم المورد غير محدد في إحدى الأوراق؛ أوقفنا الاستيراد لتجنب ربط الفاتورة بمورد خاطئ.':
    'الباركود ':
    'البريد الإلكتروني أو كلمة المرور غير صحيحة.':
    'التصنيف':
    'التقارير الشهرية':
    'التقرير الشهري - دفتر المحل':
    'الربح التقديري = المبيعات − تكلفة المنتجات المباعة − المصاريف المسجلة خلال الشهر. لا يشمل الضرائب أو التكاليف غير المسجلة.':
    'الربح التقديري بعد المصاريف':
    'الشهر التالي':
    'الشهر السابق':
    'الشهر المحدد':
    'الصنف':
    'الفاتورة الأصلية':
    'الكمية الحالية':
    'الكمية المتاحة من ':
    'المبلغ *':
    'المبيعات والربحية':
    'المبيعات والفواتير':
    'المستحق':
    'الملف لا يحتوي على ورقة بيانات.':
    'الموقع الإلكتروني':
    'النشاط التجاري':
    'بحث عن منتج':
    'بعض إجماليات الأسطر لا تطابق الكمية × سعر الوحدة. راجع القيم قبل المتابعة.':
    'بيان المصروف *':
    'بيانات المنتج وأسعاره وكميته المتوفرة في المخزون':
    'بيانات الموردين ومتابعة المشتريات والمستحقات':
    'بيع جديد':
    'تأكيد استيراد الموردين':
    'تأكيد الاستيراد':
    'تأكيد الدفع':
    'تحديث بيانات المورد':
    'تحديث بيانات المورد؟':
    'تخطي':
    'تخليص فاتورة مورد':
    'تخليص مورد':
    'تسجيل مصروف':
    'تسديدات الموردين':
    'تصدير التقرير الشهري PDF':
    'تعديل بيانات المورد':
    'تعديل منتج':
    'تعذر الاتصال بخدمة الحسابات. تحقق من الإنترنت ثم أعد المحاولة.':
    'تعذر بدء تسجيل الدخول باستخدام Google. تحقق من إعداد الخدمة والإنترنت.':
    'تعذر تحميل المبيعات':
    'تعذر تحميل المصاريف':
    'تعذر تحميل المنتجات':
    'تعذر تحميل الموردين':
    'تعذر تحميل دفعات المنتج':
    'تعذر تسجيل الخروج. حاول مجدداً.':
    'تعذر فتح الصورة لمعالجتها.':
    'تعذر فتح صفحة تسجيل الدخول باستخدام Google.':
    'تعذر قراءة الملف':
    'تعذر قراءة الملف. أعد اختياره من الجهاز.':
    'تعذر قراءة ملف Excel.':
    'تعذرت العملية حالياً. تحقق من الاتصال وحاول مجدداً.':
    'تفاصيل العمليات':
    'تكلفة البضاعة المباعة':
    'تم إخفاء المنتج مع الاحتفاظ بسجلاته السابقة':
    'تم إدراج البيانات المقروءة من الصورة كاقتراحات. راجع أسماء الأصناف والكميات وأسعار الشراء قبل الحفظ.':
    'تم إنشاء الحساب وتسجيل الدخول بنجاح.':
    'تم إنشاء طلب الحساب. تحقق من بريدك الإلكتروني لتأكيد التسجيل، ثم سجّل الدخول.':
    'تم تسجيل الإتلاف والخسارة بسعر الشراء':
    'تم تسجيل الخروج. بياناتك المحلية لم تتغير.':
    'تم تسجيل الدخول باستخدام Google ومزامنة النسخة الاحتياطية التلقائية.':
    'تم تسجيل الدخول باستخدام Google. ستتم المزامنة تلقائياً عند توفر الاتصال.':
    'تم تسجيل الدخول باستخدام Google، لكن تعذرت المزامنة الآن. بياناتك المحلية محفوظة وستتم إعادة المحاولة عند عودة الاتصال.':
    'تم تسجيل الدخول بنجاح.':
    'تم تسجيل الدخول ومزامنة النسخة الاحتياطية التلقائية. إذا كان هذا هاتفاً جديداً فقد استُعيدت بيانات المتجر تلقائياً.':
    'تم تسجيل الدخول. ستتم استعادة النسخة أو رفعها تلقائياً عند توفر الاتصال.':
    'تم تسجيل الدخول، لكن تعذرت مزامنة النسخة الآن. بياناتك المحلية محفوظة، وستتم إعادة المحاولة عند عودة الاتصال.':
    'تم تسجيل الدفعة البديلة وتاريخ صلاحيتها':
    'تم تسجيل المسحة. أبعد الباركود قليلاً لتجهيز المسحة التالية.':
    'جارٍ إنشاء PDF...':
    'جارٍ الحفظ...':
    'حد التنبيه للمخزون':
    'حذف الزبون':
    'حذف المصروف؟':
    'حفظ البيانات':
    'د.ج':
    'دفتر المحل':
    'دفع جزئي':
    'دفع كلي أو جزئي لفاتورة شراء':
    'دفعة للمورد':
    'ديسمبر':
    'رقم الحساب البنكي RIB':
    'رقم التعريف الجبائي':
    'رمز PIN غير صحيح':
    'زبون':
    'سبتمبر':
    'سجل مصروفات المحل لمتابعة صافي الأرباح':
    'سعر البيع':
    'سياسة الاستبدال والإرجاع':
    'صافي الحركة خلال الشهر':
    'صافي الحركة هو الديون المسجلة خلال الشهر ناقص الدفعات المحصلة خلال الشهر، وليس إجمالي الديون المتبقية على الزبائن.':
    'عبارة أسفل الفاتورة':
    'عبارة تعريفية':
    'عدد العمليات':
    'عمليات البيع هذا الشهر':
    'عنوان المتجر':
    'غير محددة':
    'غير مخلصة':
    'فاتورة A4':
    'فاتورة الشراء':
    'فاتورة شراء':
    'فبراير':
    'فتح التطبيق':
    'كشف حساب المورد':
    'كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل.':
    'كمية الاستبدال':
    'كهرباء، كراء، نقل...':
    'لا توجد حركات مسجلة':
    'لا توجد دفعات شراء مرتبطة بهذا المنتج':
    'لا توجد عمليات خلال هذا الشهر':
    'لا توجد فواتير غير مخلصة لهذا المورد':
    'لا توجد مبيعات هذا الشهر':
    'لا توجد مصاريف':
    'لا توجد منتجات':
    'لا توجد منتجات في الملف':
    'لا يوجد موردون بعد. أضف أول مورد للبدء.':
    'لم أتعرف على اسم المورد بوضوح. تأكد أن الاسم وتسمياته ظاهرة في الصورة، ثم جرّب صورة أوضح.':
    'لم أتعرف على بيانات واضحة. جرّب صورة مستقيمة وواضحة أو استورد ملف Excel.':
    'لم أجد أي ورقة تحتوي جدولاً صالحاً. تحقق من أعمدة اسم الصنف والكمية وسعر الشراء.':
    'لم أجد بيانات معروفة. استخدم عموداً أول لاسم الحقل وعموداً ثانياً للقيمة، أو عناوين الحقول في الصف الأول.':
    'لم أجد صف عناوين يحتوي على اسم المورد، ولا تنسيق الحقل والقيمة لمورد واحد.':
    'لم أجد صفوف موردين بعد صف العناوين.':
    'لم نتمكن من قراءة النص. جرّب صورة أوضح وبإضاءة جيدة.':
    'لم يتم استخراج أي بيانات. أدخل بيانات أو اختر ملفاً آخر.':
    'لم يتم العثور على فواتير صالحة في الملف.':
    'لم يتم العثور على منتج بهذا الباركود. هل تريد إضافة منتج جديد وربط الباركود به؟':
    'مارس':
    'مايو':
    'مبلغ الدفعة *':
    'متابعة  •  Continue':
    'متجري':
    'متوفر':
    'محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة.':
    'مخلصة':
    'مراجعة استيراد Excel':
    'مرتجع':
    'مرتجع للمورد':
    'مرتجع من شاشة المورد':
    'مسح':
    'مسح QR أو الباركود بالكاميرا':
    'مسح الباركود':
    'مسح باركود':
    'مشاركة الفاتورة PDF':
    'مصاريف أخرى':
    'مصاريف التشغيل':
    'مصاريف المحل':
    'مصروف جديد':
    'ملخص هذا الشهر':
    'ملف Excel لا يحتوي على أوراق بيانات.':
    'ملف Excel لا يحتوي على ورقة بيانات':
    'منتج جديد':
    'منخفض':
    'مورد جديد':
    'نوع العملية':
    'نوفمبر':
    'هذا البريد مسجل مسبقاً. اختر تسجيل الدخول.':
    'ورقة Excel فارغة.':
    'وصل 58mm':
    'وصل 80mm':
    'يرجى التحقق من البيانات المطلوبة':
    'يمكنك كتابة الرمز أو مسحه بالكاميرا لربطه بهذا المنتج':
    'يمكنك مشاركة فاتورة A4 أو وصل حراري.':
    'يناير':
    'يوليو':
    'يونيو':
    'اسم البنك':
    'السجل التجاري':
    'نسبة TVA':
  };

  /// Pieces of dynamic strings ("label: $value"), months, and service/database
  /// messages. They are matched as substrings, longest first, at Arabic-word
  /// boundaries, after the whole-string lookup fails.
  static const Map<String, List<String>> _fragments = {
    ' (المتوفر: ': [' (المتوفر: ', ' (disponible : ', ' (available: '],
    ' - اتركه فارغاً إذا لم يُدفع شيء': [' - اتركه فارغاً إذا لم يُدفع شيء', ' - laissez vide si rien n’est payé', ' - leave empty if nothing was paid'],
    ' - المخزون: ': [' - المخزون: ', ' - stock : ', ' - stock: '],
    ' - دفتر المحل': [' - دفتر المحل', ' - Daftar Almahal', ' - Daftar Almahal'],
    ' - سعر البيع: ': [' - سعر البيع: ', ' - prix de vente : ', ' - selling price: '],
    ' - متجري': [' - متجري', ' - Metjari', ' - Metjari'],
    ' ثانية.': [' ثانية.', ' secondes.', ' seconds.'],
    ' سجل. المورد المطابق بالاسم سيُحدّث، والاسم الجديد سيُضاف. لن تُمس الفواتير أو الأرصدة أو الحركات المالية.': [' سجل. المورد المطابق بالاسم سيُحدّث، والاسم الجديد سيُضاف. لن تُمس الفواتير أو الأرصدة أو الحركات المالية.', ' enregistrements. Le fournisseur portant le même nom sera mis à jour, le nouveau nom sera ajouté. Les factures, soldes et mouvements financiers ne seront pas modifiés.', ' records. A supplier with the same name will be updated and a new name will be added. Invoices, balances and financial movements are not touched.'],
    ' صفوف فارغة': [' صفوف فارغة', ' lignes vides', ' empty rows'],
    ' صنف': [' صنف', ' article(s)', ' item(s)'],
    ' عملية': [' عملية', ' opération(s)', ' transaction(s)'],
    ' فاتورة بعد المراجعة.': [' فاتورة بعد المراجعة.', ' factures après vérification.', ' invoices after review.'],
    ' فقط': [' فقط', ' seulement', ' only'],
    ' من أصل ': [' من أصل ', ' sur ', ' out of '],
    ' منتج، وتجاوز ': [' منتج، وتجاوز ', ' produit(s), et ignoré ', ' product(s), and skipped '],
    ' مورد': [' مورد', ' fournisseur(s)', ' supplier(s)'],
    ' مورد وتحديث ': [' مورد وتحديث ', ' fournisseur(s) et mise à jour de ', ' supplier(s) and updated '],
    ' مورد.': [' مورد.', ' fournisseur(s).', ' supplier(s).'],
    ' وتحديث المخزون': [' وتحديث المخزون', ' et stock mis à jour', ' and stock updated'],
    ' — الإجمالي: ': [' — الإجمالي: ', ' — total : ', ' — total: '],
    ' — تحديث الكمية المتوفرة': [' — تحديث الكمية المتوفرة', ' — mise à jour de la quantité disponible', ' — update available quantity'],
    ' — سعر البيع: ': [' — سعر البيع: ', ' — prix de vente : ', ' — selling price: '],
    ' • الصلاحية ': [' • الصلاحية ', ' • expiration ', ' • expiry '],
    ' • الصلاحية: ': [' • الصلاحية: ', ' • expiration : ', ' • expiry: '],
    ' • فاتورة: ': [' • فاتورة: ', ' • facture : ', ' • invoice: '],
    ' • متبقي ': [' • متبقي ', ' • restant ', ' • remaining '],
    '. شكراً لكم.': ['. شكراً لكم.', '. Merci.', '. Thank you.'],
    ' فاتورة من أوراق الملف:': [' فاتورة من أوراق الملف:', ' factures trouvées dans les feuilles du fichier :', ' invoices from the file sheets:'],
    'ستُفتح كل فاتورة للمراجعة قبل الحفظ. هل تريد المتابعة؟': ['ستُفتح كل فاتورة للمراجعة قبل الحفظ. هل تريد المتابعة؟', 'Chaque facture sera ouverte pour vérification avant l’enregistrement. Voulez-vous continuer ?', 'Each invoice will open for review before saving. Do you want to continue?'],
    '» من قائمة المنتجات؟ ستبقى الفواتير والمبيعات السابقة محفوظة.': ['» من قائمة المنتجات؟ ستبقى الفواتير والمبيعات السابقة محفوظة.', '» de la liste des produits ? Les factures et ventes précédentes seront conservées.', '» from the product list? Previous invoices and sales will be kept.'],
    'إجمالي السطر المقروء: ': ['إجمالي السطر المقروء: ', 'Total de ligne lu : ', 'Line total read: '],
    'إشعار مرتجع رقم ': ['إشعار مرتجع رقم ', 'Avis de retour n° ', 'Return notice no. '],
    'اكتمل الاستيراد: إضافة ': ['اكتمل الاستيراد: إضافة ', 'Importation terminée : ajout de ', 'Import complete: added '],
    'الرصيد المستحق للمورد: ': ['الرصيد المستحق للمورد: ', 'Solde dû au fournisseur : ', 'Balance due to supplier: '],
    'السلام عليكم، نذكركم بأن رصيدكم في دفتر المحل هو ': ['السلام عليكم، نذكركم بأن رصيدكم في دفتر المحل هو ', 'Bonjour, nous vous rappelons que votre solde dans Daftar Almahal est de ', 'Hello, a reminder that your balance in Daftar Almahal is '],
    'الفواتير المكتشفة: ': ['الفواتير المكتشفة: ', 'Factures détectées : ', 'Invoices detected: '],
    'الكمية (المتبقي ': ['الكمية (المتبقي ', 'Quantité (restant ', 'Quantity (remaining '],
    'الكمية المتاحة ': ['الكمية المتاحة ', 'Quantité disponible ', 'Available quantity '],
    'المتبقي ': ['المتبقي ', 'Restant ', 'Remaining '],
    'المتبقي: ': ['المتبقي: ', 'Restant : ', 'Remaining: '],
    'المصدر: ': ['المصدر: ', 'Source : ', 'Source: '],
    'الملف: ': ['الملف: ', 'Fichier : ', 'File: '],
    'المنتج: ': ['المنتج: ', 'Produit : ', 'Product: '],
    'المورد ': ['المورد ', 'Fournisseur ', 'Supplier '],
    'المورد: ': ['المورد: ', 'Fournisseur : ', 'Supplier: '],
    'الورقة: ': ['الورقة: ', 'Feuille : ', 'Sheet: '],
    'تعذر إتمام العملية: ': ['تعذر إتمام العملية: ', 'Impossible de terminer l’opération : ', 'Could not complete the operation: '],
    'تعذر إنشاء التقرير: ': ['تعذر إنشاء التقرير: ', 'Impossible de créer le rapport : ', 'Could not create the report: '],
    'تعذر إنشاء كشف الحساب: ': ['تعذر إنشاء كشف الحساب: ', 'Impossible de créer le relevé : ', 'Could not create the statement: '],
    'تعذر استيراد Excel: ': ['تعذر استيراد Excel: ', 'Impossible d’importer Excel : ', 'Could not import Excel: '],
    'تعذر استيراد الملف: ': ['تعذر استيراد الملف: ', 'Impossible d’importer le fichier : ', 'Could not import the file: '],
    'تعذر استيراد الموردين: ': ['تعذر استيراد الموردين: ', 'Impossible d’importer les fournisseurs : ', 'Could not import suppliers: '],
    'تعذر الحفظ: ': ['تعذر الحفظ: ', 'Échec de l’enregistrement : ', 'Could not save: '],
    'تعذر تسجيل البيع: ': ['تعذر تسجيل البيع: ', 'Impossible d’enregistrer la vente : ', 'Could not record the sale: '],
    'تعذرت قراءة الصورة: ': ['تعذرت قراءة الصورة: ', 'Impossible de lire l’image : ', 'Could not read the image: '],
    'تم استيراد ': ['تم استيراد ', 'Importé : ', 'Imported '],
    'تم البيع لكن تعذر إنشاء الفاتورة: ': ['تم البيع لكن تعذر إنشاء الفاتورة: ', 'Vente enregistrée mais la facture n’a pas pu être créée : ', 'The sale was recorded but the invoice could not be created: '],
    'تم التعرف على ': ['تم التعرف على ', 'Reconnu : ', 'Recognized '],
    'تم تجاهل الأوراق التي لا تحتوي جدول فاتورة صالحاً: ': ['تم تجاهل الأوراق التي لا تحتوي جدول فاتورة صالحاً: ', 'Feuilles ignorées (aucun tableau de facture valide) : ', 'Ignored sheets without a valid invoice table: '],
    'تم تسجيل الفاتورة رقم ': ['تم تسجيل الفاتورة رقم ', 'Facture enregistrée n° ', 'Invoice recorded no. '],
    'تم حفظ ': ['تم حفظ ', 'Enregistré : ', 'Saved '],
    'دفعات: ': ['دفعات: ', 'Lots : ', 'Batches: '],
    'دفعة من: ': ['دفعة من: ', 'Paiement de : ', 'Payment from: '],
    'رمز PIN غير صحيح. تم إيقاف المحاولات لمدة ': ['رمز PIN غير صحيح. تم إيقاف المحاولات لمدة ', 'Code PIN incorrect. Tentatives bloquées pendant ', 'Incorrect PIN. Attempts paused for '],
    'سيتم فحص ': ['سيتم فحص ', 'Vérification de ', 'Will check '],
    'فاتورة ': ['فاتورة ', 'Facture ', 'Invoice '],
    'فاتورة بيع رقم ': ['فاتورة بيع رقم ', 'Facture de vente n° ', 'Sales invoice no. '],
    'فاتورة رقم ': ['فاتورة رقم ', 'Facture n° ', 'Invoice no. '],
    'فاتورة رقم #': ['فاتورة رقم #', 'Facture n° #', 'Invoice no. #'],
    'فاتورة شراء رقم ': ['فاتورة شراء رقم ', 'Facture d’achat n° ', 'Purchase invoice no. '],
    'قريب الانتهاء: ': ['قريب الانتهاء: ', 'Bientôt expiré : ', 'Near expiry: '],
    'كشف حساب ': ['كشف حساب ', 'Relevé de compte ', 'Account statement '],
    'محاولات كثيرة. أعد المحاولة بعد ': ['محاولات كثيرة. أعد المحاولة بعد ', 'Trop de tentatives. Réessayez dans ', 'Too many attempts. Try again in '],
    'من إجمالي الفاتورة ': ['من إجمالي الفاتورة ', 'Sur le total de la facture ', 'Of invoice total '],
    'منتهي: ': ['منتهي: ', 'Expiré : ', 'Expired: '],
    'هل تريد إزالة «': ['هل تريد إزالة «', 'Voulez-vous retirer « ', 'Remove « '],
    'وصل بيع رقم ': ['وصل بيع رقم ', 'Ticket de vente n° ', 'Sales receipt no. '],
    'يناير': ['يناير', 'Janvier', 'January'],
    'فبراير': ['فبراير', 'Février', 'February'],
    'مارس': ['مارس', 'Mars', 'March'],
    'أبريل': ['أبريل', 'Avril', 'April'],
    'مايو': ['مايو', 'Mai', 'May'],
    'يونيو': ['يونيو', 'Juin', 'June'],
    'يوليو': ['يوليو', 'Juillet', 'July'],
    'أغسطس': ['أغسطس', 'Août', 'August'],
    'سبتمبر': ['سبتمبر', 'Septembre', 'September'],
    'أكتوبر': ['أكتوبر', 'Octobre', 'October'],
    'نوفمبر': ['نوفمبر', 'Novembre', 'November'],
    'ديسمبر': ['ديسمبر', 'Décembre', 'December'],
    'دج': ['دج', 'DA', 'DZD'],
    'د.ج': ['د.ج', 'DA', 'DZD'],
    'النسخة التلقائية المحلية غير صالحة للرفع.': ['النسخة التلقائية المحلية غير صالحة للرفع.', 'La sauvegarde automatique locale n’est pas valide pour l’envoi.', 'The local automatic backup is not valid for upload.'],
    'النسخة السحابية غير صالحة أو إصدارها غير مدعوم.': ['النسخة السحابية غير صالحة أو إصدارها غير مدعوم.', 'La sauvegarde cloud est invalide ou sa version n’est pas prise en charge.', 'The cloud backup is invalid or its version is not supported.'],
    'تعذر التحقق من النسخة الاحتياطية بعد رفعها.': ['تعذر التحقق من النسخة الاحتياطية بعد رفعها.', 'Impossible de vérifier la sauvegarde après son envoi.', 'Could not verify the backup after uploading it.'],
    'سجّل الدخول إلى حساب متجري أولاً.': ['سجّل الدخول إلى حساب متجري أولاً.', 'Connectez-vous d’abord à votre compte Metjari.', 'Sign in to your Metjari account first.'],
    'لا توجد نسخة احتياطية سحابية لهذا الحساب بعد.': ['لا توجد نسخة احتياطية سحابية لهذا الحساب بعد.', 'Aucune sauvegarde cloud pour ce compte pour le moment.', 'There is no cloud backup for this account yet.'],
    'أحد المنتجات غير موجود': ['أحد المنتجات غير موجود', 'L’un des produits est introuvable', 'One of the products does not exist'],
    'أضف صنفاً واحداً على الأقل': ['أضف صنفاً واحداً على الأقل', 'Ajoutez au moins un article', 'Add at least one item'],
    'أضف منتجاً واحداً على الأقل وأدخل مبلغاً صالحاً': ['أضف منتجاً واحداً على الأقل وأدخل مبلغاً صالحاً', 'Ajoutez au moins un produit et saisissez un montant valide', 'Add at least one product and enter a valid amount'],
    'اختر زبوناً لتسجيل المبلغ المتبقي كدين، أو ادفع قيمة الفاتورة كاملة': ['اختر زبوناً لتسجيل المبلغ المتبقي كدين، أو ادفع قيمة الفاتورة كاملة', 'Choisissez un client pour enregistrer le reste comme dette, ou payez la facture en totalité', 'Choose a customer to record the remainder as debt, or pay the full invoice'],
    'اختر فاتورة شراء لاحقة لتطبيق رصيد المرتجع عليها': ['اختر فاتورة شراء لاحقة لتطبيق رصيد المرتجع عليها', 'Choisissez une facture d’achat ultérieure pour y appliquer le crédit du retour', 'Choose a later purchase invoice to apply the return credit to'],
    'اسم الصنف الجديد مطلوب': ['اسم الصنف الجديد مطلوب', 'Le nom du nouvel article est obligatoire', 'The new item name is required'],
    'اسم المتجر مطلوب': ['اسم المتجر مطلوب', 'Le nom du magasin est obligatoire', 'Store name is required'],
    'اسم المورد مطلوب': ['اسم المورد مطلوب', 'Le nom du fournisseur est obligatoire', 'Supplier name is required'],
    'الاستبدال متاح للمنتجات المنتهية الصلاحية فقط': ['الاستبدال متاح للمنتجات المنتهية الصلاحية فقط', 'Le remplacement n’est possible que pour les produits expirés', 'Replacement is available for expired products only'],
    'الزبون غير موجود': ['الزبون غير موجود', 'Client introuvable', 'Customer not found'],
    'الصنف المحدد غير موجود': ['الصنف المحدد غير موجود', 'L’article sélectionné est introuvable', 'The selected item does not exist'],
    'الصنف المرتبط بالدفعة غير موجود': ['الصنف المرتبط بالدفعة غير موجود', 'L’article lié au lot est introuvable', 'The item linked to the batch does not exist'],
    'الصنف المرتبط بفاتورة الشراء غير موجود': ['الصنف المرتبط بفاتورة الشراء غير موجود', 'L’article lié à la facture d’achat est introuvable', 'The item linked to the purchase invoice does not exist'],
    'الصنف لا يتبع فاتورة الشراء المحددة': ['الصنف لا يتبع فاتورة الشراء المحددة', 'L’article n’appartient pas à la facture d’achat sélectionnée', 'The item does not belong to the selected purchase invoice'],
    'الفاتورة المستهدفة لا تخص هذا المورد': ['الفاتورة المستهدفة لا تخص هذا المورد', 'La facture ciblée n’appartient pas à ce fournisseur', 'The target invoice does not belong to this supplier'],
    'الكمية المطلوبة أكبر من المتبقي في الدفعة': ['الكمية المطلوبة أكبر من المتبقي في الدفعة', 'La quantité demandée dépasse le reste du lot', 'The requested quantity is more than what is left in the batch'],
    'الكمية المطلوبة مرتبطة بدفعات شراء. استخدم تسوية الدفعة من تفاصيل الصلاحية.': ['الكمية المطلوبة مرتبطة بدفعات شراء. استخدم تسوية الدفعة من تفاصيل الصلاحية.', 'La quantité demandée est liée à des lots d’achat. Utilisez l’ajustement du lot depuis les détails d’expiration.', 'The requested quantity is tied to purchase batches. Use batch adjustment from the expiry details.'],
    'الكمية غير صالحة': ['الكمية غير صالحة', 'Quantité invalide', 'Invalid quantity'],
    'المبلغ المدفوع أكبر من قيمة الفاتورة': ['المبلغ المدفوع أكبر من قيمة الفاتورة', 'Le montant payé dépasse le montant de la facture', 'The amount paid is more than the invoice value'],
    'المخزون غير كافٍ للمنتج: ': ['المخزون غير كافٍ للمنتج: ', 'Stock insuffisant pour le produit : ', 'Not enough stock for product: '],
    'المنتج غير موجود': ['المنتج غير موجود', 'Produit introuvable', 'Product not found'],
    'المورد غير موجود': ['المورد غير موجود', 'Fournisseur introuvable', 'Supplier not found'],
    'النسخة الاحتياطية تحتوي على بيانات غير معروفة: ': ['النسخة الاحتياطية تحتوي على بيانات غير معروفة: ', 'La sauvegarde contient des données inconnues : ', 'The backup contains unknown data: '],
    'النسخة الاحتياطية ناقصة أو تالفة: ': ['النسخة الاحتياطية ناقصة أو تالفة: ', 'La sauvegarde est incomplète ou corrompue : ', 'The backup is incomplete or corrupted: '],
    'بيانات أحد المنتجات غير صالحة': ['بيانات أحد المنتجات غير صالحة', 'Les données de l’un des produits sont invalides', 'The data of one product is invalid'],
    'بيانات تسوية المخزون غير صالحة': ['بيانات تسوية المخزون غير صالحة', 'Les données d’ajustement du stock sont invalides', 'The stock adjustment data is invalid'],
    'بيانات حركة المورد غير صالحة': ['بيانات حركة المورد غير صالحة', 'Les données du mouvement fournisseur sont invalides', 'The supplier movement data is invalid'],
    'بيانات مرتجع المورد غير صالحة': ['بيانات مرتجع المورد غير صالحة', 'Les données du retour fournisseur sont invalides', 'The supplier return data is invalid'],
    'بيانات ناقصة في ': ['بيانات ناقصة في ', 'Données manquantes dans ', 'Missing data in '],
    'تاريخ الصلاحية غير صالح': ['تاريخ الصلاحية غير صالح', 'Date d’expiration invalide', 'Invalid expiry date'],
    'تاريخ صلاحية البديل يجب أن يكون في المستقبل': ['تاريخ صلاحية البديل يجب أن يكون في المستقبل', 'La date d’expiration du remplacement doit être dans le futur', 'The replacement expiry date must be in the future'],
    'تعذر توزيع كمية البيع على دفعات المخزون': ['تعذر توزيع كمية البيع على دفعات المخزون', 'Impossible de répartir la quantité vendue sur les lots de stock', 'Could not distribute the sold quantity across stock batches'],
    'جدول غير معروف في قاعدة البيانات: ': ['جدول غير معروف في قاعدة البيانات: ', 'Table inconnue dans la base de données : ', 'Unknown table in the database: '],
    'حدد صنفاً ودفعة وكمية صحيحة للمرتجع': ['حدد صنفاً ودفعة وكمية صحيحة للمرتجع', 'Sélectionnez un article, un lot et une quantité valide pour le retour', 'Select an item, a batch and a valid return quantity'],
    'حركة مخزون غير صالحة': ['حركة مخزون غير صالحة', 'Mouvement de stock invalide', 'Invalid stock movement'],
    'حقل غير معروف في ': ['حقل غير معروف في ', 'Champ inconnu dans ', 'Unknown field in '],
    'دفعة المخزون غير موجودة': ['دفعة المخزون غير موجودة', 'Lot de stock introuvable', 'Stock batch not found'],
    'دفعة المخزون لا تتبع المورد والفاتورة المحددين': ['دفعة المخزون لا تتبع المورد والفاتورة المحددين', 'Le lot de stock n’appartient pas au fournisseur et à la facture sélectionnés', 'The stock batch does not belong to the selected supplier and invoice'],
    'طريقة تسوية المرتجع غير صالحة': ['طريقة تسوية المرتجع غير صالحة', 'Mode de règlement du retour invalide', 'Invalid return settlement method'],
    'فاتورة الشراء غير موجودة': ['فاتورة الشراء غير موجودة', 'Facture d’achat introuvable', 'Purchase invoice not found'],
    'قيمة الخصم أكبر من المبلغ المتبقي في الفاتورة اللاحقة': ['قيمة الخصم أكبر من المبلغ المتبقي في الفاتورة اللاحقة', 'La déduction dépasse le montant restant de la facture ultérieure', 'The deduction is more than the remaining amount of the later invoice'],
    'قيمة الدفعة أكبر من المبلغ المتبقي في الفاتورة': ['قيمة الدفعة أكبر من المبلغ المتبقي في الفاتورة', 'Le paiement dépasse le montant restant de la facture', 'The payment is more than the remaining invoice amount'],
    'قيمة الدفعة يجب أن تكون أكبر من صفر': ['قيمة الدفعة يجب أن تكون أكبر من صفر', 'Le montant du paiement doit être supérieur à zéro', 'The payment amount must be greater than zero'],
    'قيمة الفاتورة يجب أن تكون أكبر من صفر': ['قيمة الفاتورة يجب أن تكون أكبر من صفر', 'Le montant de la facture doit être supérieur à zéro', 'The invoice amount must be greater than zero'],
    'قيمة المرتجع يجب أن تكون أكبر من صفر': ['قيمة المرتجع يجب أن تكون أكبر من صفر', 'Le montant du retour doit être supérieur à zéro', 'The return amount must be greater than zero'],
    'كمية أو سعر شراء غير صالح': ['كمية أو سعر شراء غير صالح', 'Quantité ou prix d’achat invalide', 'Invalid quantity or purchase price'],
    'كمية المخزون الإجمالية غير كافية للمرتجع': ['كمية المخزون الإجمالية غير كافية للمرتجع', 'Le stock total est insuffisant pour le retour', 'Total stock is not enough for the return'],
    'كمية المخزون الإجمالية غير كافية': ['كمية المخزون الإجمالية غير كافية', 'Le stock total est insuffisant', 'Total stock is not enough'],
    'كمية المرتجع أكبر من المتبقي في الدفعة': ['كمية المرتجع أكبر من المتبقي في الدفعة', 'La quantité retournée dépasse le reste du lot', 'The return quantity is more than what is left in the batch'],
    'لا توجد نسخة احتياطية تلقائية حالياً': ['لا توجد نسخة احتياطية تلقائية حالياً', 'Aucune sauvegarde automatique pour le moment', 'There is no automatic backup right now'],
    'لا يمكن إخفاء المنتج قبل أن تصبح كميته ودفعاته المتبقية صفراً': ['لا يمكن إخفاء المنتج قبل أن تصبح كميته ودفعاته المتبقية صفراً', 'Impossible de masquer le produit tant que sa quantité et ses lots restants ne sont pas à zéro', 'The product cannot be hidden until its remaining quantity and batches are zero'],
    'لا يمكن بيع المنتج: الكمية المتوفرة منتهية الصلاحية أو غير كافية': ['لا يمكن بيع المنتج: الكمية المتوفرة منتهية الصلاحية أو غير كافية', 'Impossible de vendre le produit : la quantité disponible est expirée ou insuffisante', 'The product cannot be sold: available quantity is expired or insufficient'],
    'لا يمكن تخفيض الكمية إلى أقل من مجموع دفعات الشراء المتبقية. استخدم تسوية الدفعة من تفاصيل الصلاحية.': ['لا يمكن تخفيض الكمية إلى أقل من مجموع دفعات الشراء المتبقية. استخدم تسوية الدفعة من تفاصيل الصلاحية.', 'Impossible de réduire la quantité sous le total des lots d’achat restants. Utilisez l’ajustement du lot depuis les détails d’expiration.', 'The quantity cannot go below the total of remaining purchase batches. Use batch adjustment from the expiry details.'],
    'لا يمكن تسجيل إتلاف صلاحية قبل انتهاء المنتج': ['لا يمكن تسجيل إتلاف صلاحية قبل انتهاء المنتج', 'Impossible d’enregistrer une destruction pour expiration avant l’expiration du produit', 'Expiry write-off cannot be recorded before the product expires'],
    'لا يمكن حذف دفعة مورد مرتبطة بفاتورة شراء': ['لا يمكن حذف دفعة مورد مرتبطة بفاتورة شراء', 'Impossible de supprimer un paiement fournisseur lié à une facture d’achat', 'A supplier payment linked to a purchase invoice cannot be deleted'],
    'مدة التنبيه غير صالحة': ['مدة التنبيه غير صالحة', 'Délai d’alerte invalide', 'Invalid alert period'],
    'معرّف مكرر في جدول ': ['معرّف مكرر في جدول ', 'Identifiant en double dans la table ', 'Duplicate ID in table '],
    'ملف النسخة الاحتياطية غير صالح أو إصدارها غير مدعوم.': ['ملف النسخة الاحتياطية غير صالح أو إصدارها غير مدعوم.', 'Le fichier de sauvegarde est invalide ou sa version n’est pas prise en charge.', 'The backup file is invalid or its version is not supported.'],
    'ملف النسخة الاحتياطية غير صالح.': ['ملف النسخة الاحتياطية غير صالح.', 'Le fichier de sauvegarde est invalide.', 'The backup file is invalid.'],
    'هذا المنتج موجود بالفعل بنفس الاسم وسعر الشراء وسعر البيع': ['هذا المنتج موجود بالفعل بنفس الاسم وسعر الشراء وسعر البيع', 'Ce produit existe déjà avec le même nom, prix d’achat et prix de vente', 'This product already exists with the same name, purchase price and selling price'],
    'يوجد منتج آخر بنفس الاسم وسعر الشراء وسعر البيع': ['يوجد منتج آخر بنفس الاسم وسعر الشراء وسعر البيع', 'Un autre produit existe avec le même nom, prix d’achat et prix de vente', 'Another product exists with the same name, purchase price and selling price'],
    'تعذر تحميل البيانات': ['تعذر تحميل البيانات', 'Impossible de charger les données', 'Could not load data'],
    ' - دفعة مخزون ': [' - دفعة مخزون ', ' - lot de stock ', ' - stock batch '],
    'إتلاف تالف - ': ['إتلاف تالف - ', 'Destruction (endommagé) - ', 'Write-off (damaged) - '],
    'إتلاف منتج منتهي الصلاحية - ': ['إتلاف منتج منتهي الصلاحية - ', 'Destruction produit expiré - ', 'Expired product write-off - '],
    'إخراج دفعة منتهية للاستبدال - ': ['إخراج دفعة منتهية للاستبدال - ', 'Sortie d’un lot expiré pour remplacement - ', 'Expired batch removed for replacement - '],
    'إدخال دفعة بديلة - ': ['إدخال دفعة بديلة - ', 'Entrée d’un lot de remplacement - ', 'Replacement batch added - '],
    'باقي فاتورة البيع رقم ': ['باقي فاتورة البيع رقم ', 'Reste de la facture de vente n° ', 'Remainder of sales invoice no. '],
    'بيع رقم ': ['بيع رقم ', 'Vente n° ', 'Sale no. '],
    'تخليص مورد - ': ['تخليص مورد - ', 'Règlement fournisseur - ', 'Supplier settlement - '],
    'تعديل كمية المنتج من بطاقة المنتج': ['تعديل كمية المنتج من بطاقة المنتج', 'Modification de la quantité depuis la fiche produit', 'Quantity edited from the product card'],
    'خسارة إتلاف منتج تالف - ': ['خسارة إتلاف منتج تالف - ', 'Perte : destruction produit endommagé - ', 'Loss: damaged product write-off - '],
    'خسارة إتلاف منتج منتهي - ': ['خسارة إتلاف منتج منتهي - ', 'Perte : destruction produit expiré - ', 'Loss: expired product write-off - '],
    'مرتجع للمورد رقم ': ['مرتجع للمورد رقم ', 'Retour fournisseur n° ', 'Supplier return no. '],
    ' (السطر ': [' (السطر ', ' (ligne ', ' (line '],
    ' في السطر ': [' في السطر ', ' à la ligne ', ' at line '],
    ': الحقل ': [': الحقل ', ' : champ ', ': field '],
  };;

  static String current(String arabic) {
    final language = AppLocale.language.value == 'system'
        ? WidgetsBinding.instance.platformDispatcher.locale.languageCode
        : AppLocale.language.value;
    return _translate(arabic, language);
  }

  static final RegExp _arabicLetters = RegExp(r'[\\u0600-\\u06FF]');
  static final Map<String, String> _translationCache = <String, String>{};
  static Map<String, List<String>>? _fragmentTable;
  static RegExp? _fragmentPattern;



  /// Translates a whole string from the catalog, or known pieces in dynamic text.
  static String _translate(String arabic, String language) {
    if (language != 'fr' && language != 'en') return arabic;
    if (!_arabicLetters.hasMatch(arabic)) return arabic;
    final column = language == 'fr' ? 1 : 2;
    final cacheKey = '$language|$arabic';
    final cached = _translationCache[cacheKey];
    if (cached != null) return cached;
    final exact = _catalog[arabic];
    final result = exact != null ? exact[column] : _translateFragments(arabic, column);
    if (_translationCache.length > 4000) _translationCache.clear();
    _translationCache[cacheKey] = result;
    return result;
  }

  static String _boundaryPattern(String key) {
    final first = key.codeUnitAt(0);
    final last = key.codeUnitAt(key.length - 1);
    bool isArabic(int unit) => unit >= 0x0600 && unit <= 0x06FF;
    return (isArabic(first) ? r'(?<![\\u0600-\\u06FF])' : '') +
        RegExp.escape(key) +
        (isArabic(last) ? r'(?![\\u0600-\\u06FF])' : '');
  }

  static String _translateFragments(String text, int column) {
    var table = _fragmentTable;
    var pattern = _fragmentPattern;
    if (table == null || pattern == null) {
      final merged = <String, List<String>>{..._fragments};
      _catalog.forEach((key, value) {
        if (key.startsWith(' ') || key.endsWith(' ') || key.endsWith(': ')) {
          merged.putIfAbsent(key, () => value);
        }
      });
      final keys = merged.keys.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      table = merged;
      pattern = RegExp(keys.map(_boundaryPattern).join('|'));
      _fragmentTable = table;
      _fragmentPattern = pattern;
    }
    final lookup = table;
    return text.replaceAllMapped(pattern!, (m) => lookup![m.group(0)!]![column]);
  }

  static String format(String arabic, Map<String, Object?> values) {
    var result = current(arabic);
    values.forEach((key, value) => result = result.replaceAll('{$key}', '$value'));
    return result;
  }

  static String of(BuildContext context, String arabic) => text(context, arabic);
}
