import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as mat show Text;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, FilteringTextInputFormatter, SystemNavigator;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// true  = تخطي تسجيل الدخول: التطبيق يشتغل كامل بوضع تجريبي (بدون Supabase).
/// false = يرجع تسجيل الدخول برقم الهاتف + OTP ويشتغل على Supabase الحقيقي.
const bool kSkipLogin = false;

SupabaseClient get supabase => Supabase.instance.client;
const primary = Color(0xFF4F46E5);
const primaryDark = Color(0xFF3730A3);
const primarySoft = Color(0xFFEEEBFF);
const accent = Color(0xFFFF7A1A);
const priceColor = Color(0xFFE8590C);
const pageBg = Color(0xFFF6F5FB);

/// قيمة النقطة الواحدة بالدينار العراقي. غيّر الرقم هنا فقط وكل التطبيق يتحدث.
const int kPointValueIQD = 100;

/// سعر الدولار بالدينار العراقي (للعرض فقط). غيّره حسب السوق.
const int kUsdRateIQD = 1500;

/// يرجع نص السعر لعدد من النقاط: "35,000 دينار • ≈ \$23".
String pointsPriceText(int points) => iqdPriceText(points * kPointValueIQD);

/// نص السعر لمبلغ بالدينار: "35,000 دينار • ≈ $23.3".
String iqdPriceText(int iqd) {
  final usd = iqd / kUsdRateIQD;
  final usdTxt = usd == usd.roundToDouble()
      ? usd.toStringAsFixed(0)
      : usd.toStringAsFixed(1);
  return '${NumberFormat('#,###').format(iqd)} دينار  •  ≈ \$$usdTxt';
}

/// مستوى التاجر: 0 عادي، 1 تاجر (باقة 350)، 2 تاجر VIP (باقة 1500).
const int kMerchantTier1Points = 350;
const int kMerchantTier2Points = 1500;

int merchantTierForPoints(int pts) => pts >= kMerchantTier2Points
    ? 2
    : (pts >= kMerchantTier1Points ? 1 : 0);

int merchantTierOf(Map<String, dynamic> p) {
  final t = p['merchant_tier'];
  return t is num ? t.toInt() : 0;
}

/// لون اسم تاجر الـ VIP (الباقي بلونه الطبيعي).
Color? merchantNameColor(int tier) =>
    tier >= 2 ? const Color(0xFFB45309) : null;

/// إطار الصورة: ذهبي للتاجر، ملكي بتاج للـ VIP.
Widget withMerchantFrame(int tier, Widget avatar,
    {double ring = 3, double crownSize = 18}) {
  if (tier <= 0) return avatar;
  final vip = tier >= 2;
  final colors = vip
      ? const [
          Color(0xFFFFD700),
          Color(0xFFFF4FA3),
          Color(0xFF8B5CF6),
          Color(0xFFFFD700),
        ]
      : const [Color(0xFFFFD54F), Color(0xFFFF9800), Color(0xFFFFD54F)];
  final framed = Container(
    padding: EdgeInsets.all(ring),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(colors: colors),
      boxShadow: [
        BoxShadow(
          color: vip ? const Color(0x66FF4FA3) : const Color(0x66FF9800),
          blurRadius: 12,
        ),
      ],
    ),
    child: avatar,
  );
  if (!vip) return framed;
  return Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      framed,
      Positioned(
        top: -crownSize * 0.75,
        child: Icon(Icons.workspace_premium_rounded,
            color: const Color(0xFFFFB300), size: crownSize),
      ),
    ],
  );
}

/// مدة المميزات بالعربي (30 → شهر كامل، 180 → 6 أشهر ...).
String merchantDaysText(int? days) {
  if (days == null || days <= 0) return 'بدون انتهاء';
  if (days == 1) return 'يوم واحد';
  if (days % 365 == 0) {
    final y = days ~/ 365;
    return y == 1 ? 'سنة كاملة' : (y == 2 ? 'سنتين' : '$y سنوات');
  }
  if (days % 30 == 0) {
    final m = days ~/ 30;
    if (m == 1) return 'شهر كامل';
    if (m == 2) return 'شهرين';
    return m <= 10 ? '$m أشهر' : '$m شهراً';
  }
  return '$days يوم';
}

/// شارة "تاجر" / "تاجر VIP".
class MerchantBadge extends StatelessWidget {
  const MerchantBadge(this.tier, {super.key, this.small = false});
  final int tier;
  final bool small;

  @override
  Widget build(BuildContext context) {
    if (tier <= 0) return const SizedBox.shrink();
    final vip = tier >= 2;
    final fs = small ? 10.5 : 12.0;
    final ic = small ? 12.0 : 14.0;
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: small ? 7 : 9, vertical: small ? 2 : 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: vip
              ? const [Color(0xFF8B5CF6), Color(0xFFEC4899)]
              : const [Color(0xFFFFB300), Color(0xFFFF6A00)],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(vip ? Icons.workspace_premium_rounded : Icons.storefront_rounded,
              color: Colors.white, size: ic),
          const SizedBox(width: 4),
          Text(vip ? 'تاجر VIP' : 'تاجر',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: fs)),
          const SizedBox(width: 3),
          Icon(Icons.verified_rounded, color: Colors.white, size: ic),
        ],
      ),
    );
  }
}

typedef Json = Map<String, dynamic>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  if (kSkipLogin) {
    runApp(const SouqnaApp());
    return;
  }
  const url = String.fromEnvironment('SUPABASE_URL');
  const anon = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || anon.isEmpty) {
    runApp(const SetupRequiredApp());
    return;
  }
  await Supabase.initialize(url: url, anonKey: anon);
  runApp(const SouqnaApp());
}

class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('سوقنا | SOUQNA')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'أضف SUPABASE_URL و SUPABASE_ANON_KEY إلى إعدادات البناء لتشغيل التطبيق.',
            ),
          ),
        ),
      ),
    ),
  );
}

class SouqnaApp extends StatelessWidget {
  const SouqnaApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLang,
    builder: (context, lang, _) => MaterialApp(
      title: 'سوقنا',
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: primary),
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.black,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: primarySoft,
        ),
      ),
      builder: (context, child) => _LangScope(
        lang: lang,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                Color(0xFFECE7FF),
                Color(0xFFFFEFF6),
                Color(0xFFE6F4FF),
              ],
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: Repo.loggedIn ? const MainShell() : const PhoneLoginScreen(),
    ),
  );
}

// ───────────────────────── اللغة (عربي / English) ─────────────────────────

final ValueNotifier<String> appLang = ValueNotifier<String>('ar');

class _LangScope extends InheritedWidget {
  const _LangScope({required this.lang, required super.child});
  final String lang;

  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LangScope>()?.lang ??
      appLang.value;

  @override
  bool updateShouldNotify(_LangScope old) => old.lang != lang;
}

/// ترجمة نص (لا تعتمد على context). تُستعمل داخل ويدجت يشترك بالـ scope.
String tt(BuildContext context, String s) =>
    _LangScope.of(context) == 'en' ? _translate(s) : s;

String _translate(String s) {
  final direct = _en[s];
  if (direct != null) return direct;
  final unit = RegExp(r'^(منذ )?(\d+) (دقيقة|ساعة|يوم)$').firstMatch(s);
  if (unit != null) {
    final w = unit.group(3);
    final u = w == 'دقيقة' ? 'min' : (w == 'ساعة' ? 'h' : 'd');
    return '${unit.group(2)} $u${unit.group(1) != null ? ' ago' : ''}';
  }
  final cnt = RegExp(r'^(\d+) إعلان$').firstMatch(s);
  if (cnt != null) return '${cnt.group(1)} ads';
  final days = RegExp(r'^يمكنك تغيير الاسم بعد (\d+) أيام$').firstMatch(s);
  if (days != null) return 'You can change your name in ${days.group(1)} days';
  final i = s.indexOf(': ');
  if (i > 0) {
    final head = _en[s.substring(0, i)];
    if (head != null) return '$head: ${s.substring(i + 2)}';
  }
  if (s.contains('د.ع')) return s.replaceAll('د.ع', 'IQD');
  return s;
}

/// نص عادي لكنه يترجم نفسه تلقائياً حسب لغة التطبيق (يغطي كل نصوص التطبيق).
class Text extends StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textDirection,
  });
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    final en = _LangScope.of(context) == 'en';
    return mat.Text(
      en ? _translate(data) : data,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
      textDirection: textDirection,
    );
  }
}

const Map<String, String> _en = {
  'سوقنا': 'Souqna',
  'الرئيسية': 'Home',
  'الأقسام': 'Categories',
  'المحادثات': 'Chats',
  'حسابي': 'My Account',
  'المفضلة': 'Favorites',
  'الإشعارات': 'Notifications',
  'لا توجد إشعارات جديدة': 'No new notifications',
  'كل ما تحتاجه.. أقرب إليك': 'Everything you need.. closer to you',
  'تسوّق، بيع، واكتشف عروض منطقتك': 'Shop, sell, and discover deals in your area',
  'ابحث عن منتج أو سيارة أو عقار...': 'Search for a product, car or property...',
  'تسوّق حسب القسم': 'Shop by category',
  'كل الأقسام': 'All categories',
  'أحدث الإعلانات': 'Latest ads',
  'لا توجد إعلانات حالياً': 'No ads right now',
  'لا توجد إعلانات في هذا القسم حالياً': 'No ads in this category right now',
  'السيارات': 'Cars',
  'العقارات': 'Real estate',
  'الموبايلات والإلكترونيات': 'Mobiles & Electronics',
  'الأثاث والمنزل': 'Furniture & Home',
  'الملابس والأزياء': 'Fashion & Clothing',
  'تعذر تحميل الإعلانات': 'Could not load ads',
  'تعذر تحميل الأقسام': 'Could not load categories',
  'تعذر تحميل المحادثات': 'Could not load chats',
  'تعذر تحميل الرسائل': 'Could not load messages',
  'تعذر التحديث': 'Could not update',
  'تعذر فتح المحادثة': 'Could not open the chat',
  'تعذر إرسال البلاغ': 'Could not send the report',
  'تعذر الإرسال': 'Could not send',
  'تعذر اختيار الصور': 'Could not pick images',
  'تعذر نشر الإعلان': 'Could not publish the ad',
  'تعذر إرسال الرمز': 'Could not send the code',
  'رمز غير صحيح أو منتهي': 'Invalid or expired code',
  'تعذر الحفظ': 'Could not save',
  'تعذر الترويج': 'Could not promote',
  'هذا إعلانك أنت': 'This is your own ad',
  'تم إرسال البلاغ، شكراً لك': 'Report sent, thank you',
  'محتوى مخالف': 'Inappropriate content',
  'احتيال أو نصب': 'Fraud or scam',
  'سعر أو معلومات غير صحيحة': 'Incorrect price or information',
  'إعلان مكرر': 'Duplicate ad',
  'سبب الإبلاغ': 'Reason for reporting',
  'تفاصيل الإعلان': 'Ad details',
  'مشاركة': 'Share',
  'المشاركة ستتوفر قريباً': 'Sharing is coming soon',
  'إبلاغ': 'Report',
  'قابل للتفاوض': 'Negotiable',
  'الوصف': 'Description',
  'أنت صاحب هذا الإعلان': 'You own this ad',
  'البائع': 'Seller',
  'يرجى الانتظار...': 'Please wait...',
  'تواصل مع البائع': 'Contact seller',
  'ما عندك إعلانات بالمفضلة بعد.\nاضغط على القلب لحفظ الإعلان.': 'No favorite ads yet.\nTap the heart to save an ad.',
  'ما عندك محادثات بعد.\nتواصل مع بائع من صفحة الإعلان.': 'No chats yet.\nContact a seller from an ad page.',
  'ابدأ المحادثة بإرسال رسالة': 'Start the chat by sending a message',
  'اكتب رسالتك...': 'Type your message...',
  'إرسال': 'Send',
  'ابدأ المحادثة': 'Start chatting',
  'افتح المحادثة': 'Open chat',
  'محادثة': 'Chat',
  'أضف إعلاناً': 'Add an ad',
  'العنوان لازم يكون بين 5 و120 حرف': 'Title must be 5 to 120 characters',
  'الوصف لازم يكون 10 أحرف على الأقل': 'Description must be at least 10 characters',
  'اختر القسم': 'Choose a category',
  'السعر غير صحيح': 'Invalid price',
  'تم نشر الإعلان': 'Ad published',
  'تم استلام إعلانك وهو قيد المراجعة قبل النشر': 'Your ad was received and is under review before publishing',
  'تم حفظ التعديلات، وإعلانك قيد المراجعة قبل النشر': 'Changes saved, your ad is under review before publishing',
  'تم إرسال الإعلان للمراجعة وسيظهر بعد الموافقة': 'Ad sent for review and will appear after approval',
  'أضف صور': 'Add photos',
  'عنوان الإعلان': 'Ad title',
  'القسم': 'Category',
  'السعر (اختياري)': 'Price (optional)',
  'العملة': 'Currency',
  'دينار': 'Dinar',
  'دولار': 'Dollar',
  'السعر قابل للتفاوض': 'Price is negotiable',
  'جديد': 'New',
  'مستعمل': 'Used',
  'غير محدد': 'Not specified',
  'المحافظة': 'Governorate',
  'وصف الإعلان': 'Ad description',
  'وصف الإعلان (اختياري)': 'Ad description (optional)',
  'تفاصيل الوظيفة أو الخدمة (اختياري)': 'Job or service details (optional)',
  'نشر الإعلان': 'Publish ad',
  'تسجيل الدخول': 'Log in',
  'هذه الميزة تحتاج إلى تسجيل الدخول': 'This feature requires login',
  'يمكنك تصفح سوقنا بحرية، وسجّل الدخول لاستخدام هذه الميزة.': 'You can browse Souqna freely, and log in to use this feature.',
  'بيع واشتري بالقرب منك': 'Buy and sell near you',
  'رقم الهاتف مع مفتاح الدولة': 'Phone number with country code',
  'رمز التحقق OTP': 'Verification code (OTP)',
  'تحقق ودخول': 'Verify & log in',
  'إرسال رمز التحقق': 'Send verification code',
  'تم إرسال رمز التحقق إذا كان الرقم صالحاً': 'Verification code sent if the number is valid',
  'السعر عند الاتصال': 'Call for price',
  'الآن': 'Now',
  'العراق': 'Iraq',
  'بغداد': 'Baghdad',
  'البصرة': 'Basra',
  'نينوى': 'Nineveh',
  'أربيل': 'Erbil',
  'النجف': 'Najaf',
  'كربلاء': 'Karbala',
  'السليمانية': 'Sulaymaniyah',
  'ذي قار': 'Dhi Qar',
  'الأنبار': 'Anbar',
  'ديالى': 'Diyala',
  'كركوك': 'Kirkuk',
  'بابل': 'Babylon',
  'ميسان': 'Maysan',
  'المثنى': 'Muthanna',
  'القادسية': 'Qadisiyyah',
  'واسط': 'Wasit',
  'صلاح الدين': 'Saladin',
  'دهوك': 'Duhok',
  'أهلاً بك': 'Welcome',
  'مستخدم سوقنا': 'Souqna user',
  'اضغط على الصورة لتغييرها': 'Tap the photo to change it',
  'إعلاناتي': 'My ads',
  'تعديل الملف الشخصي': 'Edit profile',
  'اللغة': 'Language',
  'المساعدة والدعم': 'Help & support',
  'سياسة الخصوصية': 'Privacy policy',
  'شروط الاستخدام': 'Terms of use',
  'عن سوقنا': 'About Souqna',
  'قريباً': 'Coming soon',
  'تسجيل الخروج': 'Log out',
  'الاسم لازم يكون بين 2 و30 حرف': 'Name must be 2 to 30 characters',
  'ما كو شي تغيّره': 'Nothing to change',
  'تم حفظ التغييرات': 'Changes saved',
  'لا يمكن تغيير الاسم إلا مرة كل 7 أيام': 'You can only change your name once every 7 days',
  'يمكنك تغيير الاسم مرة كل 7 أيام': 'You can change your name once every 7 days',
  'يمكنك تغيير الاسم بعد يوم واحد': 'You can change your name in 1 day',
  'يمكنك تغيير الاسم بعد يومين': 'You can change your name in 2 days',
  'تغيير الصورة': 'Change photo',
  'الاسم': 'Name',
  'الاسم واللقب': 'Full name',
  'مثال: علي الموسوي': 'e.g. Ali Al-Moussawi',
  'حفظ': 'Save',
  'رصيد النقاط': 'Points balance',
  'استخدم النقاط لترويج إعلاناتك وزيادة ظهورها': 'Use points to promote your ads and get more views',
  'نقطة': 'points',
  'رصيدي بالنقاط': 'My points balance',
  'تساوي': 'Worth',
  'دينار عراقي': 'IQD',
  'تبرع للتطبيق': 'Donate to the app',
  'ادعم سوقنا': 'Support Souqna',
  'شحن المحفظة': 'Top up wallet',
  'شحن النقاط': 'Top up points',
  'تاجر': 'Merchant',
  'باقة 350 نقطة': '350-point package',
  'باقة 1,500 نقطة': '1,500-point package',
  'إطار ذهبي حول صورة حسابك': 'Golden frame around your profile photo',
  'شارة "تاجر" موثّقة بجنب اسمك': 'Verified "Merchant" badge next to your name',
  'الشارة والإطار يظهرون بصفحة إعلاناتك وبالمحادثات': 'Badge and frame show on your ads and in chats',
  'كل مميزات التاجر': 'All merchant perks',
  'إطار ملكي متدرّج مع تاج فوق صورتك': 'Royal gradient frame with a crown above your photo',
  'شارة "تاجر VIP" مميزة': 'Special "VIP Merchant" badge',
  'اسمك بلون ذهبي مميز': 'Your name in a special gold color',
  'تاجر VIP': 'VIP Merchant',
  'مميزات التاجر': 'Merchant perks',
  'أسعار النقاط': 'Points prices',
  'اطلب الشحن عبر واتساب': 'Order via WhatsApp',
  'ابحث في قسم': 'Search in',
  'لا توجد نتائج مطابقة لبحثك': 'No results match your search',
  'حذف الحساب': 'Delete account',
  'تم تسجيل الخروج': 'Logged out',
  'تم حذف حسابك': 'Your account was deleted',
  'متأكد تريد تسجيل الخروج؟': 'Are you sure you want to log out?',
  'راح ينحذف حسابك وإعلاناتك ورصيدك نهائياً. ما تقدر ترجعهم.': 'Your account, ads and balance will be permanently deleted. This cannot be undone.',
  'وضع تجريبي: ما يتم سحب أي مبلغ فعلي': 'Demo mode: no real money is charged',
  'خروج': 'Log out',
  'تعديل الإعلان': 'Edit ad',
  'مسح الإعلان': 'Delete ad',
  'تعديل': 'Edit',
  'مسح': 'Delete',
  'إلغاء': 'Cancel',
  'حفظ التعديلات': 'Save changes',
  'تم حفظ التعديلات': 'Changes saved',
  'تم حفظ التعديلات وسيظهر الإعلان بعد المراجعة': 'Changes saved; the ad will appear after review',
  'تم مسح الإعلان': 'Ad deleted',
  'متأكد تريد تمسح هذا الإعلان؟ ما تقدر ترجعه.': 'Delete this ad? This cannot be undone.',
  'خمسة آلاف': 'Five thousand',
  'عشرة آلاف': 'Ten thousand',
  'خمسة وعشرون ألف': 'Twenty-five thousand',
  'خمسون ألف': 'Fifty thousand',
  'مئة ألف': 'One hundred thousand',
  'ستحصل على': 'You will get',
  'تم شحن المحفظة': 'Wallet topped up',
  'تأكيد الشحن': 'Confirm top-up',
  'بنقاط التطبيق': 'With app points',
  'بالماستر كارد': 'With Mastercard',
  'عدد النقاط': 'Number of points',
  'المبلغ بالدينار': 'Amount in IQD',
  'رقم البطاقة': 'Card number',
  'اسم حامل البطاقة': 'Cardholder name',
  'تاريخ الانتهاء (MM/YY)': 'Expiry (MM/YY)',
  'تأكيد التبرع': 'Confirm donation',
  'شكراً لتبرعك!': 'Thank you for your donation!',
  'أدخل عدد النقاط': 'Enter the number of points',
  'رقم البطاقة غير صحيح': 'Invalid card number',
  'تاريخ الانتهاء غير صحيح': 'Invalid expiry date',
  'رمز CVV غير صحيح': 'Invalid CVV',
  'أدخل اسم حامل البطاقة': 'Enter the cardholder name',
  'أدخل المبلغ': 'Enter the amount',
  'الدفع بالبطاقة غير مفعّل بعد، سيتم ربط بوابة الدفع قريباً': 'Card payments are not enabled yet; a payment gateway will be connected soon',
  'بياناتك ما تنحفظ بالتطبيق': 'Your card details are not saved in the app',
  'ما نشرت أي إعلان بعد': 'You haven\'t posted any ads yet',
  'ترويج الإعلان': 'Promote ad',
  'تمديد الترويج': 'Extend promotion',
  'مروَّج حتى': 'Promoted until',
  'مميز': 'Featured',
  'منشور': 'Published',
  'قيد المراجعة': 'Under review',
  'مرفوض': 'Rejected',
  'مباع': 'Sold',
  'مخفي': 'Hidden',
  'مسودة': 'Draft',
  'الترويج متاح بعد موافقة الإدارة على الإعلان': 'Promotion is available after the ad is approved',
  'اختر باقة الترويج': 'Choose a promotion package',
  'رصيدك الحالي': 'Your balance',
  'يوم واحد': 'One day',
  '3 أيام': '3 days',
  '7 أيام': '7 days',
  'ترويج الآن': 'Promote now',
  'الإعلان المروَّج يظهر أولاً في القوائم مع شارة مميز': 'Promoted ads appear first in the lists with a Featured badge',
  'رصيدك من النقاط غير كافٍ': 'Not enough points',
  'تم ترويج الإعلان بنجاح': 'Ad promoted successfully',
  'الدعم': 'Support',
  'اكتب استفسارك أو مشكلتك وفريق الدعم يرد عليك هنا': 'Write your question or problem and the support team will reply here',
  'اكتب رسالتك للدعم...': 'Write your message to support...',
  'وضع التجربة: الرسائل محلية ولا تصل للإدارة بعد': 'Demo mode: messages are local and do not reach the admin yet',
  'ما عندك تذاكر. إذا عندك مشكلة أو استفسار افتح تذكرة جديدة': 'You have no tickets. Open a new ticket if you have a problem or question',
  'فتح تذكرة جديدة': 'Open a new ticket',
  'تذكرة': 'Ticket',
  'التذكرة': 'Ticket',
  'مفتوحة': 'Open',
  'مغلقة': 'Closed',
  'رد الدعم': 'Support replied',
  'بانتظار رد الدعم': 'Waiting for support',
  'صورة المشكلة (اختياري)': 'Screenshot of the problem (optional)',
  'اضغط لإضافة صورة': 'Tap to add a photo',
  'وصف المشكلة': 'Describe the problem',
  'اكتب مشكلتك بالتفصيل...': 'Describe your problem in detail...',
  'اكتب وصف المشكلة': 'Please describe the problem',
  'إرسال للدعم': 'Send to support',
  'إغلاق التذكرة': 'Close ticket',
  'تم إغلاق التذكرة': 'Ticket closed',
  'هل انحلت مشكلتك؟ بعد الإغلاق ما تكدر ترسل رسائل جديدة بهذي التذكرة.': 'Is your problem solved? After closing you cannot send new messages on this ticket.',
  'هذي التذكرة مغلقة. إذا عندك مشكلة جديدة افتح تذكرة جديدة': 'This ticket is closed. Open a new ticket for a new problem',
  'إرفاق صورة': 'Attach photo',
  'تعذر تحميل التذاكر': 'Could not load tickets',
};

// ───────────────────────── تخزين محلي (لغة + ملف شخصي تجريبي) ─────────────────────────

class Store {
  static SharedPreferences? _p;

  static Future<void> init() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {}
    final lang = _p?.getString('lang');
    if (lang != null && (lang == 'en' || lang == 'ar')) appLang.value = lang;
    LocalProfile.load(_p);
  }

  static void setLang(String code) {
    appLang.value = code;
    _p?.setString('lang', code);
  }
}

/// بيانات الملف الشخصي في الوضع التجريبي (بدون Supabase).
class LocalProfile {
  static String name = '';
  static DateTime? nameChangedAt;
  static Uint8List? avatar;
  static int points = 0;

  static void load(SharedPreferences? p) {
    if (p == null) return;
    points = p.getInt('lp_points') ?? 0;
    name = p.getString('lp_name') ?? '';
    final at = p.getString('lp_name_at');
    nameChangedAt = at == null ? null : DateTime.tryParse(at);
    final av = p.getString('lp_avatar');
    if (av != null && av.isNotEmpty) {
      try {
        avatar = base64Decode(av);
      } catch (_) {}
    }
  }

  static void save() {
    final p = Store._p;
    if (p == null) return;
    p.setString('lp_name', name);
    final at = nameChangedAt;
    if (at != null) p.setString('lp_name_at', at.toIso8601String());
    final av = avatar;
    if (av != null) p.setString('lp_avatar', base64Encode(av));
    p.setInt('lp_points', points);
  }

  /// تسجيل خروج تجريبي: يمسح الاسم والصورة فقط.
  static void clearIdentity() {
    name = '';
    nameChangedAt = null;
    avatar = null;
    final p = Store._p;
    p?.remove('lp_name');
    p?.remove('lp_name_at');
    p?.remove('lp_avatar');
  }

  /// حذف حساب تجريبي: يمسح كل شي بما فيه الرصيد.
  static void clearAll() {
    clearIdentity();
    points = 0;
    Store._p?.remove('lp_points');
  }
}

// ───────────────────────── أدوات مساعدة ─────────────────────────

void snack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );

String normalizeDigits(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var out = s;
  for (var i = 0; i < ar.length; i++) {
    out = out.replaceAll(ar[i], '$i');
  }
  return out.replaceAll('٬', '').replaceAll(',', '');
}

String priceText(Json ad) {
  final p = num.tryParse('${ad['price']}');
  if (p == null) {
    final c = Repo.catOf(ad['category_id']);
    if (c != null && !catRulesOf(c).price) return 'تواصل مع المعلن';
    return 'السعر عند الاتصال';
  }
  final cur = '${ad['currency']}';
  final unit = cur == 'IQD' ? 'د.ع' : (cur == 'USD' ? r'$' : cur);
  return '${NumberFormat('#,###').format(p)} $unit';
}

String timeAgo(dynamic v) {
  final d = DateTime.tryParse('$v')?.toLocal();
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  return 'منذ ${diff.inDays} يوم';
}

String govOf(Json ad) {
  final g = ad['governorate'];
  if (g is String && g.isNotEmpty) return g;
  final j = ad['governorates'];
  if (j is Map) return '${j['name_ar']}';
  return '';
}

String conditionText(dynamic c) {
  switch ('$c') {
    case 'new':
      return 'جديد';
    case 'used':
      return 'مستعمل';
    default:
      return '';
  }
}

const Map<String, IconData> _iconByName = {
  'directions_car': Icons.directions_car_filled_rounded,
  'home_work': Icons.apartment_rounded,
  'devices': Icons.devices_rounded,
  'chair': Icons.chair_rounded,
  'checkroom': Icons.checkroom_rounded,
  'work': Icons.work_rounded,
  'pets': Icons.pets_rounded,
  'sports_soccer': Icons.sports_soccer_rounded,
  'kitchen': Icons.kitchen_rounded,
  'handyman': Icons.handyman_rounded,
  'spa': Icons.spa_rounded,
  'card_giftcard': Icons.card_giftcard_rounded,
  'category': Icons.category_rounded,
};

const Map<String, List<Color>> _gradients = {
  'directions_car': [Color(0xFFFF9A6B), Color(0xFFE8452C)],
  'home_work': [Color(0xFF7CCBFF), Color(0xFF2D7DD2)],
  'devices': [Color(0xFFB69CFF), Color(0xFF6D3FE0)],
  'chair': [Color(0xFFFFD66B), Color(0xFFF09A1B)],
  'checkroom': [Color(0xFFFF8FC2), Color(0xFFD6336C)],
  'work': [Color(0xFF6BEBBE), Color(0xFF12A37A)],
  'pets': [Color(0xFFD9B58F), Color(0xFF8C5A34)],
  'sports_soccer': [Color(0xFF9CEB6A), Color(0xFF3FA21B)],
  'kitchen': [Color(0xFF6FDDF0), Color(0xFF1596B5)],
  'handyman': [Color(0xFF7FE0D6), Color(0xFF16897F)],
  'spa': [Color(0xFFFFB3D9), Color(0xFFC2418F)],
  'card_giftcard': [Color(0xFFFFB86B), Color(0xFFE5532D)],
  'category': [Color(0xFFB0BACB), Color(0xFF5B677D)],
};

String categoryKey(Json c) {
  final k = '${c['icon']}';
  if (_iconByName.containsKey(k)) return k;
  final n = '${c['name_ar']}'.toLowerCase();
  if (n.contains('عناية') || n.contains('بشر')) return 'spa';
  if (n.contains('ألعاب') || n.contains('العاب') || n.contains('هدايا')) {
    return 'card_giftcard';
  }
  if (n.contains('سيار') || n.contains('مركب')) return 'directions_car';
  if (n.contains('عقار') || n.contains('بيوت') || n.contains('أراض')) {
    return 'home_work';
  }
  if (n.contains('موبايل') || n.contains('هاتف') || n.contains('الكترون') ||
      n.contains('إلكترون')) {
    return 'devices';
  }
  if (n.contains('أجهز')) return 'kitchen';
  if (n.contains('أثاث') || n.contains('اثاث') || n.contains('منزل') ||
      n.contains('مفروش')) {
    return 'chair';
  }
  if (n.contains('ملابس') || n.contains('أزياء') || n.contains('ازياء')) {
    return 'checkroom';
  }
  if (n.contains('وظائف') || n.contains('عمل')) return 'work';
  if (n.contains('حيوان') || n.contains('طيور')) return 'pets';
  if (n.contains('رياض')) return 'sports_soccer';
  if (n.contains('خدم')) return 'handyman';
  return 'category';
}

/// ما يحتاجه كل قسم بنموذج الإعلان.
class CatRules {
  const CatRules({this.price = true, this.condition = true});
  final bool price; // السعر والعملة والتفاوض
  final bool condition; // جديد / مستعمل
}

CatRules catRulesOf(Json? c) {
  if (c == null) return const CatRules();
  switch (categoryKey(c)) {
    case 'work': // خدمات وتوظيف: ماكو سعر ولا حالة
      return const CatRules(price: false, condition: false);
    case 'home_work': // عقارات وفنادق
    case 'pets': // حيوانات وطيور
      return const CatRules(price: true, condition: false);
    default: // سيارات، إلكترونيات، أثاث، ملابس، عناية، ألعاب، منتجات منزلية
      return const CatRules();
  }
}

/// حقل إضافي بنموذج الإعلان حسب القسم (يتخزن بعمود attributes).
class AdField {
  const AdField(
    this.key,
    this.label,
    this.type, {
    this.options = const [],
    this.required = false,
    this.icon = Icons.tune,
    this.chip,
    this.suffix,
    this.visibleIf,
  });
  final String key;
  final String label;
  final String type; // select | text | number | year
  final List<String> options;
  final bool required;
  final IconData icon;
  final String? chip; // بادئة تظهر بالتفاصيل
  final String? suffix;
  final bool Function(Map<String, dynamic> attrs)? visibleIf;
}

List<String> _yearOptions() {
  final now = DateTime.now().year;
  return [for (var y = now + 1; y >= 1970; y--) '$y'];
}

bool _notBicycle(Map<String, dynamic> a) => a['vehicle_type'] != 'دراجة هوائية';
bool _notLand(Map<String, dynamic> a) => a['property_type'] != 'أرض';

List<AdField> adFieldsFor(Json? c) {
  if (c == null) return const [];
  switch (categoryKey(c)) {
    case 'directions_car':
      return [
        const AdField('vehicle_type', 'نوع المركبة', 'select',
            options: ['سيارة', 'دراجة نارية', 'دراجة هوائية', 'أخرى'],
            required: true, icon: Icons.directions_car_outlined),
        const AdField('brand', 'الماركة (مثال: تويوتا)', 'text',
            icon: Icons.badge_outlined, chip: 'الماركة'),
        AdField('year', 'سنة الموديل', 'select',
            options: _yearOptions(),
            required: true,
            icon: Icons.calendar_month_outlined,
            chip: 'موديل',
            visibleIf: _notBicycle),
        const AdField('mileage', 'الممشى (كم)', 'number',
            icon: Icons.speed_outlined,
            chip: 'الممشى',
            suffix: 'كم',
            visibleIf: _notBicycle),
      ];
    case 'home_work':
      return [
        const AdField('property_type', 'نوع العقار', 'select',
            options: [
              'بيت', 'شقة', 'أرض', 'محل تجاري', 'مكتب', 'فندق', 'مزرعة', 'أخرى'
            ],
            required: true, icon: Icons.home_work_outlined),
        const AdField('deal', 'نوع العرض', 'select',
            options: ['للبيع', 'للإيجار'],
            required: true, icon: Icons.handshake_outlined),
        const AdField('area', 'المساحة (م²)', 'number',
            icon: Icons.square_foot_outlined, chip: 'المساحة', suffix: 'م²'),
        AdField('rooms', 'عدد الغرف', 'number',
            icon: Icons.bed_outlined, chip: 'غرف', visibleIf: _notLand),
      ];
    case 'work':
      return const [
        AdField('job_type', 'نوع الإعلان', 'select',
            options: ['مطلوب موظف', 'أبحث عن عمل', 'خدمة'],
            required: true, icon: Icons.work_outline),
      ];
    case 'devices':
      return const [
        AdField('brand', 'الماركة (مثال: سامسونج)', 'text',
            icon: Icons.badge_outlined, chip: 'الماركة'),
      ];
    case 'checkroom':
      return const [
        AdField('audience', 'الفئة', 'select',
            options: ['رجالي', 'نسائي', 'أطفال', 'للجميع'],
            icon: Icons.people_outline),
      ];
    default:
      return const [];
  }
}

/// نصوص الحقول الإضافية لعرضها كشارات بصفحة تفاصيل الإعلان.
List<String> attrChips(Json ad) {
  final raw = ad['attributes'];
  if (raw is! Map) return const [];
  final c = Repo.catOf(ad['category_id']);
  final out = <String>[];
  for (final f in adFieldsFor(c)) {
    final v = raw[f.key];
    if (v == null || '$v'.trim().isEmpty) continue;
    final val = f.suffix == null ? '$v' : '$v ${f.suffix}';
    out.add(f.chip == null ? val : '${f.chip} $val');
  }
  return out;
}

IconData categoryIconOf(Json c) => _iconByName[categoryKey(c)]!;
List<Color> categoryGradientOf(Json c) => _gradients[categoryKey(c)]!;

IconData iconOfCategoryId(dynamic id) {
  final c = Repo.catOf(id);
  return c == null ? Icons.category_rounded : categoryIconOf(c);
}

List<Color> gradOfCategoryId(dynamic id) {
  final c = Repo.catOf(id);
  return c == null ? _gradients['category']! : categoryGradientOf(c);
}

/// أيقونة ثلاثية الأبعاد: تدرّج لوني + ظل + لمعة علوية + ظل للرمز.
class Icon3D extends StatelessWidget {
  const Icon3D({
    super.key,
    required this.icon,
    required this.colors,
    this.size = 56,
  });
  final IconData icon;
  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = size * 0.32;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(r),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colors,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.last.withOpacity(0.50),
                    blurRadius: size * 0.28,
                    offset: Offset(0, size * 0.16),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: size * 0.07,
            right: size * 0.07,
            top: size * 0.05,
            height: size * 0.42,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(r * 0.9),
                  bottom: Radius.circular(size * 0.3),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.55),
                    Colors.white.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Icon(
              icon,
              color: Colors.white,
              size: size * 0.54,
              shadows: [
                Shadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: size * 0.08,
                  offset: Offset(0, size * 0.05),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget catIcon3D(Json? c, double size) => Icon3D(
  icon: c == null ? Icons.category_rounded : categoryIconOf(c),
  colors: c == null ? _gradients['category']! : categoryGradientOf(c),
  size: size,
);

Future<void> openFavorites(BuildContext context) async {
  if (!await ensureLogin(context)) return;
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const FavoritesScreen()),
  );
}

Future<bool> ensureLogin(BuildContext context) async {
  if (Repo.loggedIn) return true;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
  );
  return Repo.loggedIn;
}

// ───────────────────────── بيانات تجريبية ─────────────────────────

class Demo {
  static final List<Json> categories = [
    {'id': 1, 'name_ar': 'السيارات', 'icon': 'directions_car'},
    {'id': 2, 'name_ar': 'العقارات', 'icon': 'home_work'},
    {'id': 3, 'name_ar': 'الموبايلات والإلكترونيات', 'icon': 'devices'},
    {'id': 4, 'name_ar': 'الأثاث والمنزل', 'icon': 'chair'},
    {'id': 5, 'name_ar': 'الملابس والأزياء', 'icon': 'checkroom'},
  ];

  static const List<String> governorates = [
    'بغداد', 'البصرة', 'نينوى', 'أربيل', 'النجف', 'كربلاء', 'السليمانية',
    'ذي قار', 'الأنبار', 'ديالى', 'كركوك', 'بابل', 'ميسان', 'المثنى',
    'القادسية', 'واسط', 'صلاح الدين', 'دهوك',
  ];

  static String _ago(int minutes) =>
      DateTime.now().subtract(Duration(minutes: minutes)).toIso8601String();

  static final List<Json> ads = [
    {
      'id': 'a1', 'seller_id': 'u1', 'status': 'active', 'category_id': 1,
      'title': 'تويوتا كورولا 2018 نظيفة جداً',
      'description': 'سيارة بحالة ممتازة، فحص كامل، صبغ الوكالة، محرك وجير أصلي. السعر قابل للتفاوض البسيط.',
      'price': 14500, 'currency': 'USD', 'negotiable': true,
      'condition': 'used', 'governorate': 'بغداد', 'created_at': _ago(12),
    },
    {
      'id': 'a2', 'seller_id': 'u2', 'status': 'active', 'category_id': 2,
      'title': 'شقة للإيجار في المنصور',
      'description': 'شقة طابق ثاني، ثلاث غرف نوم، صالة واسعة، مطبخ راكب، قريبة من الخدمات والمدارس.',
      'price': 750000, 'currency': 'IQD', 'negotiable': false,
      'condition': 'unspecified', 'governorate': 'بغداد', 'created_at': _ago(55),
    },
    {
      'id': 'a3', 'seller_id': 'u3', 'status': 'active', 'category_id': 3,
      'title': 'آيفون 13 برو 256 جيجا',
      'description': 'مستعمل نظيف بدون خدوش، بطارية 91%، يجي مع العلبة والشاحن الأصلي.',
      'price': 520, 'currency': 'USD', 'negotiable': true,
      'condition': 'used', 'governorate': 'أربيل', 'created_at': _ago(140),
    },
    {
      'id': 'a4', 'seller_id': 'u1', 'status': 'active', 'category_id': 4,
      'title': 'طقم كنب 7 مقاعد جديد',
      'description': 'كنب مودرن قماش مقاوم، جديد بالكارتون، التوصيل متوفر داخل المحافظة.',
      'price': 450000, 'currency': 'IQD', 'negotiable': true,
      'condition': 'new', 'governorate': 'البصرة', 'created_at': _ago(300),
    },
    {
      'id': 'a5', 'seller_id': 'u2', 'status': 'active', 'category_id': 5,
      'title': 'جاكيت جلد رجالي أصلي',
      'description': 'جاكيت جلد طبيعي قياس L، لبسة وحدة فقط، لون أسود.',
      'price': 60000, 'currency': 'IQD', 'negotiable': false,
      'condition': 'used', 'governorate': 'النجف', 'created_at': _ago(520),
    },
    {
      'id': 'a10', 'seller_id': 'u2', 'status': 'active', 'category_id': 3,
      'title': 'لابتوب HP Core i5 جيل عاشر',
      'description': 'رام 8 كيكا، SSD 256، شاشة 15.6، مناسب للدراسة والعمل المكتبي.',
      'price': 420000, 'currency': 'IQD', 'negotiable': true,
      'condition': 'used', 'governorate': 'السليمانية', 'created_at': _ago(4000),
    },
  ];

  static final List<Json> conversations = [
    {'id': 'c1', 'ad_id': 'a1', 'title': 'تويوتا كورولا 2018 نظيفة جداً'},
    {'id': 'c2', 'ad_id': 'a3', 'title': 'آيفون 13 برو 256 جيجا'},
  ];

  static final Map<String, List<Json>> messages = {
    'c1': [
      {'sender_id': 'me', 'body': 'السلام عليكم، السيارة لسه متوفرة؟', 'sent_at': _ago(30)},
      {'sender_id': 'u1', 'body': 'وعليكم السلام، نعم متوفرة تفضل', 'sent_at': _ago(25)},
    ],
    'c2': [
      {'sender_id': 'me', 'body': 'شكد آخر سعر؟', 'sent_at': _ago(200)},
    ],
  };
}

// ───────────────────────── طبقة البيانات ─────────────────────────

class Repo {
  /// رقم الهاتف بصيغة دولية (964...) أو null إذا غير صالح.
  static String? normalizePhone(String raw) {
    var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('0')) d = '964${d.substring(1)}';
    if (d.length < 11 || d.length > 15) return null;
    return d;
  }

  /// Supabase يحتاج إيميل للدخول بكلمة مرور، فنحوّل رقم الهاتف لإيميل داخلي.
  static String phoneEmail(String digits) => '$digits@phone.souqna.app';

  /// إنشاء حساب برقم الهاتف + كلمة المرور (بدون رمز تحقق).
  static Future<void> signUpWithPhone(
    String digits,
    String password, {
    String name = '',
  }) async {
    final res = await supabase.auth.signUp(
      email: phoneEmail(digits),
      password: password,
      data: {'display_name': name},
    );
    if (res.session == null) throw Exception('CONFIRMATION_REQUIRED');
    // نخزّن الاسم والرقم بجدول profiles
    try {
      await supabase.from('profiles').update({
        'display_name': name,
        'phone': '+$digits',
      }).eq('id', res.user!.id);
    } catch (_) {}
  }

  static Future<void> signInWithPhone(String digits, String password) async {
    await supabase.auth
        .signInWithPassword(email: phoneEmail(digits), password: password);
  }

  /// باقات الشحن الافتراضية (تُستخدم إذا تعذر الاتصال أو الجدول مو موجود).
  static const defaultTopupPackages = <Map<String, dynamic>>[
    {'id': 1, 'points': 20, 'price_iqd': 2000, 'merchant_tier': 0},
    {'id': 2, 'points': 50, 'price_iqd': 5000, 'merchant_tier': 0},
    {'id': 3, 'points': 100, 'price_iqd': 10000, 'merchant_tier': 0},
    {
      'id': 4,
      'points': 350,
      'price_iqd': 35000,
      'merchant_tier': 1,
      'duration_days': 30
    },
    {
      'id': 5,
      'points': 1500,
      'price_iqd': 150000,
      'merchant_tier': 2,
      'duration_days': 180
    },
  ];

  /// باقات شحن النقاط من السيرفر (تتعدل من لوحة الإدارة).
  static Future<List<Json>> topupPackages() async {
    if (kSkipLogin) {
      return List<Json>.from(defaultTopupPackages);
    }
    try {
      final rows = await supabase
          .from('topup_packages')
          .select('id,points,price_iqd,merchant_tier,duration_days')
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('points', ascending: true);
      return List<Json>.from(rows);
    } catch (_) {
      return List<Json>.from(defaultTopupPackages);
    }
  }

  /// رقم واتساب الشحن من لوحة التحكم (جدول app_settings). يرجع null إذا مو متوفر.
  static Future<String?> topupWhatsApp() async {
    if (kSkipLogin) return null;
    try {
      final r = await supabase
          .from('app_settings')
          .select('value')
          .eq('key', 'topup_whatsapp')
          .maybeSingle();
      final v = (r?['value'] ?? '').toString().trim();
      return v.isEmpty ? null : v;
    } catch (_) {
      return null;
    }
  }

  /// مستوى التاجر لمستخدم (0 إذا ما موجود أو الميزة مو مفعّلة بعد بالسيرفر).
  static Future<int> merchantTier(String id) async {
    if (kSkipLogin) return 0;
    try {
      final r = await supabase
          .from('public_merchants')
          .select('merchant_tier')
          .eq('id', id)
          .maybeSingle();
      return r == null ? 0 : (r['merchant_tier'] as num).toInt();
    } catch (_) {
      return 0;
    }
  }

  /// اسم وصورة البائع (عرض عام بدون رقم الهاتف).
  static Future<Json> seller(String id) async {
    if (kSkipLogin) return {};
    try {
      final row = await supabase
          .from('public_profiles')
          .select('display_name,avatar_path')
          .eq('id', id)
          .maybeSingle();
      final out = <String, dynamic>{...?row};
      final path = out['avatar_path'];
      if (path is String && path.isNotEmpty) {
        out['avatar_url'] = supabase.storage.from('avatars').getPublicUrl(path);
      }
      out['merchant_tier'] = await merchantTier(id);
      return out;
    } catch (_) {
      return {};
    }
  }

  static bool get loggedIn =>
      kSkipLogin ||
      (supabase.auth.currentUser != null &&
          !(supabase.auth.currentUser!.isAnonymous));
  static String get myId =>
      kSkipLogin ? 'me' : (supabase.auth.currentUser?.id ?? '');

  static final Map<int, Json> catById = {};
  static final Set<String> favs = <String>{};

  static Json? catOf(dynamic id) {
    final key = id is num ? id.toInt() : null;
    return catById[key];
  }

  static Future<List<Json>> banners() async {
    if (kSkipLogin) return <Json>[];
    try {
      final rows = await supabase
          .from('home_banners')
          .select('id,image_url')
          .eq('is_active', true)
          .order('sort_order', ascending: true);
      return List<Json>.from(rows);
    } catch (_) {
      return <Json>[];
    }
  }

  static Future<List<Json>> categories() async {
    List<Json> list;
    if (kSkipLogin) {
      list = Demo.categories;
    } else {
      final rows = await supabase
          .from('categories')
          .select('id,name_ar,icon')
          .eq('is_active', true)
          .order('sort_order', ascending: true);
      list = List<Json>.from(rows);
    }
    const hidden = {
      'الرياضة والهوايات',
      'أخرى',
    };
    list = list.where((c) => !hidden.contains('${c['name_ar']}')).toList();
    for (final c in list) {
      catById[(c['id'] as num).toInt()] = c;
    }
    return list;
  }

  static Future<List<Json>> governorates() async {
    if (kSkipLogin) {
      return [
        for (var i = 0; i < Demo.governorates.length; i++)
          {'id': i + 1, 'name_ar': Demo.governorates[i]},
      ];
    }
    final rows = await supabase
        .from('governorates')
        .select('id,name_ar')
        .eq('is_active', true)
        .order('name_ar', ascending: true);
    return List<Json>.from(rows);
  }

  static const _cols =
      'id,seller_id,status,title,description,price,currency,negotiable,condition,attributes,created_at,category_id,governorate_id,governorates(name_ar),ad_promotions(ends_at),ad_images(storage_path,display_order)';

  static Future<List<Json>> ads({
    int? categoryId,
    String term = '',
    bool mine = false,
    Set<String>? ids,
  }) async {
    if (ids != null && ids.isEmpty) return [];
    List<Json> list;
    if (kSkipLogin) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      list = Demo.ads.where((a) {
        if (mine) {
          if (a['seller_id'] != 'me') return false;
        } else if (a['status'] != 'active') {
          return false;
        }
        if (categoryId != null && a['category_id'] != categoryId) return false;
        if (ids != null && !ids.contains(a['id'])) return false;
        return true;
      }).toList();
    } else {
      var f = supabase.from('ads').select(_cols);
      if (mine) {
        f = f.eq('seller_id', myId).neq('status', 'hidden');
      } else {
        f = f.eq('status', 'active');
      }
      if (categoryId != null) f = f.eq('category_id', categoryId);
      if (ids != null) f = f.inFilter('id', ids.toList());
      final rows = await f.order('created_at', ascending: false).limit(80);
      list = List<Json>.from(rows);
      // الإعلانات المروّجة الفعّالة تنجلب دائماً حتى لو كانت قديمة (خارج آخر 80)
      if (!mine) {
        try {
          var pf = supabase
              .from('ads')
              .select(_cols.replaceFirst(
                  'ad_promotions(ends_at)', 'ad_promotions!inner(ends_at)'))
              .eq('status', 'active')
              .gt('ad_promotions.ends_at',
                  DateTime.now().toUtc().toIso8601String());
          if (categoryId != null) pf = pf.eq('category_id', categoryId);
          if (ids != null) pf = pf.inFilter('id', ids.toList());
          final prow = await pf.order('created_at', ascending: false);
          final have = {for (final a in list) '${a['id']}'};
          for (final a in prow) {
            if (!have.contains('${a['id']}')) list.add(Json.from(a));
          }
        } catch (_) {}
      }
    }
    for (final r in list) {
      final ims = r['ad_images'];
      if (ims is List && ims.isNotEmpty) {
        final sorted = List<Json>.from(ims)
          ..sort((a, b) => ((a['display_order'] ?? 0) as num)
              .compareTo((b['display_order'] ?? 0) as num));
        r['images'] = [
          for (final x in sorted)
            supabase.storage
                .from('ad-images')
                .getPublicUrl('${x['storage_path']}'),
        ];
      }
      final pr = r['ad_promotions'];
      if (pr is List && pr.isNotEmpty) {
        String? best;
        for (final x in pr) {
          final e = '${x['ends_at']}';
          if (best == null || e.compareTo(best) > 0) best = e;
        }
        r['promoted_until'] = best;
      }
    }
    final promotedFirst = list.where(isPromoted).toList()
      ..sort((a, b) {
        // الأطول باقة (أبعد تاريخ انتهاء) أول، وعند التساوي الأحدث نشراً
        final ea = DateTime.tryParse('${a['promoted_until']}');
        final eb = DateTime.tryParse('${b['promoted_until']}');
        final c = (eb ?? DateTime(1970)).compareTo(ea ?? DateTime(1970));
        if (c != 0) return c;
        return '${b['created_at']}'.compareTo('${a['created_at']}');
      });
    final others = list.where((a) => !isPromoted(a)).toList();
    list = [...promotedFirst, ...others];
    final t = term.trim().toLowerCase();
    if (t.isNotEmpty) {
      list = list
          .where((r) =>
              '${r['title']} ${r['description']}'.toLowerCase().contains(t))
          .toList();
    }
    return list;
  }

  static Future<void> loadFavs() async {
    if (kSkipLogin || !loggedIn) return;
    final rows =
        await supabase.from('favorites').select('ad_id').eq('user_id', myId);
    favs
      ..clear()
      ..addAll(List<Json>.from(rows).map((r) => '${r['ad_id']}'));
  }

  static Future<void> toggleFav(String adId) async {
    final adding = !favs.contains(adId);
    if (adding) {
      favs.add(adId);
    } else {
      favs.remove(adId);
    }
    if (kSkipLogin) return;
    try {
      if (adding) {
        await supabase
            .from('favorites')
            .insert({'user_id': myId, 'ad_id': adId});
      } else {
        await supabase
            .from('favorites')
            .delete()
            .eq('user_id', myId)
            .eq('ad_id', adId);
      }
    } catch (e) {
      if (adding) {
        favs.remove(adId);
      } else {
        favs.add(adId);
      }
      rethrow;
    }
  }

  /// عدد الرسائل غير المقروءة (للشارة الحمراء).
  static final ValueNotifier<int> unread = ValueNotifier<int>(0);

  /// عدد الإشعارات غير المقروءة (نقطة الجرس).
  static final ValueNotifier<int> unreadNotifs = ValueNotifier<int>(0);

  static Future<void> refreshUnreadNotifs() async {
    if (kSkipLogin || !loggedIn) {
      unreadNotifs.value = 0;
      return;
    }
    try {
      final rows = await supabase
          .from('notifications')
          .select('id')
          .filter('read_at', 'is', null)
          .limit(100);
      unreadNotifs.value = (rows as List).length;
    } catch (_) {}
  }

  static Future<void> refreshUnread() async {
    refreshUnreadNotifs();
    if (kSkipLogin || !loggedIn) {
      unread.value = 0;
      return;
    }
    try {
      final r = await supabase.rpc('my_unread_count');
      unread.value = (r as num).toInt();
    } catch (_) {}
  }

  static Future<void> markRead(String convId) async {
    if (kSkipLogin) return;
    try {
      await supabase.rpc('mark_conversation_read', params: {'p_conv': convId});
    } catch (_) {}
    await refreshUnread();
  }

  static Future<List<Json>> conversations() async {
    if (kSkipLogin) {
      return Demo.conversations.map((c) {
        final m = Demo.messages[c['id']] ?? [];
        return <String, dynamic>{
          'id': c['id'],
          'title': c['title'],
          'last': m.isEmpty ? 'ابدأ المحادثة' : '${m.last['body']}',
          'time': m.isEmpty ? '' : timeAgo(m.last['sent_at']),
          'unread': 0,
        };
      }).toList();
    }
    final rows = await supabase.rpc('my_conversations');
    return List<Json>.from(rows).map((c) {
      final path = c['other_avatar'];
      final name = '${c['other_name'] ?? ''}'.trim();
      return <String, dynamic>{
        'id': c['id'],
        'title': c['ad_title'] == null ? 'محادثة' : '${c['ad_title']}',
        'name': name,
        'avatar_url': (path is String && path.isNotEmpty)
            ? supabase.storage.from('avatars').getPublicUrl(path)
            : null,
        'last': c['last_body'] == null ? 'ابدأ المحادثة' : '${c['last_body']}',
        'time': timeAgo(c['last_at']),
        'unread': (c['unread'] as num?)?.toInt() ?? 0,
      };
    }).toList();
  }

  static Future<String> openConversation(Json ad) async {
    if (kSkipLogin) {
      for (final c in Demo.conversations) {
        if (c['ad_id'] == ad['id']) return '${c['id']}';
      }
      final id = 'c${DateTime.now().microsecondsSinceEpoch}';
      Demo.conversations.insert(
        0,
        {'id': id, 'ad_id': ad['id'], 'title': ad['title']},
      );
      Demo.messages[id] = [];
      return id;
    }
    final id = await supabase.rpc(
      'get_or_create_conversation',
      params: {'p_ad_id': ad['id'], 'p_seller_id': ad['seller_id']},
    );
    return '$id';
  }

  static Future<List<Json>> notifications() async {
    if (kSkipLogin) {
      return [
        {
          'id': 'n1',
          'title': 'أهلاً بك في سوقنا',
          'body': 'ابدأ بتصفح الإعلانات أو انشر إعلانك الأول.',
          'read_at': null,
          'created_at': DateTime.now().toIso8601String(),
        },
      ];
    }
    final rows = await supabase
        .from('notifications')
        .select('id,title,body,read_at,created_at')
        .order('created_at', ascending: false)
        .limit(100);
    return List<Json>.from(rows);
  }

  /// تعليم إشعار واحد كمقروء (عند الضغط عليه).
  static Future<void> markNotificationRead(String id) async {
    if (kSkipLogin) {
      if (unreadNotifs.value > 0) unreadNotifs.value--;
      return;
    }
    try {
      await supabase
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id)
          .filter('read_at', 'is', null);
    } catch (_) {}
    refreshUnreadNotifs();
  }

  static Future<void> markNotificationsRead() async {
    if (kSkipLogin) return;
    try {
      await supabase
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .filter('read_at', 'is', null);
    } catch (_) {}
    unreadNotifs.value = 0;
  }

  static Future<List<Json>> messages(String convId) async {
    if (kSkipLogin) return List<Json>.from(Demo.messages[convId] ?? []);
    final rows = await supabase
        .from('messages')
        .select('id,sender_id,body,sent_at,read_at')
        .eq('conversation_id', convId)
        .order('sent_at', ascending: true);
    return List<Json>.from(rows);
  }

  static Future<void> sendMessage(String convId, String body) async {
    if (kSkipLogin) {
      final list = Demo.messages.putIfAbsent(convId, () => []);
      list.add({
        'sender_id': 'me',
        'body': body,
        'sent_at': DateTime.now().toIso8601String(),
      });
      Timer(const Duration(milliseconds: 1400), () {
        list.add({
          'sender_id': 'seller',
          'body': 'هلا بيك، الإعلان لسه متوفر. تحب تجي تشوفه؟',
          'sent_at': DateTime.now().toIso8601String(),
        });
      });
      return;
    }
    await supabase.from('messages').insert(
      {'conversation_id': convId, 'sender_id': myId, 'body': body},
    );
  }

  /// ينشر الإعلان ويرجع حالته: active (منشور) أو pending (قيد المراجعة).
  static Future<String> createAd(
    Json d,
    List<XFile> files,
    List<Uint8List> bytes,
  ) async {
    if (kSkipLogin) {
      Demo.ads.insert(0, {
        'id': 'a${DateTime.now().microsecondsSinceEpoch}',
        'seller_id': 'me',
        'status': 'active',
        'created_at': DateTime.now().toIso8601String(),
        'title': d['title'],
        'description': d['description'],
        'price': d['price'],
        'currency': d['currency'],
        'negotiable': d['negotiable'],
        'condition': d['condition'],
        'attributes': d['attributes'] ?? <String, dynamic>{},
        'category_id': d['category_id'],
        'governorate': d['governorate_name'] ?? '',
        'images': bytes,
      });
      return 'active';
    }
    final uid = myId;
    final row = await supabase
        .from('ads')
        .insert({
          'seller_id': uid,
          'category_id': d['category_id'],
          'governorate_id': d['governorate_id'],
          'title': d['title'],
          'description': d['description'],
          'price': d['price'],
          'currency': d['currency'],
          'negotiable': d['negotiable'],
          'condition': d['condition'],
          'attributes': d['attributes'] ?? <String, dynamic>{},
          'status': 'active',
        })
        .select('id,status')
        .single();
    for (var i = 0; i < files.length; i++) {
      final name = files[i].name.toLowerCase();
      final ext = name.endsWith('.png')
          ? 'png'
          : (name.endsWith('.webp') ? 'webp' : 'jpg');
      final mime = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
      final path = '$uid/${DateTime.now().microsecondsSinceEpoch}_$i.$ext';
      await supabase.storage.from('ad-images').uploadBinary(
            path,
            bytes[i],
            fileOptions: FileOptions(contentType: mime),
          );
      await supabase.from('ad_images').insert(
        {'ad_id': row['id'], 'storage_path': path, 'display_order': i},
      );
    }
    return '${row['status']}';
  }

  /// تعديل إعلان. يبقى منشوراً مباشرة بدون مراجعة.
  static Future<String> updateAd(Json ad, Json d, {List<Uint8List>? bytes}) async {
    if (kSkipLogin) {
      ad['title'] = d['title'];
      ad['description'] = d['description'];
      ad['price'] = d['price'];
      ad['currency'] = d['currency'];
      ad['negotiable'] = d['negotiable'];
      ad['condition'] = d['condition'];
      ad['category_id'] = d['category_id'];
      ad['governorate'] = d['governorate_name'] ?? '';
      if (bytes != null) ad['images'] = List<Uint8List>.from(bytes);
      return 'active';
    }
    final upd = await supabase.from('ads').update({
      'category_id': d['category_id'],
      'governorate_id': d['governorate_id'],
      'title': d['title'],
      'description': d['description'],
      'price': d['price'],
      'currency': d['currency'],
      'negotiable': d['negotiable'],
      'condition': d['condition'],
      'attributes': d['attributes'] ?? <String, dynamic>{},
    }).eq('id', ad['id']).eq('seller_id', myId).select('status');
    ad['title'] = d['title'];
    ad['description'] = d['description'];
    ad['price'] = d['price'];
    ad['currency'] = d['currency'];
    ad['negotiable'] = d['negotiable'];
    ad['condition'] = d['condition'];
    ad['attributes'] = d['attributes'] ?? <String, dynamic>{};
    ad['category_id'] = d['category_id'];
    ad['governorate_id'] = d['governorate_id'];
    final st = upd.isNotEmpty ? '${upd.first['status']}' : 'active';
    ad['status'] = st;
    return st;
  }

  /// مسح إعلان. بالنسخة الحقيقية يتخفّى (hidden) لأن قاعدة البيانات ما تسمح بالحذف النهائي.
  static Future<void> deleteAd(Json ad) async {
    if (kSkipLogin) {
      Demo.ads.removeWhere((a) => a['id'] == ad['id']);
      favs.remove('${ad['id']}');
      return;
    }
    await supabase
        .from('ads')
        .update({'status': 'hidden'})
        .eq('id', ad['id'])
        .eq('seller_id', myId);
    favs.remove('${ad['id']}');
  }

  static Future<void> report(String adId, String reason) async {
    if (kSkipLogin) return;
    await supabase
        .from('reports')
        .insert({'reporter_id': myId, 'ad_id': adId, 'reason': reason});
  }

  // ── الملف الشخصي ──

  static const nameCooldown = Duration(days: 7);

  static Future<Json> profile() async {
    if (kSkipLogin) {
      return {
        'display_name': LocalProfile.name,
        'phone': '',
        'avatar_bytes': LocalProfile.avatar,
        'name_changed_at': LocalProfile.nameChangedAt?.toIso8601String(),
        'points': LocalProfile.points,
      };
    }
    final u = supabase.auth.currentUser;
    if (u == null) return {'display_name': '', 'phone': ''};
    final row = await supabase
        .from('profiles')
        .select('display_name,phone,avatar_path,name_changed_at')
        .eq('id', u.id)
        .maybeSingle();
    final out = <String, dynamic>{...?row};
    final path = out['avatar_path'];
    if (path is String && path.isNotEmpty) {
      out['avatar_url'] =
          supabase.storage.from('avatars').getPublicUrl(path);
    }
    out['phone'] = out['phone'] ?? u.phone ?? '';
    out['merchant_tier'] = await merchantTier(u.id);
    return out;
  }

  /// الوقت المتبقي قبل السماح بتغيير الاسم (null = مسموح الآن).
  static Duration? nameCooldownLeft(Json p) {
    final at = DateTime.tryParse('${p['name_changed_at']}')?.toLocal();
    if (at == null) return null;
    final left = at.add(nameCooldown).difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  static Future<void> saveProfile({
    String? name,
    Uint8List? avatar,
    String ext = 'jpg',
  }) async {
    if (kSkipLogin) {
      if (name != null) {
        LocalProfile.name = name;
        LocalProfile.nameChangedAt = DateTime.now();
      }
      if (avatar != null) LocalProfile.avatar = avatar;
      LocalProfile.save();
      return;
    }
    final uid = myId;
    final upd = <String, dynamic>{};
    if (avatar != null) {
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await supabase.storage.from('avatars').uploadBinary(
            path,
            avatar,
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      upd['avatar_path'] = path;
    }
    if (name != null) {
      upd['display_name'] = name;
      upd['name_changed_at'] = DateTime.now().toUtc().toIso8601String();
    }
    if (upd.isNotEmpty) {
      await supabase.from('profiles').update(upd).eq('id', uid);
    }
  }

  // ── النقاط والترويج ──

  static const promoPackages = <Map<String, int>>[
    {'days': 1, 'points': 20},
    {'days': 3, 'points': 50},
    {'days': 7, 'points': 100},
    {'days': 30, 'points': 350}, // شهر
    {'days': 180, 'points': 1500}, // 6 أشهر
  ];

  static bool isPromoted(Json ad) {
    final d = DateTime.tryParse('${ad['promoted_until']}');
    return d != null && d.isAfter(DateTime.now());
  }

  static Future<int> points() async {
    if (kSkipLogin) return LocalProfile.points;
    try {
      final r = await supabase
          .from('user_points')
          .select('balance')
          .eq('user_id', myId)
          .maybeSingle();
      return r == null ? 0 : (r['balance'] as num).toInt();
    } catch (_) {
      return 0;
    }
  }

  /// تبرع بنقاط التطبيق. يرجع الرصيد الجديد.
  static Future<int> donatePoints(int amount) async {
    if (amount <= 0) throw Exception('INVALID_AMOUNT');
    if (kSkipLogin) {
      if (LocalProfile.points < amount) {
        throw Exception('NOT_ENOUGH_POINTS');
      }
      LocalProfile.points -= amount;
      LocalProfile.save();
      return LocalProfile.points;
    }
    final r = await supabase.rpc(
      'donate_points',
      params: {'p_points': amount},
    );
    return (r as num).toInt();
  }

  /// تبرع بالبطاقة. لحد ما تنربط بوابة دفع حقيقية ما يتم أي سحب.
  /// لا ترسل رقم البطاقة لأي مكان إلا لبوابة دفع معتمدة.
  static Future<void> donateByCard(int amountIQD) async {
    throw Exception('GATEWAY_NOT_CONNECTED');
  }

  /// شحن المحفظة بالبطاقة. لازم بوابة دفع حقيقية، وبعد نجاح الدفع تنضاف النقاط
  /// (المبلغ ÷ kPointValueIQD) من السيرفر مو من التطبيق.
  static Future<void> topUpByCard(int amountIQD) async {
    if (kSkipLogin) {
      // وضع تجريبي: يضيف النقاط محلياً بدون أي سحب حقيقي
      LocalProfile.points += amountIQD ~/ kPointValueIQD;
      LocalProfile.save();
      return;
    }
    // 1) السيرفر ينشئ الفاتورة ويرجع رابط صفحة الدفع الآمنة (Mastercard / Google Pay)
    final res = await supabase.functions
        .invoke('quick-handler', body: {'amount_iqd': amountIQD});
    final data = res.data as Map;
    final invoiceId = '${data['invoice_id']}';
    final ok = await launchUrl(Uri.parse('${data['redirect_url']}'),
        mode: LaunchMode.externalApplication);
    if (!ok) throw Exception('CANNOT_OPEN_CHECKOUT');
    // 2) ننتظر تأكيد السيرفر (الـ webhook هو اللي يضيف الرصيد، مو التطبيق)
    for (var i = 0; i < 60; i++) {
      await Future.delayed(const Duration(seconds: 3));
      final r = await supabase
          .from('payment_invoices')
          .select('status')
          .eq('id', invoiceId)
          .maybeSingle();
      final st = r?['status'];
      if (st == 'paid') return;
      if (st == 'failed' || st == 'cancelled') {
        throw Exception('PAYMENT_FAILED');
      }
    }
    throw Exception('PAYMENT_PENDING');
  }

  /// حذف الحساب. بالنسخة الحقيقية يستدعي الدالة delete_my_account (migration 005).
  static Future<void> deleteAccount() async {
    if (kSkipLogin) {
      Demo.ads.removeWhere((a) => a['seller_id'] == 'me');
      favs.clear();
      LocalProfile.clearAll();
      return;
    }
    // مسح الملفات عن طريق Storage API (سوبابيس يمنع مسحها من SQL)
    final uid = supabase.auth.currentUser?.id;
    if (uid != null) {
      try {
        final imgs = await supabase
            .from('ad_images')
            .select('storage_path, ads!inner(seller_id)')
            .eq('ads.seller_id', uid);
        final paths = <String>[
          for (final r in imgs as List)
            if ('${r['storage_path'] ?? ''}'.isNotEmpty) '${r['storage_path']}',
        ];
        if (paths.isNotEmpty) {
          await supabase.storage.from('ad-images').remove(paths);
        }
      } catch (_) {}
      try {
        final prof = await supabase
            .from('profiles')
            .select('avatar_path')
            .eq('id', uid)
            .maybeSingle();
        final ap = '${prof?['avatar_path'] ?? ''}';
        if (ap.isNotEmpty) {
          await supabase.storage.from('avatars').remove([ap]);
        }
      } catch (_) {}
    }
    await supabase.rpc('delete_my_account');
    await supabase.auth.signOut();
    favs.clear();
  }

  static Future<int> promoteAd(Json ad, int days, int cost) async {
    if (kSkipLogin) {
      if (LocalProfile.points < cost) {
        throw Exception('NOT_ENOUGH_POINTS');
      }
      LocalProfile.points -= cost;
      LocalProfile.save();
      final cur = DateTime.tryParse('${ad['promoted_until']}');
      final start =
          (cur != null && cur.isAfter(DateTime.now())) ? cur : DateTime.now();
      ad['promoted_until'] = start.add(Duration(days: days)).toIso8601String();
      return LocalProfile.points;
    }
    final r = await supabase.rpc(
      'promote_ad',
      params: {'p_ad_id': ad['id'], 'p_days': days},
    );
    return (r as num).toInt();
  }

  // ── الدعم (تذاكر) ──

  static final List<Json> _ticketsDemo = [];
  static final Map<String, List<Json>> _ticketMsgsDemo = {};
  static final Map<String, String> _signedCache = {};

  static Future<List<Json>> myTickets() async {
    if (kSkipLogin) return List<Json>.from(_ticketsDemo.reversed);
    final rows = await supabase
        .from('support_tickets')
        .select('id,subject,status,last_from_admin,created_at,updated_at')
        .eq('user_id', myId)
        .order('updated_at', ascending: false);
    final list = List<Json>.from(rows);
    // المفتوحة أولاً ثم المغلقة
    list.sort((a, b) {
      final ao = a['status'] == 'open' ? 0 : 1;
      final bo = b['status'] == 'open' ? 0 : 1;
      if (ao != bo) return ao - bo;
      return '${b['updated_at']}'.compareTo('${a['updated_at']}');
    });
    return list;
  }

  static Future<List<Json>> ticketMessages(String ticketId) async {
    if (kSkipLogin) return List<Json>.from(_ticketMsgsDemo[ticketId] ?? []);
    final rows = await supabase
        .from('support_messages')
        .select('id,from_admin,body,image_path,sent_at')
        .eq('ticket_id', ticketId)
        .order('sent_at', ascending: true);
    return List<Json>.from(rows);
  }

  static Future<Json> ticketById(String ticketId) async {
    if (kSkipLogin) {
      return _ticketsDemo.firstWhere((t) => t['id'] == ticketId);
    }
    final row = await supabase
        .from('support_tickets')
        .select('id,subject,status,last_from_admin,created_at,updated_at')
        .eq('id', ticketId)
        .single();
    return Json.from(row);
  }

  /// يفتح تذكرة جديدة مع أول رسالة (وصورة اختيارية) ويرجع التذكرة.
  static Future<Json> createTicket(
    String body, {
    Uint8List? image,
    String ext = 'jpg',
  }) async {
    final subject = body.length > 60 ? body.substring(0, 60) : body;
    if (kSkipLogin) {
      final t = <String, dynamic>{
        'id': 'demo_${DateTime.now().microsecondsSinceEpoch}',
        'subject': subject,
        'status': 'open',
        'last_from_admin': false,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };
      _ticketsDemo.add(t);
      _ticketMsgsDemo['${t['id']}'] = [];
      await sendTicketMessage('${t['id']}', body, image: image, ext: ext);
      return t;
    }
    final row = await supabase
        .from('support_tickets')
        .insert({'user_id': myId, 'subject': subject, 'status': 'open'})
        .select('id,subject,status,last_from_admin,created_at,updated_at')
        .single();
    final t = Json.from(row);
    try {
      await sendTicketMessage('${t['id']}', body, image: image, ext: ext);
    } catch (e) {
      // لا نترك تذكرة فارغة إذا فشل الإرسال
      try {
        await supabase.from('support_tickets').delete().eq('id', t['id']);
      } catch (_) {}
      rethrow;
    }
    return t;
  }

  static Future<void> sendTicketMessage(
    String ticketId,
    String body, {
    Uint8List? image,
    String ext = 'jpg',
  }) async {
    final text = body.trim().isEmpty ? '📷 صورة' : body.trim();
    if (kSkipLogin) {
      (_ticketMsgsDemo[ticketId] ??= []).add({
        'from_admin': false,
        'body': text,
        'sent_at': DateTime.now().toIso8601String(),
      });
      return;
    }
    String? path;
    if (image != null) {
      final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
      path = '$myId/${DateTime.now().microsecondsSinceEpoch}.$ext';
      await supabase.storage.from('support-images').uploadBinary(
            path,
            image,
            fileOptions: FileOptions(contentType: mime),
          );
    }
    await supabase.from('support_messages').insert({
      'ticket_id': ticketId,
      'user_id': myId,
      'sender_id': myId,
      'from_admin': false,
      'body': text,
      if (path != null) 'image_path': path,
    });
  }

  static Future<void> closeTicket(String ticketId) async {
    if (kSkipLogin) {
      for (final t in _ticketsDemo) {
        if (t['id'] == ticketId) t['status'] = 'closed';
      }
      return;
    }
    await supabase
        .from('support_tickets')
        .update({'status': 'closed'})
        .eq('id', ticketId)
        .eq('user_id', myId);
  }

  static Future<String?> supportImageUrl(String path) async {
    if (kSkipLogin) return null;
    final cached = _signedCache[path];
    if (cached != null) return cached;
    final url =
        await supabase.storage.from('support-images').createSignedUrl(path, 3600);
    _signedCache[path] = url;
    return url;
  }
}

// ───────────────────────── تسجيل الدخول (مؤجل) ─────────────────────────

class LoginRequiredScreen extends StatelessWidget {
  const LoginRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تسجيل الدخول')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 64, color: primary),
            const SizedBox(height: 16),
            const Text(
              'هذه الميزة تحتاج إلى تسجيل الدخول',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'يمكنك تصفح سوقنا بحرية، وسجّل الدخول لاستخدام هذه الميزة.',
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
              ),
              icon: const Icon(Icons.login),
              label: const Text('تسجيل الدخول'),
            ),
          ],
        ),
      ),
    ),
  );
}

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final fullName = TextEditingController();
  final phone = TextEditingController();
  final pass = TextEditingController();
  bool registerMode = false, busy = false, hide = true;

  Future<void> submit() async {
    final name = fullName.text.trim();
    if (registerMode && (name.length < 2 || name.length > 30)) {
      snack(context, 'اكتب اسمك ولقبك (من 2 إلى 30 حرف)');
      return;
    }
    final digits = Repo.normalizePhone(phone.text);
    if (digits == null) {
      snack(context, 'اكتب رقم الهاتف بشكل صحيح مثل 07701234567');
      return;
    }
    if (pass.text.length < 6) {
      snack(context, 'كلمة المرور لازم تكون 6 أحرف أو أرقام على الأقل');
      return;
    }
    setState(() => busy = true);
    try {
      if (registerMode) {
        await Repo.signUpWithPhone(digits, pass.text, name: name);
      } else {
        await Repo.signInWithPhone(digits, pass.text);
      }
      await Repo.loadFavs();
      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const MainShell()),
        );
      }
    } catch (e) {
      final m = '$e'.toLowerCase();
      String msg;
      if (m.contains('confirmation_required')) {
        msg = 'التسجيل يحتاج تفعيل: عطّل Confirm email من إعدادات Supabase';
      } else if (m.contains('already') || m.contains('registered')) {
        msg = 'هذا الرقم مسجّل من قبل، سجّل دخول';
      } else if (m.contains('invalid login') || m.contains('invalid_credentials')) {
        msg = 'رقم الهاتف أو كلمة المرور غير صحيحة';
      } else {
        msg = 'تعذر الدخول: $e';
      }
      if (mounted) snack(context, msg);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  InputDecoration deco(String label, IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: Icon(icon, color: primary),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: border(Colors.black12),
      enabledBorder: border(Colors.black12),
      focusedBorder: border(primary, 2),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Navigator.of(context).canPop() ? AppBar() : null,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withOpacity(0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Image.asset('assets/app_icon.png', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'سوقنا',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              const Text(
                'بيع واشتري بالقرب منك',
                style: TextStyle(color: Colors.black54, fontSize: 14),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.72),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withOpacity(0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        registerMode ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (registerMode) ...[
                      TextField(
                        controller: fullName,
                        textInputAction: TextInputAction.next,
                        maxLength: 30,
                        decoration: deco('الاسم واللقب', Icons.person_outline),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: deco('رقم الهاتف', Icons.phone_outlined),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pass,
                      obscureText: hide,
                      keyboardType: TextInputType.visiblePassword,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\x21-\x7E]')),
                      ],
                      onSubmitted: (_) => busy ? null : submit(),
                      decoration: deco(
                        'كلمة المرور',
                        Icons.lock_outline,
                        suffix: IconButton(
                          icon: Icon(
                            hide ? Icons.visibility_off : Icons.visibility,
                            color: Colors.black45,
                          ),
                          onPressed: () => setState(() => hide = !hide),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'كلمة المرور: أحرف إنكليزية وأرقام فقط',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black45),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Opacity(
                      opacity: busy ? 0.7 : 1,
                      child: Container(
                        width: double.infinity,
                        height: 54,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            colors: [primary, primaryDark],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withOpacity(0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: busy ? null : submit,
                            child: Center(
                              child: Text(
                                busy
                                    ? 'يرجى الانتظار...'
                                    : (registerMode
                                        ? 'إنشاء حساب'
                                        : 'تسجيل الدخول'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => registerMode = !registerMode),
                child: Text(
                  registerMode
                      ? 'عندي حساب؟ سجّل دخول'
                      : 'مستخدم جديد؟ أنشئ حساب',
                  style: const TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────── الهيكل الرئيسي ─────────────────────────

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;
  Timer? unreadTimer;

  @override
  void dispose() {
    unreadTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    Repo.refreshUnread();
    unreadTimer =
        Timer.periodic(const Duration(seconds: 6), (_) => Repo.refreshUnread());
    Repo.loadFavs().then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});
  }

  Widget get currentPage {
    if ((index == 2 || index == 3) && !Repo.loggedIn) {
      return const LoginRequiredScreen();
    }
    switch (index) {
      case 0:
        return HomeScreen(
          onSeeAllCategories: () => setState(() => index = 1),
          onFavorites: () => setState(() => index = 2),
        );
      case 1:
        return const CategoriesScreen();
      case 2:
        return const FavoritesScreen();
      case 3:
        return const ChatsScreen();
      default:
        return const ProfileScreen();
    }
  }

  Future<void> openCreateAd() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateAdScreen()),
    );
    if (mounted) setState(() {});
  }

  /// عنصر في الشريط السفلي: بلاطة 3D. غير المحدد باهت وناعم، والمحدد ملوّن ويرتفع مع اسمه.
  Widget navItem(
    int i,
    IconData icon,
    String label,
    List<Color> colors,
  ) {
    final sel = index == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => index = i),
        child: SizedBox(
          height: 96,
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutBack,
                bottom: sel ? 36 : 26,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: FadeTransition(opacity: anim, child: child),
                  ),
                  child: sel
                      ? Icon3D(
                          key: ValueKey('on$i'),
                          icon: icon,
                          colors: colors,
                          size: 52,
                        )
                      : _SoftTile(
                          key: ValueKey('off$i'),
                          icon: icon,
                          color: colors.last,
                        ),
                ),
              ),
              if (i == 3)
                Positioned(
                  bottom: sel ? 80 : 66,
                  child: ValueListenableBuilder<int>(
                    valueListenable: Repo.unread,
                    builder: (_, n, __) => n <= 0
                        ? const SizedBox.shrink()
                        : Transform.translate(
                            offset: const Offset(18, 0),
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              height: 20,
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: mat.Text(
                                n > 99 ? '99+' : '$n',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              Positioned(
                bottom: 17,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: sel ? 1 : 0,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.last,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// زر الإضافة في منتصف الشريط: دائرة برتقالية بارزة بحلقة بيضاء.
  Widget addItem() => Expanded(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: openCreateAd,
      child: SizedBox(
        height: 96,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: 30,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x33FF6A00),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon3D(
                  icon: Icons.add_rounded,
                  colors: [Color(0xFFFFB066), Color(0xFFFF6A00)],
                  size: 56,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget bottomBar() => SafeArea(
    top: false,
    child: SizedBox(
      height: 96,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            height: 68,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Color(0xFFF3F0FF)],
                ),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x404F46E5),
                    blurRadius: 30,
                    offset: Offset(0, 12),
                  ),
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            left: 18,
            right: 18,
            child: Row(
              children: [
                navItem(0, Icons.storefront_rounded, 'الرئيسية',
                    const [Color(0xFFA394FF), primary]),
                navItem(1, Icons.widgets_rounded, 'الأقسام',
                    const [Color(0xFF7CCBFF), Color(0xFF2D7DD2)]),
                addItem(),
                navItem(3, Icons.forum_rounded, 'المحادثات',
                    const [Color(0xFF6BEBBE), Color(0xFF12A37A)]),
                navItem(4, Icons.account_circle_rounded, 'حسابي',
                    const [Color(0xFFFF8FC2), Color(0xFFD6336C)]),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  DateTime? _lastBack;

  /// زر الرجوع: من أي تبويب يرجع للرئيسية، ومن الرئيسية يحتاج ضغطتين للخروج.
  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    if (index != 0) {
      setState(() => index = 0);
      return;
    }
    final now = DateTime.now();
    final last = _lastBack;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    snack(context, 'اضغط رجوع مرة ثانية للخروج من التطبيق');
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: _onBack,
    child: Scaffold(
      extendBody: true,
      body: currentPage,
      bottomNavigationBar: bottomBar(),
    ),
  );
}

/// بلاطة ناعمة بارزة قليلاً (حالة غير محدد) للشريط السفلي.
class _SoftTile extends StatelessWidget {
  const _SoftTile({super.key, required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, color.withOpacity(0.12)],
      ),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: [
        BoxShadow(
          color: color.withOpacity(0.22),
          blurRadius: 10,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Icon(icon, size: 23, color: color.withOpacity(0.75)),
  );
}

// ───────────────────────── مكونات مشتركة ─────────────────────────

class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.category,
    required this.onTap,
    this.size = 58,
  });
  final Json category;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        catIcon3D(category, size),
        const SizedBox(height: 9),
        Text(
          '${category['name_ar']}',
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class AdCard extends StatefulWidget {
  const AdCard({super.key, required this.ad, required this.onTap});
  final Json ad;
  final VoidCallback onTap;

  @override
  State<AdCard> createState() => _AdCardState();
}

class _AdCardState extends State<AdCard> {
  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final id = '${ad['id']}';
    final fav = Repo.favs.contains(id);
    final images = ad['images'];
    final hasImg = images is List && images.isNotEmpty;
    final gov = govOf(ad);
    final grad = gradOfCategoryId(ad['category_id']);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A4F46E5),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(20),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [
                              grad.first.withOpacity(0.28),
                              grad.last.withOpacity(0.12),
                            ],
                          ),
                        ),
                        child: hasImg
                            ? adImage(
                                images[0],
                                fit: BoxFit.cover,
                                width: double.infinity,
                              )
                            : Center(
                                child: Icon3D(
                                  icon: iconOfCategoryId(ad['category_id']),
                                  colors: grad,
                                  size: 68,
                                ),
                              ),
                      ),
                    ),
                    if (Repo.isPromoted(ad))
                      PositionedDirectional(
                        top: 8,
                        start: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFB066), Color(0xFFFF6A00)],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x55FF6A00),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.star_rounded,
                                  color: Colors.white, size: 13),
                              SizedBox(width: 3),
                              Text(
                                'مميز',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    PositionedDirectional(
                      top: 8,
                      end: 8,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () async {
                          if (!await ensureLogin(context)) return;
                          try {
                            await Repo.toggleFav(id);
                          } catch (e) {
                            if (context.mounted) {
                              snack(context, 'تعذر التحديث: $e');
                            }
                          }
                          if (mounted) setState(() {});
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(color: Colors.black12, blurRadius: 6),
                            ],
                          ),
                          child: Icon(
                            fav ? Icons.favorite : Icons.favorite_border,
                            color: fav ? Colors.red : Colors.black45,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${ad['title']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          height: 1.25,
                        ),
                      ),
                      Text(
                        priceText(ad),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: priceColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 14, color: Colors.black45),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              gov.isEmpty ? 'العراق' : gov,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5, color: Colors.black54),
                            ),
                          ),
                          Text(
                            timeAgo(ad['created_at']).replaceFirst('منذ ', ''),
                            maxLines: 1,
                            style: const TextStyle(
                                fontSize: 10.5, color: Colors.black38),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 64, color: Colors.black26),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54)),
      ],
    ),
  );
}

/// قائمة إعلانات قابلة للتحديث بالسحب.
class AdsFeed extends StatefulWidget {
  const AdsFeed({
    super.key,
    required this.loader,
    required this.emptyText,
    this.emptyIcon = Icons.inventory_2_outlined,
  });
  final Future<List<Json>> Function() loader;
  final String emptyText;
  final IconData emptyIcon;

  @override
  State<AdsFeed> createState() => _AdsFeedState();
}

class _AdsFeedState extends State<AdsFeed> {
  late Future<List<Json>> future;

  @override
  void initState() {
    super.initState();
    future = widget.loader();
  }

  Future<void> reload() async {
    setState(() => future = widget.loader());
    await future.catchError((_) => <Json>[]);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Json>>(
    future: future,
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError) {
        return Center(
          child: EmptyState(
            icon: Icons.error_outline,
            text: 'تعذر تحميل الإعلانات: ${snap.error}',
          ),
        );
      }
      final ads = snap.data ?? [];
      return RefreshIndicator(
        onRefresh: reload,
        child: ads.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 80),
                  EmptyState(icon: widget.emptyIcon, text: widget.emptyText),
                ],
              )
            : GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 130),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.70,
                ),
                itemCount: ads.length,
                itemBuilder: (_, i) => AdCard(
                  ad: ads[i],
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdDetailsScreen(ad: ads[i]),
                      ),
                    );
                    if (mounted) reload();
                  },
                ),
              ),
      );
    },
  );
}

// ───────────────────────── الرئيسية ─────────────────────────

/// سلايدر إعلاني بالصفحة الرئيسية (الصور تُدار من لوحة الإدارة).
class HomeAdSlider extends StatefulWidget {
  const HomeAdSlider({super.key});

  @override
  State<HomeAdSlider> createState() => _HomeAdSliderState();
}

class _HomeAdSliderState extends State<HomeAdSlider> {
  final _pc = PageController();
  late final Future<List<Json>> _f = Repo.banners();
  Timer? _timer;
  int _i = 0;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pc.hasClients || _n < 2) return;
      _pc.animateToPage(
        (_i + 1) % _n,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  Widget _placeholder() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF6D5BFF), primaryDark],
          ),
        ),
        alignment: Alignment.center,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.campaign_rounded, color: Colors.white, size: 40),
            SizedBox(height: 6),
            Text(
              'مساحتك الإعلانية هنا',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Json>>(
        future: _f,
        builder: (context, snap) {
          final list = snap.data ?? <Json>[];
          final loading = snap.connectionState == ConnectionState.waiting;
          _n = list.length;
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(
                    height: 170,
                    width: double.infinity,
                    child: loading
                        ? Container(color: const Color(0xFFE9E7F7))
                        : list.isEmpty
                            ? _placeholder()
                            : PageView.builder(
                                controller: _pc,
                                itemCount: list.length,
                                onPageChanged: (v) => setState(() => _i = v),
                                itemBuilder: (_, k) => Image.network(
                                  '${list[k]['image_url']}',
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  loadingBuilder: (c, child, p) => p == null
                                      ? child
                                      : Container(
                                          color: const Color(0xFFE9E7F7)),
                                  errorBuilder: (_, __, ___) => _placeholder(),
                                ),
                              ),
                  ),
                ),
                if (list.length > 1) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var k = 0; k < list.length; k++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: k == _i ? 18 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: k == _i ? primary : const Color(0xFFCFCBEA),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onSeeAllCategories, this.onFavorites});
  final VoidCallback? onSeeAllCategories;
  final VoidCallback? onFavorites;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final search = TextEditingController();
  late Future<List<Json>> catsF;
  late Future<List<Json>> adsF;
  late Future<Json> profileF;

  @override
  void initState() {
    super.initState();
    profileF = Repo.profile();
    catsF = Repo.categories();
    adsF = _loadAds();
  }

  Future<List<Json>> _loadAds() async {
    await Repo.categories(); // لتعبئة أيقونات الأقسام قبل رسم الإعلانات
    return Repo.ads(term: search.text);
  }

  Future<void> reload() async {
    setState(() {
      profileF = Repo.profile();
      catsF = Repo.categories();
      adsF = _loadAds();
    });
    await adsF.catchError((_) => <Json>[]);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        // الهيدر ثابت فوق وما يتحرك مع السحب
        ProfileHeader(
          future: profileF,
          searchBar: SizedBox(
            height: 52,
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => reload(),
              decoration: InputDecoration(
                hintText: tt(context, 'ابحث عن منتج أو سيارة أو عقار...'),
                hintMaxLines: 1,
                prefixIcon: const Icon(Icons.search, color: primary),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward, color: primary),
                  onPressed: reload,
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          onNotifications: () => openNotifications(context),
          onFavorites: () {
            final f = widget.onFavorites;
            if (f != null) {
              f();
            } else {
              openFavorites(context);
            }
          },
        ),
        Expanded(
          child: RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          const HomeAdSlider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 12, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'تسوّق حسب القسم',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: widget.onSeeAllCategories,
                  child: const Text('كل الأقسام'),
                ),
              ],
            ),
          ),
          FutureBuilder<List<Json>>(
            future: catsF,
            builder: (context, cs) {
              if (!cs.hasData) {
                return const SizedBox(
                  height: 110,
                  child: Center(
                    child: SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              }
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.70,
                ),
                itemCount: cs.data!.length,
                itemBuilder: (_, i) => CategoryTile(
                  category: cs.data![i],
                  size: 52,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CategoryAdsScreen(category: cs.data![i]),
                    ),
                  ),
                ),
              );
            },
          ),
          FutureBuilder<List<Json>>(
            future: adsF,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return EmptyState(
                  icon: Icons.error_outline,
                  text: 'تعذر تحميل الإعلانات: ${snap.error}',
                );
              }
              final ads = snap.data ?? [];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'أحدث الإعلانات',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '${ads.length} إعلان',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  if (ads.isEmpty)
                    const Center(
                      child: EmptyState(
                        icon: Icons.inventory_2_outlined,
                        text: 'لا توجد إعلانات حالياً',
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.70,
                      ),
                      itemCount: ads.length,
                      itemBuilder: (_, i) => AdCard(
                        ad: ads[i],
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AdDetailsScreen(ad: ads[i]),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────── الأقسام ─────────────────────────

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الأقسام')),
    body: FutureBuilder<List<Json>>(
      future: Repo.categories(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return EmptyState(
            icon: Icons.error_outline,
            text: 'تعذر تحميل الأقسام: ${snap.error}',
          );
        }
        final cats = snap.data ?? [];
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 130),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.92,
          ),
          itemCount: cats.length,
          itemBuilder: (_, i) => Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.all(6),
            child: CategoryTile(
              category: cats[i],
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CategoryAdsScreen(category: cats[i]),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class CategoryAdsScreen extends StatefulWidget {
  const CategoryAdsScreen({super.key, required this.category});
  final Json category;

  @override
  State<CategoryAdsScreen> createState() => _CategoryAdsScreenState();
}

class _CategoryAdsScreenState extends State<CategoryAdsScreen> {
  final searchCtl = TextEditingController();
  Timer? _debounce;
  String term = '';

  @override
  void dispose() {
    _debounce?.cancel();
    searchCtl.dispose();
    super.dispose();
  }

  void onChanged(String v) {
    setState(() {}); // لتحديث زر المسح
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted && v.trim() != term) setState(() => term = v.trim());
    });
  }

  void clear() {
    _debounce?.cancel();
    searchCtl.clear();
    setState(() => term = '');
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            catIcon3D(category, 34),
            const SizedBox(width: 10),
            Flexible(child: Text('${category['name_ar']}')),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: searchCtl,
              textInputAction: TextInputAction.search,
              onChanged: onChanged,
              onSubmitted: (v) {
                _debounce?.cancel();
                setState(() => term = v.trim());
              },
              decoration: InputDecoration(
                hintText:
                    '${tt(context, 'ابحث في قسم')} ${tt(context, '${category['name_ar']}')}',
                prefixIcon: const Icon(Icons.search, color: primary),
                suffixIcon: searchCtl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, color: Colors.black45),
                        onPressed: clear,
                      ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: AdsFeed(
              key: ValueKey(term),
              loader: () => Repo.ads(
                categoryId: (category['id'] as num).toInt(),
                term: term,
              ),
              emptyText: term.isEmpty
                  ? 'لا توجد إعلانات في هذا القسم حالياً'
                  : 'لا توجد نتائج مطابقة لبحثك',
              emptyIcon: term.isEmpty
                  ? categoryIconOf(category)
                  : Icons.search_off_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── تفاصيل الإعلان ─────────────────────────

/// صورة إعلان: إما بايتات محلية أو رابط من التخزين.
Widget adImage(dynamic src, {BoxFit fit = BoxFit.cover, double? width}) {
  if (src is Uint8List) return Image.memory(src, fit: fit, width: width);
  return Image.network(
    '$src',
    fit: fit,
    width: width,
    loadingBuilder: (c, child, prog) => prog == null
        ? child
        : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    errorBuilder: (_, __, ___) =>
        const Center(child: Icon(Icons.broken_image_outlined)),
  );
}

/// معرض صور الإعلان: الصورة تنعرض كاملة بدون قص، والضغط عليها يفتحها بملء الشاشة.
class AdImageGallery extends StatefulWidget {
  const AdImageGallery({super.key, required this.images});
  final List<dynamic> images;

  @override
  State<AdImageGallery> createState() => _AdImageGalleryState();
}

class _AdImageGalleryState extends State<AdImageGallery> {
  int page = 0;

  void openFull(int index) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullImageViewer(images: widget.images, index: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Positioned.fill(
            child: Container(color: const Color(0xFFEDEAF8)),
          ),
          PageView.builder(
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => openFull(i),
              child: adImage(widget.images[i], fit: BoxFit.contain),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.images.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == page ? 18 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == page ? primary : Colors.black26,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          PositionedDirectional(
            top: 10,
            end: 10,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: Colors.black38,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.zoom_out_map_rounded,
                  size: 18, color: Colors.white),
            ),
          ),
        ],
      );
}

/// عرض الصورة بملء الشاشة مع تكبير بالأصبعين.
class FullImageViewer extends StatefulWidget {
  const FullImageViewer({super.key, required this.images, this.index = 0});
  final List<dynamic> images;
  final int index;

  @override
  State<FullImageViewer> createState() => _FullImageViewerState();
}

class _FullImageViewerState extends State<FullImageViewer> {
  late final PageController ctl = PageController(initialPage: widget.index);

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: PageView.builder(
          controller: ctl,
          itemCount: widget.images.length,
          itemBuilder: (_, i) => InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: adImage(widget.images[i], fit: BoxFit.contain),
            ),
          ),
        ),
      );
}

class AdDetailsScreen extends StatefulWidget {
  const AdDetailsScreen({super.key, required this.ad});
  final Json ad;

  @override
  State<AdDetailsScreen> createState() => _AdDetailsScreenState();
}

class _AdDetailsScreenState extends State<AdDetailsScreen> {
  bool busy = false;
  Json sellerInfo = {};

  @override
  void initState() {
    super.initState();
    if ('${ad['seller_id']}' != Repo.myId) {
      Repo.seller('${ad['seller_id']}').then((v) {
        if (mounted) setState(() => sellerInfo = v);
      });
    }
  }

  Json get ad => widget.ad;
  String get id => '${ad['id']}';

  Future<void> startChat() async {
    if (!await ensureLogin(context)) return;
    if ('${ad['seller_id']}' == Repo.myId) {
      if (mounted) snack(context, 'هذا إعلانك أنت');
      return;
    }
    setState(() => busy = true);
    try {
      final convId = await Repo.openConversation(ad);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            convId: convId,
            title: '${ad['title']}',
            name: '${sellerInfo['display_name'] ?? ''}'.trim(),
            avatarUrl: sellerInfo['avatar_url'] as String?,
            tier: merchantTierOf(sellerInfo),
          ),
        ),
      );
    } catch (e) {
      if (mounted) snack(context, 'تعذر فتح المحادثة: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggleFav() async {
    if (!await ensureLogin(context)) return;
    try {
      await Repo.toggleFav(id);
    } catch (e) {
      if (mounted) snack(context, 'تعذر التحديث: $e');
    }
    if (mounted) setState(() {});
  }

  Future<void> reportAd() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    const reasons = [
      'محتوى مخالف',
      'احتيال أو نصب',
      'سعر أو معلومات غير صحيحة',
      'إعلان مكرر',
    ];
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('سبب الإبلاغ',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            for (final r in reasons)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(r),
                onTap: () => Navigator.pop(context, r),
              ),
          ],
        ),
      ),
    );
    if (reason == null) return;
    try {
      await Repo.report(id, reason);
      if (mounted) snack(context, 'تم إرسال البلاغ، شكراً لك');
    } catch (e) {
      if (mounted) snack(context, 'تعذر إرسال البلاغ: $e');
    }
  }

  Widget chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: primarySoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: primary),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 12.5)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fav = Repo.favs.contains(id);
    final images = ad['images'];
    final hasImg = images is List && images.isNotEmpty;
    final cond = conditionText(ad['condition']);
    final gov = govOf(ad);
    final grad = gradOfCategoryId(ad['category_id']);
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الإعلان'),
        actions: [
          IconButton(
            tooltip: tt(context, 'مشاركة'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () => snack(context, 'المشاركة ستتوفر قريباً'),
          ),
          IconButton(
            tooltip: tt(context, 'المفضلة'),
            icon: Icon(
              fav ? Icons.favorite : Icons.favorite_border,
              color: fav ? Colors.red : null,
            ),
            onPressed: toggleFav,
          ),
          IconButton(
            tooltip: tt(context, 'إبلاغ'),
            icon: const Icon(Icons.flag_outlined),
            onPressed: reportAd,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SizedBox(
            height: hasImg ? 320 : 240,
            child: hasImg
                ? AdImageGallery(
                    images: List<dynamic>.from(images),
                  )
                : Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          grad.first.withOpacity(0.30),
                          grad.last.withOpacity(0.10),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Icon3D(
                        icon: iconOfCategoryId(ad['category_id']),
                        colors: grad,
                        size: 130,
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  priceText(ad),
                  style: const TextStyle(
                    color: priceColor,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${ad['title']}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (gov.isNotEmpty) chip(Icons.location_on_outlined, gov),
                    chip(Icons.access_time, timeAgo(ad['created_at'])),
                    if (cond.isNotEmpty) chip(Icons.new_releases_outlined, cond),
                    for (final t in attrChips(ad)) chip(Icons.info_outline, t),
                    if (ad['negotiable'] == true)
                      chip(Icons.sell_outlined, 'قابل للتفاوض'),
                  ],
                ),
                const Divider(height: 32),
                if ('${ad['description'] ?? ''}'.trim().isNotEmpty) ...[
                  const Text(
                    'الوصف',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${ad['description']}',
                    style: const TextStyle(height: 1.6),
                  ),
                  const Divider(height: 32),
                ],
                Row(
                  children: [
                    withMerchantFrame(
                      merchantTierOf(sellerInfo),
                      CircleAvatar(
                        backgroundColor: primarySoft,
                        backgroundImage: avatarProviderOf(sellerInfo),
                        child: avatarProviderOf(sellerInfo) == null
                            ? const Icon(Icons.person_outline, color: primary)
                            : null,
                      ),
                      ring: 2.5,
                      crownSize: 15,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${ad['seller_id']}' == Repo.myId
                                ? 'أنت صاحب هذا الإعلان'
                                : ('${sellerInfo['display_name'] ?? ''}'.trim().isEmpty
                                    ? 'البائع'
                                    : '${sellerInfo['display_name']}'),
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: merchantNameColor(
                                  merchantTierOf(sellerInfo)),
                            ),
                          ),
                          if (merchantTierOf(sellerInfo) > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: MerchantBadge(merchantTierOf(sellerInfo),
                                  small: true),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.verified_user_outlined, color: primary),
                  ],
                ),
                const SizedBox(height: 22),
                if ('${ad['seller_id']}' == Repo.myId) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: () async {
                        if (await openEditAd(context, ad) && mounted) {
                          setState(() {});
                        }
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تعديل الإعلان'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                      ),
                      onPressed: () async {
                        if (await confirmDeleteAd(context, ad) && mounted) {
                          Navigator.pop(context);
                        }
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('مسح الإعلان'),
                    ),
                  ),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: busy ? null : startChat,
                      icon: const Icon(Icons.chat_bubble_outline),
                      label:
                          Text(busy ? 'يرجى الانتظار...' : 'تواصل مع البائع'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── الإشعارات ─────────────────────────

Future<void> openNotifications(BuildContext context) async {
  if (!await ensureLogin(context)) return;
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const NotificationsScreen()),
  );
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<Json>> future;

  @override
  void initState() {
    super.initState();
    future = _load();
  }

  Future<List<Json>> _load() async {
    // لا نعلّم الكل كمقروء تلقائياً: الإشعار يصير مقروء فقط لما المستخدم يضغط عليه
    return Repo.notifications();
  }

  // ألوان الإشعارات (غيّرها من هنا)
  static const Color _unreadBg = Color(0xFFE3F6EC); // خلفية غير المقروء
  static const Color _unreadBorder = Color(0xFF2EAD6B); // إطار غير المقروء
  static const Color _readBg = Colors.white; // خلفية المقروء
  static const Color _dotColor = Color(0xFF2EAD6B); // لون النقطة

  void _open(List<Json> items, int i) {
    final n = items[i];
    if (n['read_at'] == null) {
      setState(() => n['read_at'] = DateTime.now().toUtc().toIso8601String());
      Repo.markNotificationRead('${n['id']}');
    }
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${n['title']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(
                      '${n['body'] ?? ''}',
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  timeAgo(n['created_at']),
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الإشعارات')),
    body: FutureBuilder<List<Json>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('تعذر تحميل الإشعارات'));
        }
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.notifications_none_rounded, size: 56),
                SizedBox(height: 8),
                Text('لا توجد إشعارات جديدة'),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            final f = _load();
            setState(() => future = f);
            await f;
          },
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final n = items[i];
              final unread = n['read_at'] == null;
              final body = '${n['body'] ?? ''}';
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _open(items, i),
                child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: unread ? _unreadBg : _readBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: unread ? _unreadBorder : Colors.transparent,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 6, left: 10),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: unread ? _dotColor : Colors.transparent,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${n['title']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          if (body.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            timeAgo(n['created_at']),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}

// ───────────────────────── المفضلة ─────────────────────────

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المفضلة')),
    body: AdsFeed(
      loader: () async {
        await Repo.categories();
        return Repo.ads(ids: Set<String>.from(Repo.favs));
      },
      emptyText: 'ما عندك إعلانات بالمفضلة بعد.\nاضغط على القلب لحفظ الإعلان.',
      emptyIcon: Icons.favorite_border,
    ),
  );
}

// ───────────────────────── المحادثات ─────────────────────────

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  late Future<List<Json>> future;

  @override
  void initState() {
    super.initState();
    future = Repo.conversations();
    Repo.unread.addListener(_onUnread);
  }

  void _onUnread() {
    if (mounted) setState(() => future = Repo.conversations());
  }

  @override
  void dispose() {
    Repo.unread.removeListener(_onUnread);
    super.dispose();
  }

  Future<void> reload() async {
    setState(() => future = Repo.conversations());
    await future.catchError((_) => <Json>[]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المحادثات')),
    body: FutureBuilder<List<Json>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting &&
            snap.data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError && snap.data == null) {
          return EmptyState(
            icon: Icons.error_outline,
            text: 'تعذر تحميل المحادثات: ${snap.error}',
          );
        }
        final list = snap.data ?? [];
        return RefreshIndicator(
          onRefresh: reload,
          child: list.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 80),
                    EmptyState(
                      icon: Icons.chat_bubble_outline,
                      text: 'ما عندك محادثات بعد.\nتواصل مع بائع من صفحة الإعلان.',
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 130),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final unread = (c['unread'] as num?)?.toInt() ?? 0;
                    final av = avatarProviderOf(c);
                    final who = '${c['name'] ?? ''}'.trim();
                    return ListTile(
                      tileColor: unread > 0 ? const Color(0xFFF3F0FF) : Colors.white,
                      leading: CircleAvatar(
                        backgroundColor: primarySoft,
                        backgroundImage: av,
                        child: av == null
                            ? const Icon(Icons.person_outline, color: primary)
                            : null,
                      ),
                      title: Text(
                        who.isEmpty ? 'مستخدم سوقنا' : who,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight:
                              unread > 0 ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${c['title']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: primary),
                          ),
                          Text(
                            '${c['last']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread > 0 ? Colors.black87 : null,
                              fontWeight: unread > 0 ? FontWeight.w600 : null,
                            ),
                          ),
                        ],
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${c['time']}',
                            style: TextStyle(
                              fontSize: 11,
                              color: unread > 0 ? primary : Colors.black45,
                            ),
                          ),
                          if (unread > 0) ...[
                            const SizedBox(height: 4),
                            Container(
                              constraints: const BoxConstraints(minWidth: 22),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: mat.Text(
                                '$unread',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              convId: '${c['id']}',
                              title: '${c['title']}',
                              name: who,
                              avatarUrl: c['avatar_url'] as String?,
                            ),
                          ),
                        );
                        if (mounted) reload();
                      },
                    );
                  },
                ),
        );
      },
    ),
  );
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.convId,
    required this.title,
    this.name = '',
    this.avatarUrl,
    this.tier = 0,
  });
  final int tier;
  final String convId;
  final String title; // عنوان الإعلان
  final String name; // اسم الطرف الآخر
  final String? avatarUrl;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final input = TextEditingController();
  List<Json> msgs = [];
  Timer? timer;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final m = await Repo.messages(widget.convId);
      if (mounted) setState(() => msgs = m);
      if (!kSkipLogin &&
          m.any((x) =>
              '${x['sender_id']}' != Repo.myId && x['read_at'] == null)) {
        Repo.markRead(widget.convId);
      }
    } catch (_) {}
  }

  Future<void> send() async {
    final t = input.text.trim();
    if (t.isEmpty) return;
    input.clear();
    try {
      await Repo.sendMessage(widget.convId, t);
    } catch (e) {
      if (mounted) snack(context, 'تعذر الإرسال: $e');
    }
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final items = msgs.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            withMerchantFrame(
              widget.tier,
              CircleAvatar(
                radius: 18,
                backgroundColor: primarySoft,
                backgroundImage: (widget.avatarUrl != null &&
                        widget.avatarUrl!.isNotEmpty)
                    ? NetworkImage(widget.avatarUrl!)
                    : null,
                child: (widget.avatarUrl == null || widget.avatarUrl!.isEmpty)
                    ? const Icon(Icons.person_outline, color: primary, size: 20)
                    : null,
              ),
              ring: 2,
              crownSize: 13,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.name.isEmpty ? 'مستخدم سوقنا' : widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: primary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: items.isEmpty
                ? const EmptyState(
                    icon: Icons.chat_outlined,
                    text: 'ابدأ المحادثة بإرسال رسالة',
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final m = items[i];
                      final mine = '${m['sender_id']}' == Repo.myId;
                      return Align(
                        alignment: mine
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.centerEnd,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: mine ? primary : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            '${m['body']}',
                            style: TextStyle(
                              color: mine ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                        hintText: tt(context, 'اكتب رسالتك...'),
                        filled: true,
                        fillColor: const Color(0xFFF1F4F3),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tt(context, 'إرسال'),
                    icon: const Icon(Icons.send, color: primary),
                    onPressed: send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── نشر إعلان ─────────────────────────

/// يفتح شاشة تعديل الإعلان. يرجع true إذا انحفظ التعديل.
Future<bool> openEditAd(BuildContext context, Json ad) async {
  final r = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => CreateAdScreen(ad: ad)),
  );
  return r == true;
}

/// يسأل المستخدم ويمسح الإعلان. يرجع true إذا انمسح.
Future<bool> confirmDeleteAd(BuildContext context, Json ad) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('مسح الإعلان'),
      content: const Text('متأكد تريد تمسح هذا الإعلان؟ ما تقدر ترجعه.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('مسح'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await Repo.deleteAd(ad);
    if (context.mounted) snack(context, 'تم مسح الإعلان');
    return true;
  } catch (e) {
    if (context.mounted) snack(context, 'تعذر مسح الإعلان: $e');
    return false;
  }
}

class CreateAdScreen extends StatefulWidget {
  const CreateAdScreen({super.key, this.ad});

  /// إذا انمرر إعلان تنفتح الشاشة بوضع التعديل.
  final Json? ad;

  @override
  State<CreateAdScreen> createState() => _CreateAdScreenState();
}

class _CreateAdScreenState extends State<CreateAdScreen> {
  final title = TextEditingController();
  final desc = TextEditingController();
  final price = TextEditingController();
  String currency = 'IQD';
  String condition = 'used';
  bool negotiable = false;
  bool busy = false;
  int? categoryId;
  int? govId;
  List<Json> cats = [];
  List<Json> govs = [];
  final List<XFile> files = [];
  final List<Uint8List> bytes = [];

  bool get editing => widget.ad != null;

  final Map<String, dynamic> attrs = {};
  final Map<String, TextEditingController> attrCtl = {};

  TextEditingController ctlFor(String key) =>
      attrCtl.putIfAbsent(key, () => TextEditingController(
          text: attrs[key] == null ? '' : '${attrs[key]}'));

  List<AdField> get visibleFields =>
      adFieldsFor(selCat).where((f) => f.visibleIf == null || f.visibleIf!(attrs)).toList();

  void setCategory(int? v) {
    if (v == categoryId) return;
    setState(() {
      categoryId = v;
      attrs.clear();
      for (final c in attrCtl.values) {
        c.dispose();
      }
      attrCtl.clear();
    });
  }

  Widget attrWidget(AdField f) {
    final label = f.required ? '${f.label} *' : f.label;
    if (f.type == 'select') {
      final cur = '${attrs[f.key] ?? ''}';
      return DropdownButtonFormField<String>(
        value: f.options.contains(cur) ? cur : null,
        decoration: deco(label, f.icon),
        items: [
          for (final o in f.options) DropdownMenuItem(value: o, child: Text(o)),
        ],
        onChanged: (v) => setState(() {
          if (v == null) {
            attrs.remove(f.key);
          } else {
            attrs[f.key] = v;
          }
        }),
      );
    }
    return TextField(
      controller: ctlFor(f.key),
      keyboardType:
          f.type == 'number' ? TextInputType.number : TextInputType.text,
      decoration: deco(label, f.icon),
      onChanged: (v) => attrs[f.key] = v.trim(),
    );
  }

  Json? get selCat {
    for (final c in cats) {
      if ((c['id'] as num).toInt() == categoryId) return c;
    }
    return Repo.catOf(categoryId);
  }

  CatRules get rules => catRulesOf(selCat);
  bool get isJobCat => selCat != null && !rules.price && !rules.condition;
  // بالنسخة الحقيقية الصور القديمة ما تنحمّل للتعديل، فنخفي اختيار الصور بوضع التعديل
  bool get canEditImages => !editing || kSkipLogin;

  @override
  void initState() {
    super.initState();
    final a = widget.ad;
    if (a != null) {
      title.text = '${a['title'] ?? ''}';
      desc.text = '${a['description'] ?? ''}';
      final pr = a['price'];
      if (pr is num) {
        price.text = pr == pr.truncate() ? '${pr.truncate()}' : '$pr';
      }
      currency = '${a['currency'] ?? 'IQD'}';
      condition = '${a['condition'] ?? 'unspecified'}';
      negotiable = a['negotiable'] == true;
      final at = a['attributes'];
      if (at is Map) {
        at.forEach((k, v) => attrs['$k'] = v);
      }
      final c = a['category_id'];
      if (c is num) categoryId = c.toInt();
      final g = a['governorate_id'];
      if (g is num) govId = g.toInt();
      final im = a['images'];
      if (im is List && kSkipLogin) {
        for (final b in im) {
          if (b is Uint8List) bytes.add(b);
        }
      }
    }
    Repo.categories().then((v) {
      if (mounted) setState(() => cats = v);
    }).catchError((_) {});
    Repo.governorates().then((v) {
      if (!mounted) return;
      setState(() {
        govs = v;
        final name = widget.ad?['governorate'];
        if (govId == null && name is String && name.isNotEmpty) {
          for (final g in v) {
            if ('${g['name_ar']}' == name) govId = (g['id'] as num).toInt();
          }
        }
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    title.dispose();
    desc.dispose();
    price.dispose();
    for (final c in attrCtl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pickImages() async {
    try {
      final picked = await ImagePicker().pickMultiImage(imageQuality: 80);
      for (final x in picked) {
        if (bytes.length >= 6) break;
        files.add(x);
        bytes.add(await x.readAsBytes());
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) snack(context, 'تعذر اختيار الصور: $e');
    }
  }

  Future<void> submit() async {
    final t = title.text.trim();
    final d = desc.text.trim();
    if (t.length < 5 || t.length > 120) {
      snack(context, 'العنوان لازم يكون بين 5 و120 حرف');
      return;
    }
    // الوصف اختياري
    if (categoryId == null) {
      snack(context, 'اختر القسم');
      return;
    }
    for (final f in visibleFields) {
      final v = '${attrs[f.key] ?? ''}'.trim();
      if (f.required && v.isEmpty) {
        snack(context, 'حدد: ${f.label}');
        return;
      }
    }
    final attrOut = <String, dynamic>{};
    for (final f in visibleFields) {
      final raw = '${attrs[f.key] ?? ''}'.trim();
      if (raw.isEmpty) continue;
      if (f.type == 'number') {
        final n = num.tryParse(normalizeDigits(raw));
        if (n != null) attrOut[f.key] = n;
      } else {
        attrOut[f.key] = raw;
      }
    }
    final r = rules;
    final p = (!r.price || price.text.trim().isEmpty)
        ? null
        : num.tryParse(normalizeDigits(price.text.trim()));
    if (r.price && price.text.trim().isNotEmpty && p == null) {
      snack(context, 'السعر غير صحيح');
      return;
    }
    String? govName;
    for (final g in govs) {
      if (g['id'] == govId) govName = '${g['name_ar']}';
    }
    setState(() => busy = true);
    try {
      final data = <String, dynamic>{
        'title': t,
        'description': d,
        'price': p,
        'currency': currency,
        'negotiable': r.price ? negotiable : false,
        'condition': r.condition ? condition : 'unspecified',
        'attributes': attrOut,
        'category_id': categoryId,
        'governorate_id': govId,
        'governorate_name': govName,
      };
      if (editing) {
        final st = await Repo.updateAd(
          widget.ad!,
          data,
          bytes: canEditImages ? bytes : null,
        );
        if (!mounted) return;
        final msg = st == 'pending'
            ? 'تم حفظ التعديلات، وإعلانك قيد المراجعة قبل النشر'
            : 'تم حفظ التعديلات';
        Navigator.pop(context, true);
        snack(context, msg);
        return;
      }
      final st = await Repo.createAd(data, files, bytes);
      if (!mounted) return;
      final msg = st == 'pending'
          ? 'تم استلام إعلانك وهو قيد المراجعة قبل النشر'
          : 'تم نشر الإعلان';
      Navigator.pop(context);
      snack(context, msg);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'تعذر نشر الإعلان: $e');
      }
    }
  }

  InputDecoration deco(String label, IconData icon) => InputDecoration(
    labelText: tt(context, label),
    prefixIcon: Icon(icon, color: primary),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(editing ? 'تعديل الإعلان' : 'أضف إعلاناً'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (canEditImages) SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (bytes.length < 6)
                InkWell(
                  onTap: pickImages,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 92,
                    margin: const EdgeInsetsDirectional.only(end: 10),
                    decoration: BoxDecoration(
                      color: primarySoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, color: primary, size: 30),
                        SizedBox(height: 4),
                        Text('أضف صور', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              for (var i = 0; i < bytes.length; i++)
                Stack(
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      margin: const EdgeInsetsDirectional.only(end: 10),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Image.memory(bytes[i], fit: BoxFit.cover),
                    ),
                    PositionedDirectional(
                      top: 2,
                      end: 12,
                      child: InkWell(
                        onTap: () => setState(() {
                          if (i < files.length) files.removeAt(i);
                          bytes.removeAt(i);
                        }),
                        child: const CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.black54,
                          child: Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(controller: title, decoration: deco('عنوان الإعلان', Icons.title)),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: cats.any((c) => (c['id'] as num).toInt() == categoryId)
              ? categoryId
              : null,
          decoration: deco('القسم', Icons.category_outlined),
          items: [
            for (final c in cats)
              DropdownMenuItem<int>(
                value: (c['id'] as num).toInt(),
                child: Text('${c['name_ar']}'),
              ),
          ],
          onChanged: setCategory,
        ),
        const SizedBox(height: 12),
        for (final f in visibleFields) ...[
          attrWidget(f),
          const SizedBox(height: 12),
        ],
        if (rules.price) ...[
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: deco('السعر (اختياري)', Icons.payments_outlined),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                value: currency,
                decoration: deco('العملة', Icons.attach_money),
                items: const [
                  DropdownMenuItem(value: 'IQD', child: Text('دينار')),
                  DropdownMenuItem(value: 'USD', child: Text('دولار')),
                ],
                onChanged: (v) => setState(() => currency = v ?? 'IQD'),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('السعر قابل للتفاوض'),
          secondary: const Icon(Icons.sell_outlined, color: primary),
          value: negotiable,
          onChanged: (v) => setState(() => negotiable = v),
        ),
        ],
        if (rules.condition) ...[
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'new',
                label: Text('جديد'),
                icon: Icon(Icons.new_releases_outlined),
              ),
              ButtonSegment(
                value: 'used',
                label: Text('مستعمل'),
                icon: Icon(Icons.recycling),
              ),
              ButtonSegment(
                value: 'unspecified',
                label: Text('غير محدد'),
                icon: Icon(Icons.help_outline),
              ),
            ],
            selected: {condition},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => condition = s.first),
          ),
        ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: govs.any((g) => (g['id'] as num).toInt() == govId)
              ? govId
              : null,
          decoration: deco('المحافظة', Icons.location_on_outlined),
          items: [
            for (final g in govs)
              DropdownMenuItem<int>(
                value: (g['id'] as num).toInt(),
                child: Text('${g['name_ar']}'),
              ),
          ],
          onChanged: (v) => setState(() => govId = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: desc,
          minLines: 4,
          maxLines: 8,
          decoration: deco(
            isJobCat
                ? 'تفاصيل الوظيفة أو الخدمة (اختياري)'
                : 'وصف الإعلان (اختياري)',
            Icons.description_outlined,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : submit,
          icon: const Icon(Icons.check_circle_outline),
          label: Text(
            busy
                ? 'يرجى الانتظار...'
                : (editing ? 'حفظ التعديلات' : 'نشر الإعلان'),
          ),
        ),
        const SizedBox(height: 30),
      ],
    ),
  );
}

// ───────────────────────── حسابي ─────────────────────────

/// هيدر المستخدم: صورة صغيرة + ترحيب + الاسم + أزرار الإشعارات والمفضلة.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.future,
    required this.onFavorites,
    required this.onNotifications,
    this.onAvatarTap,
    this.topPadding = 10,
    this.searchBar,
  });
  final Widget? searchBar;
  final Future<Json> future;
  final VoidCallback onFavorites;
  final VoidCallback onNotifications;
  final VoidCallback? onAvatarTap;
  final double topPadding;

  Widget squareBtn(
    BuildContext context,
    IconData icon,
    String tip,
    VoidCallback onTap, {
    required Color bg,
    required Color fg,
    ValueListenable<int>? badge,
  }) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Tooltip(
              message: tt(context, tip),
              child: SizedBox(
                width: 52,
                height: 52,
                child: badge == null
                    ? Icon(icon, size: 24, color: fg)
                    : ValueListenableBuilder<int>(
                        valueListenable: badge,
                        builder: (_, n, __) => Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Icon(icon, size: 24, color: fg),
                            if (n > 0)
                              PositionedDirectional(
                                top: 8,
                                end: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 18,
                                    minHeight: 18,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE53935),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    n > 9 ? '9+' : '$n',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: future,
    builder: (context, snap) {
      final p = snap.data ?? <String, dynamic>{};
      final name = '${p['display_name'] ?? ''}'.trim();
      final img = avatarProviderOf(p);
      final tier = merchantTierOf(p);
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.of(context).padding.top + topPadding,
          16,
          10,
        ),
        child: Row(
          children: [
            if (searchBar != null)
              Expanded(child: searchBar!)
            else ...[
            GestureDetector(
              onTap: onAvatarTap,
              child: withMerchantFrame(tier, Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFA394FF), primary],
                  ),
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x334F46E5),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
                  image: img == null
                      ? null
                      : DecorationImage(image: img, fit: BoxFit.cover),
                ),
                child: img == null
                    ? const Icon(Icons.person_rounded,
                        color: Colors.white, size: 30)
                    : null,
              )),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'أهلاً بك',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name.isEmpty ? 'مستخدم سوقنا' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: merchantNameColor(tier),
                          ),
                        ),
                      ),
                      if (tier > 0) ...[
                        const SizedBox(width: 6),
                        MerchantBadge(tier, small: true),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            ],
            squareBtn(context, Icons.notifications_none_rounded, 'الإشعارات',
                onNotifications,
                bg: const Color(0xFFE6E2FF),
                fg: primary,
                badge: Repo.unreadNotifs),
            squareBtn(
                context, Icons.favorite_border_rounded, 'المفضلة', onFavorites,
                bg: const Color(0xFFFFE1EE), fg: const Color(0xFFE11D74)),
          ],
        ),
      );
    },
  );
}

// ───────────────────────── الحساب ─────────────────────────

class PickedAvatar {
  PickedAvatar(this.bytes, this.ext);
  final Uint8List bytes;
  final String ext;
}

Future<PickedAvatar?> pickAvatar(BuildContext context) async {
  try {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 80,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    return PickedAvatar(bytes, ext);
  } catch (e) {
    if (context.mounted) snack(context, 'تعذر اختيار الصور: $e');
    return null;
  }
}

ImageProvider? avatarProviderOf(Json p) {
  final b = p['avatar_bytes'];
  if (b is Uint8List) return MemoryImage(b);
  final u = p['avatar_url'];
  if (u is String && u.isNotEmpty) return NetworkImage(u);
  return null;
}

/// صورة المستخدم الدائرية (مع زر كاميرا اختياري).
class AvatarCircle extends StatelessWidget {
  const AvatarCircle({
    super.key,
    required this.profile,
    this.size = 108,
    this.onTap,
  });
  final Json profile;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final img = avatarProviderOf(profile);
    return GestureDetector(
      onTap: onTap,
      child: withMerchantFrame(merchantTierOf(profile), SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA394FF), primary],
                ),
                border: Border.all(color: Colors.white, width: 4),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x404F46E5),
                    blurRadius: 22,
                    offset: Offset(0, 9),
                  ),
                ],
                image: img == null
                    ? null
                    : DecorationImage(image: img, fit: BoxFit.cover),
              ),
              child: img == null
                  ? Icon(Icons.person_rounded,
                      color: Colors.white, size: size * 0.52)
                  : null,
            ),
            if (onTap != null)
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: Container(
                  width: size * 0.32,
                  height: size * 0.32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55FF6A00),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(Icons.photo_camera_rounded,
                      color: Colors.white, size: size * 0.16),
                ),
              ),
          ],
        ),
      ), crownSize: 26, ring: 4),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Json> future;
  int walletKey = 0;

  @override
  void initState() {
    super.initState();
    future = Repo.profile();
  }

  void reload() => setState(() {
    walletKey++;
    future = Repo.profile();
  });

  Widget tile(IconData icon, String text, VoidCallback onTap,
      {Color? color, String? subtitle}) =>
      ListTile(
        leading: Icon(icon, color: color ?? primary),
        title: Text(text, style: TextStyle(color: color)),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: Icon(
          Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_left
              : Icons.chevron_right,
          color: Colors.black38,
        ),
        onTap: onTap,
      );

  Future<void> changeAvatar() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    final pk = await pickAvatar(context);
    if (pk == null) return;
    try {
      await Repo.saveProfile(avatar: pk.bytes, ext: pk.ext);
      if (mounted) reload();
    } catch (e) {
      if (mounted) snack(context, 'تعذر الحفظ: $e');
    }
  }

  Future<void> openEdit() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
    if (mounted) reload();
  }

  Future<void> openMyAds() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MyAdsScreen()),
    );
  }

  Future<void> openSupport() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SupportScreen()),
    );
  }

  Widget langOption(BuildContext sheetCtx, String code, String label) {
    final sel = appLang.value == code;
    return ListTile(
      leading: Icon(
        sel ? Icons.radio_button_checked : Icons.radio_button_off,
        color: primary,
      ),
      title: Text(label),
      onTap: () {
        Store.setLang(code);
        Navigator.pop(sheetCtx);
      },
    );
  }

  void pickLanguage() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const Text(
              'اللغة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            langOption(sheetCtx, 'ar', 'العربية'),
            langOption(sheetCtx, 'en', 'English'),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<bool> askConfirm(String title, String msg, String okLabel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(okLabel),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> logout() async {
    if (!await askConfirm(
        'تسجيل الخروج', 'متأكد تريد تسجيل الخروج؟', 'خروج')) {
      return;
    }
    try {
      if (kSkipLogin) {
        LocalProfile.clearIdentity();
      } else {
        await supabase.auth.signOut();
      }
      Repo.favs.clear();
      if (mounted) {
        if (kSkipLogin) {
          reload();
          snack(context, 'تم تسجيل الخروج');
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
            (_) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) snack(context, 'تعذر تسجيل الخروج: $e');
    }
  }

  Future<void> deleteAccount() async {
    if (!await askConfirm(
      'حذف الحساب',
      'راح ينحذف حسابك وإعلاناتك ورصيدك نهائياً. ما تقدر ترجعهم.',
      'حذف الحساب',
    )) {
      return;
    }
    try {
      await Repo.deleteAccount();
      if (mounted) {
        if (kSkipLogin) {
          reload();
          snack(context, 'تم حذف حسابك');
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const PhoneLoginScreen()),
            (_) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) snack(context, 'تعذر حذف الحساب: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = _LangScope.of(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          ProfileHeader(
            future: future,
            topPadding: 14,
            onAvatarTap: changeAvatar,
            onNotifications: () => openNotifications(context),
            onFavorites: () => openFavorites(context),
          ),
          const SizedBox(height: 4),
          PointsWalletCard(key: ValueKey(walletKey)),
          const MyIdCard(),
          const SizedBox(height: 14),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                tile(Icons.edit_outlined, 'تعديل الملف الشخصي', openEdit),
                const Divider(height: 1),
                tile(
                  Icons.language,
                  'اللغة',
                  pickLanguage,
                  subtitle: lang == 'en' ? 'English' : 'العربية',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                tile(Icons.help_outline, 'المساعدة والدعم', openSupport),
                const Divider(height: 1),
                tile(
                  Icons.privacy_tip_outlined,
                  'سياسة الخصوصية',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LegalScreen(
                        title: 'سياسة الخصوصية',
                        text: kPrivacyText,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                tile(
                  Icons.description_outlined,
                  'شروط الاستخدام',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LegalScreen(
                        title: 'شروط الاستخدام',
                        text: kTermsText,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                tile(
                  Icons.info_outline,
                  'عن سوقنا',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
                  ),
                ),
              ],
            ),
          ),
          if (kSkipLogin || Repo.loggedIn) ...[
            const SizedBox(height: 12),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  tile(Icons.logout, 'تسجيل الخروج', logout,
                      color: accent),
                  const Divider(height: 1),
                  tile(Icons.delete_forever_outlined, 'حذف الحساب',
                      deleteAccount,
                      color: Colors.red),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────── بطاقة الرصيد + التبرع ─────────────────────────

String fmtNum(num n) => NumberFormat('#,###').format(n);

/// مبالغ الشحن السريعة بالدينار مع كتابتها بالحروف.
const Map<int, String> kTopUpAmounts = {
  5000: 'خمسة آلاف',
  10000: 'عشرة آلاف',
  25000: 'خمسة وعشرون ألف',
  50000: 'خمسون ألف',
  100000: 'مئة ألف',
};

/// بطاقة رصيد النقاط (بتدرج لوني) مع قيمتها بالدينار العراقي وزر التبرع.
class PointsWalletCard extends StatefulWidget {
  const PointsWalletCard({super.key});

  @override
  State<PointsWalletCard> createState() => _PointsWalletCardState();
}

class _PointsWalletCardState extends State<PointsWalletCard> {
  int? points;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final v = await Repo.points();
    if (mounted) setState(() => points = v);
  }

  Future<void> openPromote() async {
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MyAdsScreen()),
    );
    if (mounted) await load();
  }

  Future<void> openDonate({bool topUp = false}) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => topUp
          ? const TopUpSheet()
          : DonateSheet(points: points ?? 0, topUp: false),
    );
    if (changed == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    final p = points ?? 0;
    final card = Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF4F46E5), Color(0xFF8B5CF6), Color(0xFFEC4899)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x554F46E5),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // دوائر زخرفية شفافة
          PositionedDirectional(
            top: -40,
            start: -30,
            child: Container(
              width: 130,
              height: 130,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x1FFFFFFF),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: -50,
            end: 60,
            child: Container(
              width: 110,
              height: 110,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x14FFFFFF),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon3D(
                      icon: Icons.stars_rounded,
                      colors: [Color(0xFFFFE08A), Color(0xFFF59E0B)],
                      size: 44,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'رصيدي بالنقاط',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    mat.Text(
                      fmtNum(p),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'نقطة',
                      style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0x2EFFFFFF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'تساوي',
                            style: TextStyle(
                                color: Color(0xCCFFFFFF), fontSize: 12.5),
                          ),
                          const SizedBox(width: 6),
                          mat.Text(
                            fmtNum(p * kPointValueIQD),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'دينار عراقي',
                            style: TextStyle(
                                color: Color(0xCCFFFFFF), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: openDonate,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 9),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.volunteer_activism_rounded,
                                  size: 18, color: Color(0xFFEC4899)),
                              SizedBox(width: 6),
                              Text(
                                'تبرع للتطبيق',
                                style: TextStyle(
                                  color: primaryDark,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        card,
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: () => openDonate(topUp: true),
              icon: const Icon(Icons.account_balance_wallet_rounded,
                  color: Color(0xFFEC4899), size: 22),
              label: const Text(
                'شحن النقاط',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: primaryDark,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFC4B5FD), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Material(
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: openPromote,
              child: Ink(
                height: 52,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFF7A1A), Color(0xFFFF4D6D)],
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.campaign_rounded, color: Colors.white, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'ترويج الإعلان',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// نافذة التبرع: إما بنقاط التطبيق أو بالماستر كارد.
class DonateSheet extends StatefulWidget {
  const DonateSheet({super.key, required this.points, this.topUp = false});
  final int points;
  final bool topUp;

  @override
  State<DonateSheet> createState() => _DonateSheetState();
}

class _DonateSheetState extends State<DonateSheet> {
  bool busy = false;
  final pointsCtl = TextEditingController();

  @override
  void dispose() {
    pointsCtl.dispose();
    super.dispose();
  }

  int get pointsValue => int.tryParse(normalizeDigits(pointsCtl.text)) ?? 0;

  Future<void> submitPoints() async {
    final n = pointsValue;
    if (n <= 0) return snack(context, 'أدخل عدد النقاط');
    if (n > widget.points) return snack(context, 'رصيدك من النقاط غير كافٍ');
    setState(() => busy = true);
    try {
      await Repo.donatePoints(n);
      if (!mounted) return;
      Navigator.pop(context, true);
      snack(context, 'شكراً لتبرعك!');
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'تعذر التبرع: $e');
      }
    }
  }

  Widget chip(String label, VoidCallback onTap) => ActionChip(
        label: mat.Text(label),
        onPressed: onTap,
        backgroundColor: primarySoft,
        side: BorderSide.none,
      );

  InputDecoration deco(String label, {String? suffix}) => InputDecoration(
        labelText: tt(context, label),
        suffixText: suffix == null ? null : tt(context, suffix),
        filled: true,
        fillColor: const Color(0xFFF6F5FB),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      );

  Widget pointsForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: pointsCtl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: deco('عدد النقاط', suffix: 'نقطة'),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final v in [10, 50, 100])
                if (v <= widget.points)
                  chip('$v', () {
                    pointsCtl.text = '$v';
                    setState(() {});
                  }),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('تساوي', style: TextStyle(color: Colors.black54)),
              const SizedBox(width: 6),
              mat.Text(
                fmtNum(pointsValue * kPointValueIQD),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: priceColor),
              ),
              const SizedBox(width: 5),
              const Text('دينار عراقي',
                  style: TextStyle(color: Colors.black54)),
            ],
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'ادعم سوقنا',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),
                pointsForm(),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: busy ? null : submitPoints,
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.5, color: Colors.white),
                          )
                        : Text(
                            'تأكيد التبرع',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// ───────────────────────── شحن النقاط عبر واتساب ─────────────────────────

/// رقم واتساب الخاص بشحن النقاط (بالصيغة الدولية بدون + أو أصفار).
const String kTopUpWhatsApp = '9647718561697';
const String kTopUpWhatsAppDisplay = '07718561697';


/// نافذة شحن النقاط: باقات من السيرفر ثم فتح واتساب مع رسالة جاهزة.
class TopUpSheet extends StatefulWidget {
  const TopUpSheet({super.key});

  @override
  State<TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<TopUpSheet> {
  List<Json>? packages;
  int? selected; // فهرس الباقة المختارة
  String waIntl = kTopUpWhatsApp; // الرقم الدولي (يتحدث من السيرفر)
  String waDisplay = kTopUpWhatsAppDisplay;

  @override
  void initState() {
    super.initState();
    loadPackages();
    loadWhatsApp();
  }

  Future<void> loadWhatsApp() async {
    final raw = await Repo.topupWhatsApp();
    if (raw == null) return;
    final intl = Repo.normalizePhone(raw);
    if (intl == null || !mounted) return;
    setState(() {
      waIntl = intl;
      waDisplay = intl.startsWith('964') ? '0${intl.substring(3)}' : '+$intl';
    });
  }

  Future<void> loadPackages() async {
    final l = await Repo.topupPackages();
    if (mounted) setState(() => packages = l);
  }

  int num0(Json p, String k) => p[k] is num ? (p[k] as num).toInt() : 0;

  Future<void> openWhatsApp() async {
    final list = packages ?? const <Json>[];
    final i = selected;
    final Json? pk = (i != null && i < list.length) ? list[i] : null;
    String msg;
    if (pk == null) {
      msg = 'مرحباً، أريد شحن نقاط في تطبيق سوقنا.';
    } else {
      final tier = num0(pk, 'merchant_tier');
      msg = 'مرحباً، أريد شحن ${fmtNum(num0(pk, 'points'))} نقطة '
          '(${fmtNum(num0(pk, 'price_iqd'))} دينار) في تطبيق سوقنا.';
      if (tier > 0) {
        msg += ' مع مميزات ${tier >= 2 ? 'تاجر VIP' : 'تاجر'} '
            'لمدة ${merchantDaysText(pk['duration_days'] as int?)}.';
      }
    }
    final uri = Uri.parse(
        'https://wa.me/$waIntl?text=${Uri.encodeComponent(msg)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) snack(context, 'تعذر فتح واتساب');
  }

  Widget packageRow(Json pk, int index) {
    final isSel = selected == index;
    final points = num0(pk, 'points');
    final tier = num0(pk, 'merchant_tier');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => selected = index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isSel ? primarySoft : Colors.white,
            border: Border.all(
              color: isSel ? primary : Colors.black12,
              width: isSel ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSel ? Icons.radio_button_checked : Icons.radio_button_off,
                color: primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        mat.Text(
                          fmtNum(points),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: priceColor,
                            fontSize: 17,
                          ),
                        ),
                        const Text('نقطة',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        if (tier > 0) MerchantBadge(tier, small: true),
                      ],
                    ),
                    const SizedBox(height: 2),
                    mat.Text(
                      iqdPriceText(num0(pk, 'price_iqd')),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                    if (tier > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'مميزات التاجر لمدة ${merchantDaysText(pk['duration_days'] as int?)}',
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFB45309),
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget perkLine(String text) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_circle_rounded,
                size: 17, color: Color(0xFF16A34A)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 13, height: 1.35)),
            ),
          ],
        ),
      );

  Widget perkBox(int tier, String title, List<String> perks) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: tier >= 2 ? const Color(0xFFF5F0FF) : const Color(0xFFFFF7E6),
          border: Border.all(
            color: tier >= 2 ? const Color(0xFFC4B5FD) : const Color(0xFFFFD08A),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MerchantBadge(tier),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5)),
                ),
              ],
            ),
            for (final t in perks) perkLine(t),
          ],
        ),
      );

  /// مميزات التاجر: تنبني من الباقات الفعلية (النقاط والمدة تتغير من لوحة الإدارة).
  Widget perksSection(List<Json> list) {
    String titleFor(int tier) {
      final pks = list.where((p) => num0(p, 'merchant_tier') == tier);
      return pks
          .map((p) =>
              'باقة ${fmtNum(num0(p, 'points'))} نقطة • لمدة ${merchantDaysText(p['duration_days'] as int?)}')
          .join('\n');
    }

    final has1 = list.any((p) => num0(p, 'merchant_tier') == 1);
    final has2 = list.any((p) => num0(p, 'merchant_tier') == 2);
    if (!has1 && !has2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('مميزات التاجر',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (has1)
          perkBox(1, titleFor(1), const [
            'إطار ذهبي حول صورة حسابك',
            'شارة "تاجر" موثّقة بجنب اسمك',
            'الشارة والإطار يظهرون بصفحة إعلاناتك وبالمحادثات',
          ]),
        if (has2)
          perkBox(2, titleFor(2), const [
            'كل مميزات التاجر',
            'إطار ملكي متدرّج مع تاج فوق صورتك',
            'شارة "تاجر VIP" مميزة',
            'اسمك بلون ذهبي مميز',
          ]),
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'المميزات تشتغل من أول يوم لحد انتهاء المدة، وبعدها تختفي لحد ما تشحن من جديد.',
            style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.4),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = packages;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('شحن النقاط',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text('اختر الباقة ثم اضغط للتواصل عبر واتساب',
                  style: TextStyle(color: Colors.black54, fontSize: 13)),
              const SizedBox(height: 14),
              const Text('أسعار النقاط',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (list == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('لا توجد باقات متاحة حالياً',
                      style: TextStyle(color: Colors.black54)),
                )
              else ...[
                for (var i = 0; i < list.length; i++) packageRow(list[i], i),
                const SizedBox(height: 4),
                perksSection(list),
              ],
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: openWhatsApp,
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('اطلب الشحن عبر واتساب',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: mat.Text(waDisplay,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.black45, fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── تعديل الملف الشخصي ─────────────────────────

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final nameCtl = TextEditingController();
  Json profile = <String, dynamic>{};
  bool loading = true;
  bool busy = false;
  PickedAvatar? newAvatar;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    nameCtl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final p = await Repo.profile();
      if (!mounted) return;
      setState(() {
        profile = p;
        nameCtl.text = '${p['display_name'] ?? ''}';
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> choosePhoto() async {
    final pk = await pickAvatar(context);
    if (pk != null && mounted) setState(() => newAvatar = pk);
  }

  String cooldownMsg(Duration left) {
    final days = (left.inMinutes / 1440).ceil();
    if (days <= 1) return 'يمكنك تغيير الاسم بعد يوم واحد';
    if (days == 2) return 'يمكنك تغيير الاسم بعد يومين';
    return 'يمكنك تغيير الاسم بعد $days أيام';
  }

  Future<void> save() async {
    final newName = nameCtl.text.trim();
    final oldName = '${profile['display_name'] ?? ''}'.trim();
    final nameChanged = newName != oldName;
    if (nameChanged) {
      if (newName.length < 2 || newName.length > 30) {
        snack(context, 'الاسم لازم يكون بين 2 و30 حرف');
        return;
      }
      final left = Repo.nameCooldownLeft(profile);
      if (left != null) {
        snack(context, cooldownMsg(left));
        return;
      }
    }
    if (!nameChanged && newAvatar == null) {
      snack(context, 'ما كو شي تغيّره');
      return;
    }
    if (!await ensureLogin(context)) return;
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await Repo.saveProfile(
        name: nameChanged ? newName : null,
        avatar: newAvatar?.bytes,
        ext: newAvatar?.ext ?? 'jpg',
      );
      if (!mounted) return;
      snack(context, 'تم حفظ التغييرات');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      snack(
        context,
        '$e'.contains('NAME_COOLDOWN')
            ? 'لا يمكن تغيير الاسم إلا مرة كل 7 أيام'
            : 'تعذر الحفظ: $e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = loading ? null : Repo.nameCooldownLeft(profile);
    final Json shown = {
      ...profile,
      if (newAvatar != null) 'avatar_bytes': newAvatar!.bytes,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('تعديل الملف الشخصي')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 6),
                Center(
                  child: AvatarCircle(
                    profile: shown,
                    size: 120,
                    onTap: choosePhoto,
                  ),
                ),
                TextButton(
                  onPressed: choosePhoto,
                  child: const Text('تغيير الصورة'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtl,
                  enabled: left == null,
                  maxLength: 30,
                  decoration: InputDecoration(
                    labelText: tt(context, 'الاسم'),
                    prefixIcon: const Icon(Icons.badge_outlined, color: primary),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    left != null
                        ? cooldownMsg(left)
                        : 'يمكنك تغيير الاسم مرة كل 7 أيام',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: left != null ? priceColor : Colors.black54,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: busy ? null : save,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(busy ? 'يرجى الانتظار...' : 'حفظ'),
                  ),
                ),
              ],
            ),
    );
  }
}

// ───────────────────────── إعلاناتي + الترويج بالنقاط ─────────────────────────

String adStatusText(dynamic s) {
  switch ('$s') {
    case 'active':
      return 'منشور';
    case 'pending':
      return 'قيد المراجعة';
    case 'rejected':
      return 'مرفوض';
    case 'sold':
      return 'مباع';
    case 'hidden':
      return 'مخفي';
    case 'draft':
      return 'مسودة';
    default:
      return '$s';
  }
}

Color adStatusColor(dynamic s) {
  switch ('$s') {
    case 'active':
      return const Color(0xFF12A37A);
    case 'pending':
      return const Color(0xFFF09A1B);
    case 'rejected':
      return const Color(0xFFE8452C);
    default:
      return Colors.black45;
  }
}

String shortDate(dynamic v) {
  final d = DateTime.tryParse('$v')?.toLocal();
  if (d == null) return '';
  String two(int n) => n < 10 ? '0$n' : '$n';
  return '${two(d.day)}/${two(d.month)}';
}

class MyAdsScreen extends StatefulWidget {
  const MyAdsScreen({super.key});

  @override
  State<MyAdsScreen> createState() => _MyAdsScreenState();
}

class _MyAdsScreenState extends State<MyAdsScreen> {
  late Future<List<Json>> future;
  int points = 0;

  @override
  void initState() {
    super.initState();
    future = load();
  }

  Future<List<Json>> load() async {
    await Repo.categories();
    points = await Repo.points();
    return Repo.ads(mine: true);
  }

  Future<void> reload() async {
    setState(() => future = load());
    await future.catchError((_) => <Json>[]);
  }

  Future<void> promote(Json ad) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PromoteSheet(ad: ad, points: points),
    );
    if (ok == true && mounted) reload();
  }

  Widget pointsCard() => Container(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A4F46E5),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      children: [
        const Icon3D(
          icon: Icons.stars_rounded,
          colors: [Color(0xFFFFD66B), Color(0xFFF09A1B)],
          size: 52,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'رصيد النقاط',
                style: TextStyle(color: Colors.black54, fontSize: 12.5),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$points',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: priceColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text('نقطة', style: TextStyle(color: Colors.black54)),
                ],
              ),
              const Text(
                'استخدم النقاط لترويج إعلاناتك وزيادة ظهورها',
                style: TextStyle(fontSize: 11.5, color: Colors.black45),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget adTile(Json ad) {
    final images = ad['images'];
    final hasImg = images is List && images.isNotEmpty;
    final promoted = Repo.isPromoted(ad);
    final active = '${ad['status']}' == 'active';
    final grad = gradOfCategoryId(ad['category_id']);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x144F46E5),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AdDetailsScreen(ad: ad)),
              );
              if (mounted) reload();
            },
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: hasImg
                        ? adImage(images[0], fit: BoxFit.cover)
                        : Center(
                            child: Icon3D(
                              icon: iconOfCategoryId(ad['category_id']),
                              colors: grad,
                              size: 60,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ad['title']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        priceText(ad),
                        style: const TextStyle(
                          color: priceColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: adStatusColor(ad['status'])
                                  .withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              adStatusText(ad['status']),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: adStatusColor(ad['status']),
                              ),
                            ),
                          ),
                          if (promoted) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.star_rounded,
                                size: 15, color: accent),
                            const Text(
                              'مروَّج حتى',
                              style: TextStyle(fontSize: 11, color: accent),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              shortDate(ad['promoted_until']),
                              style: const TextStyle(
                                  fontSize: 11, color: accent),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (active)
            SizedBox(
              width: double.infinity,
              height: 42,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: accent),
                onPressed: () => promote(ad),
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: Text(promoted ? 'تمديد الترويج' : 'ترويج الإعلان'),
              ),
            )
          else
            const Text(
              'الترويج متاح بعد موافقة الإدارة على الإعلان',
              style: TextStyle(fontSize: 12, color: Colors.black45),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    if (await openEditAd(context, ad) && mounted) reload();
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('تعديل'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                  ),
                  onPressed: () async {
                    if (await confirmDeleteAd(context, ad) && mounted) {
                      reload();
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('مسح'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعلاناتي')),
    body: FutureBuilder<List<Json>>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: EmptyState(
              icon: Icons.error_outline,
              text: 'تعذر تحميل الإعلانات: ${snap.error}',
            ),
          );
        }
        final ads = snap.data ?? <Json>[];
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              pointsCard(),
              if (ads.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: EmptyState(
                    icon: Icons.campaign_outlined,
                    text: 'ما نشرت أي إعلان بعد',
                  ),
                )
              else
                for (final ad in ads) adTile(ad),
            ],
          ),
        );
      },
    ),
  );
}

class PromoteSheet extends StatefulWidget {
  const PromoteSheet({super.key, required this.ad, required this.points});
  final Json ad;
  final int points;

  @override
  State<PromoteSheet> createState() => _PromoteSheetState();
}

class _PromoteSheetState extends State<PromoteSheet> {
  int selected = 1;
  bool busy = false;
  late int points = widget.points;

  String dayLabel(int days) {
    switch (days) {
      case 1:
        return 'يوم واحد';
      case 3:
        return '3 أيام';
      case 7:
        return '7 أيام';
      case 30:
        return 'شهر كامل';
      case 180:
        return '6 أشهر';
      default:
        return '$days يوم';
    }
  }

  Future<void> topUp() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TopUpSheet(),
    );
    if (changed == true) {
      final p = await Repo.points();
      if (mounted) setState(() => points = p);
    }
  }

  Future<void> confirm() async {
    final pkg = Repo.promoPackages[selected];
    final days = pkg['days']!;
    final cost = pkg['points']!;
    if (points < cost) {
      snack(context, 'رصيدك من النقاط غير كافٍ');
      return;
    }
    setState(() => busy = true);
    try {
      await Repo.promoteAd(widget.ad, days, cost);
      if (!mounted) return;
      snack(context, 'تم ترويج الإعلان بنجاح');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      snack(
        context,
        '$e'.contains('NOT_ENOUGH_POINTS')
            ? 'رصيدك من النقاط غير كافٍ'
            : 'تعذر الترويج: $e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cost = Repo.promoPackages[selected]['points']!;
    final enough = points >= cost;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'اختر باقة الترويج',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Text('رصيدك الحالي',
                    style: TextStyle(color: Colors.black54)),
                const SizedBox(width: 6),
                Text(
                  '$points',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: priceColor,
                  ),
                ),
                const SizedBox(width: 4),
                const Text('نقطة', style: TextStyle(color: Colors.black54)),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < Repo.promoPackages.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => selected = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: selected == i ? primarySoft : Colors.white,
                      border: Border.all(
                        color: selected == i ? primary : Colors.black12,
                        width: selected == i ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected == i
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            dayLabel(Repo.promoPackages[i]['days']!),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${Repo.promoPackages[i]['points']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: priceColor,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text('نقطة'),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pointsPriceText(Repo.promoPackages[i]['points']!),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 2),
            Text(
              'كل نقطة = ${fmtNum(kPointValueIQD)} دينار عراقي',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 4),
            const Text(
              'الإعلان المروَّج يظهر أولاً في القوائم مع شارة مميز',
              style: TextStyle(fontSize: 12, color: Colors.black45),
            ),
            if (!enough) ...[
              const SizedBox(height: 6),
              const Text(
                'رصيدك من النقاط غير كافٍ',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ],
            const SizedBox(height: 14),
            if (!enough) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : topUp,
                  icon: const Icon(Icons.account_balance_wallet_rounded),
                  label: const Text('شحن النقاط'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: accent),
                onPressed: (busy || !enough) ? null : confirm,
                icon: const Icon(Icons.rocket_launch_rounded),
                label: Text(busy ? 'يرجى الانتظار...' : 'ترويج الآن'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── المساعدة والدعم (تذاكر) ─────────────────────────

Future<PickedAvatar?> pickSupportImage(BuildContext context) async {
  try {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    return PickedAvatar(bytes, ext);
  } catch (e) {
    if (context.mounted) snack(context, 'تعذر اختيار الصور: $e');
    return null;
  }
}

/// قائمة تذاكر المستخدم.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<Json> tickets = <Json>[];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final t = await Repo.myTickets();
      if (mounted) setState(() => tickets = t);
    } catch (e) {
      debugPrint('tickets load error: $e');
      if (mounted && tickets.isEmpty) snack(context, 'تعذر تحميل التذاكر: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openNew() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NewTicketScreen()),
    );
    await load();
  }

  Future<void> openTicket(Json t) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TicketScreen(ticket: t)),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المساعدة والدعم')),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: load,
                    child: tickets.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 80),
                              EmptyState(
                                icon: Icons.support_agent_rounded,
                                text:
                                    'ما عندك تذاكر. إذا عندك مشكلة أو استفسار افتح تذكرة جديدة',
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: tickets.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => ticketCard(tickets[i]),
                          ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: openNew,
                  icon: const Icon(Icons.add_comment_rounded),
                  label: const Text('فتح تذكرة جديدة'),
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget ticketCard(Json t) {
    final open = t['status'] == 'open';
    final adminReplied = t['last_from_admin'] == true;
    final subject = '${t['subject'] ?? ''}'.trim();
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openTicket(t),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject.isEmpty ? 'تذكرة' : subject,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      statusChip(open),
                      const SizedBox(width: 8),
                      if (open)
                        Text(
                          adminReplied ? 'رد الدعم' : 'بانتظار رد الدعم',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: adminReplied
                                ? const Color(0xFF16A34A)
                                : Colors.black45,
                          ),
                        ),
                      const Spacer(),
                      Text(
                        timeAgo(t['updated_at']),
                        style: const TextStyle(
                            fontSize: 11.5, color: Colors.black45),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_left, color: Colors.black38),
          ],
        ),
      ),
    );
  }
}

Widget statusChip(bool open) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: open ? const Color(0xFFDCFCE7) : const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        open ? 'مفتوحة' : 'مغلقة',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: open ? const Color(0xFF166534) : Colors.black54,
        ),
      ),
    );

/// فتح تذكرة جديدة: صورة المشكلة (اختيارية) + وصف المشكلة.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key});

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final input = TextEditingController();
  PickedAvatar? image;
  bool sending = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    final p = await pickSupportImage(context);
    if (p != null && mounted) setState(() => image = p);
  }

  Future<void> submit() async {
    final text = input.text.trim();
    if (text.length < 5) {
      snack(context, 'اكتب وصف المشكلة');
      return;
    }
    setState(() => sending = true);
    try {
      final t = await Repo.createTicket(
        text,
        image: image?.bytes,
        ext: image?.ext ?? 'jpg',
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => TicketScreen(ticket: t)),
      );
    } catch (e) {
      if (mounted) {
        setState(() => sending = false);
        snack(context, 'تعذر الإرسال: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فتح تذكرة جديدة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'صورة المشكلة (اختياري)',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: sending ? null : pick,
            child: Container(
              height: 190,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primary.withOpacity(0.35)),
              ),
              clipBehavior: Clip.antiAlias,
              child: image == null
                  ? const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined,
                            size: 44, color: primary),
                        SizedBox(height: 8),
                        Text('اضغط لإضافة صورة',
                            style: TextStyle(color: Colors.black54)),
                      ],
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(image!.bytes, fit: BoxFit.cover),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: CircleAvatar(
                            backgroundColor: Colors.black54,
                            child: IconButton(
                              icon: const Icon(Icons.close,
                                  color: Colors.white),
                              onPressed: sending
                                  ? null
                                  : () => setState(() => image = null),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'وصف المشكلة',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: input,
            enabled: !sending,
            minLines: 5,
            maxLines: 10,
            maxLength: 2000,
            decoration: InputDecoration(
              hintText: tt(context, 'اكتب مشكلتك بالتفصيل...'),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: sending ? null : submit,
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: sending
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white),
                    )
                  : const Text('إرسال للدعم'),
            ),
          ),
        ],
      ),
    );
  }
}

/// محادثة تذكرة واحدة بين المستخدم والدعم.
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.ticket});
  final Json ticket;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  final input = TextEditingController();
  late Json ticket = widget.ticket;
  List<Json> msgs = <Json>[];
  PickedAvatar? pending;
  bool sending = false;
  Timer? timer;

  bool get isOpen => ticket['status'] == 'open';
  String get tid => '${ticket['id']}';

  @override
  void initState() {
    super.initState();
    load();
    if (!kSkipLogin) {
      timer = Timer.periodic(const Duration(seconds: 6), (_) => load());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final m = await Repo.ticketMessages(tid);
      final t = await Repo.ticketById(tid);
      if (!mounted) return;
      setState(() {
        msgs = m;
        ticket = t;
      });
    } catch (e) {
      debugPrint('ticket load error: $e');
      if (mounted && msgs.isEmpty) snack(context, 'تعذر تحميل الرسائل: $e');
    }
  }

  Future<void> pickImage() async {
    final p = await pickSupportImage(context);
    if (p != null && mounted) setState(() => pending = p);
  }

  Future<void> send() async {
    final text = input.text.trim();
    if ((text.isEmpty && pending == null) || sending) return;
    final img = pending;
    setState(() => sending = true);
    try {
      await Repo.sendTicketMessage(
        tid,
        text,
        image: img?.bytes,
        ext: img?.ext ?? 'jpg',
      );
      input.clear();
      pending = null;
    } catch (e) {
      if (mounted) snack(context, 'تعذر الإرسال: $e');
    }
    if (mounted) setState(() => sending = false);
    await load();
  }

  Future<void> closeIt() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إغلاق التذكرة'),
        content: const Text(
            'هل انحلت مشكلتك؟ بعد الإغلاق ما تكدر ترسل رسائل جديدة بهذي التذكرة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إغلاق التذكرة'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Repo.closeTicket(tid);
      await load();
      if (mounted) snack(context, 'تم إغلاق التذكرة');
    } catch (e) {
      if (mounted) snack(context, 'تعذر الإغلاق: $e');
    }
  }

  void viewImage(String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(url, fit: BoxFit.contain),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget bubble(Json m) {
    final fromAdmin = m['from_admin'] == true;
    final path = m['image_path'];
    final hasImage = path is String && path.isNotEmpty;
    final body = '${m['body'] ?? ''}';
    return Align(
      alignment: fromAdmin
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: fromAdmin ? Colors.white : primary,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (fromAdmin)
              const Text(
                'الدعم',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
            if (hasImage)
              FutureBuilder<String?>(
                future: Repo.supportImageUrl(path),
                builder: (_, snap) {
                  final url = snap.data;
                  if (url == null) {
                    return const SizedBox(
                      height: 120,
                      child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    );
                  }
                  return GestureDetector(
                    onTap: () => viewImage(url),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(url,
                            height: 170, fit: BoxFit.cover),
                      ),
                    ),
                  );
                },
              ),
            if (!(hasImage && body == '📷 صورة'))
              Text(
                body,
                style: TextStyle(
                  color: fromAdmin ? Colors.black87 : Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = msgs.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('التذكرة'),
        actions: [
          if (isOpen)
            TextButton.icon(
              onPressed: closeIt,
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('إغلاق التذكرة'),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                statusChip(isOpen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${ticket['subject'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12.5, color: Colors.black54),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              itemBuilder: (_, i) => bubble(items[i]),
            ),
          ),
          if (!isOpen)
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                color: const Color(0xFFE5E7EB),
                padding: const EdgeInsets.all(14),
                child: const Text(
                  'هذي التذكرة مغلقة. إذا عندك مشكلة جديدة افتح تذكرة جديدة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pending != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(pending!.bytes,
                                    height: 70, fit: BoxFit.cover),
                              ),
                              Positioned(
                                top: 0,
                                left: 0,
                                child: GestureDetector(
                                  onTap: () => setState(() => pending = null),
                                  child: const CircleAvatar(
                                    radius: 11,
                                    backgroundColor: Colors.black54,
                                    child: Icon(Icons.close,
                                        size: 14, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: tt(context, 'إرفاق صورة'),
                          icon: const Icon(Icons.attach_file_rounded,
                              color: primary),
                          onPressed: sending ? null : pickImage,
                        ),
                        Expanded(
                          child: TextField(
                            controller: input,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText:
                                  tt(context, 'اكتب رسالتك للدعم...'),
                              filled: true,
                              fillColor: const Color(0xFFF1F4F3),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: tt(context, 'إرسال'),
                          icon: sending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.send, color: primary),
                          onPressed: sending ? null : send,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}


// ───────────────────────── الشروط والخصوصية ─────────────────────────

const String kTermsText = r'''شروط الاستخدام – تطبيق سوقنا عراقي

آخر تحديث: 5 ديسمبر 2026

مرحباً بك في تطبيق سوقنا عراقي. باستخدامك للتطبيق أو إنشاء حساب فيه، فإنك توافق على الالتزام بشروط وأحكام الاستخدام الموضحة أدناه.

1. التعريف بالتطبيق

سوقنا عراقي هو منصة إلكترونية تتيح للمستخدمين عرض المنتجات والخدمات والإعلانات والتواصل بين البائعين والمشترين داخل العراق.

2. إنشاء الحساب

- يجب تقديم معلومات صحيحة ودقيقة عند التسجيل.
- يتحمل المستخدم مسؤولية المحافظة على بيانات تسجيل الدخول.
- يمنع إنشاء حسابات وهمية أو استخدام معلومات مضللة.
- يتحمل صاحب الحساب مسؤولية جميع الأنشطة التي تتم من خلال حسابه.

3. نشر الإعلانات

- يجب أن تكون الإعلانات حقيقية وواضحة.
- يجب إدخال السعر والوصف والمعلومات الصحيحة للمنتج أو الخدمة.
- يجب استخدام صور مناسبة تعبر عن المنتج المعروض.
- يمنع نشر الإعلانات المكررة أو المضللة.
- يمنع نشر المنتجات والخدمات المحظورة قانونياً.

4. مسؤولية البائع

- يتحمل البائع مسؤولية صحة المعلومات والصور والأسعار المنشورة.
- يلتزم البائع بتقديم وصف حقيقي للمنتجات والخدمات.
- يتحمل البائع مسؤولية الاتفاقات التي يجريها مع المشترين.
- يجب عدم استخدام التطبيق في عمليات الاحتيال أو التضليل.

5. مسؤولية المشتري

- يتحمل المشتري مسؤولية التحقق من المنتج والبائع قبل إتمام عملية الشراء.
- ينصح بالتأكد من حالة المنتج وسعره ومواصفاته.
- يجب عدم إرسال الأموال أو المعلومات الشخصية الحساسة إلى جهات غير موثوقة.

6. الإعلانات الممنوعة

يمنع نشر:

- المنتجات الممنوعة قانونياً.
- الإعلانات الاحتيالية أو الوهمية.
- المحتوى المخالف للآداب العامة والقوانين.
- الإعلانات التي تتضمن إساءة أو تهديداً أو تشهيراً.
- المنتجات المقلدة أو المسروقة.
- أي محتوى يخالف القوانين والتعليمات المعمول بها في العراق.

7. الترويج والإعلانات المدفوعة

قد يوفر التطبيق خدمات ترويج للإعلانات مقابل رسوم محددة. وتخضع هذه الخدمات للأسعار والمدة والمميزات الموضحة للمستخدم قبل إتمام عملية الدفع.

8. المحفظة والرصيد

إذا كان التطبيق يوفر محفظة إلكترونية أو رصيداً داخلياً، فإن استخدام الرصيد يخضع للضوابط المعروضة داخل التطبيق، ويتحمل المستخدم مسؤولية التأكد من تفاصيل عمليات الشحن والاستخدام.

9. حقوق إدارة التطبيق

تحتفظ إدارة سوقنا عراقي بالحق في:

- حذف الإعلانات المخالفة.
- إيقاف أو تقييد الحسابات المخالفة.
- رفض المحتوى غير المناسب.
- تحديث الخدمات والميزات.
- تعديل شروط الاستخدام عند الحاجة.

10. حدود المسؤولية

سوقنا عراقي منصة وسيطة لعرض الإعلانات والتواصل بين المستخدمين، ولا يكون التطبيق طرفاً في عمليات البيع والشراء أو الاتفاقات المباشرة بين البائع والمشتري، ما لم يتم الإعلان صراحة عن خدمة أخرى تنظمها إدارة التطبيق.

ولا يتحمل التطبيق مسؤولية جودة المنتجات أو صحة تعاملات المستخدمين أو النزاعات الناشئة بينهم، مع احتفاظه بحق اتخاذ الإجراءات المناسبة تجاه البلاغات والمخالفات.

11. إساءة استخدام التطبيق

يمنع استخدام التطبيق للإضرار بالمستخدمين أو محاولة اختراق النظام أو تعطيل الخدمات أو استغلال الثغرات التقنية أو الوصول غير المصرح به إلى البيانات.

12. تعديل الشروط

يحق لإدارة التطبيق تعديل شروط الاستخدام أو تحديثها عند الحاجة، ويعتبر استمرار المستخدم في استخدام التطبيق بعد نشر التحديث موافقة على الشروط المعدلة.

13. التواصل والدعم

يمكن للمستخدم التواصل مع فريق دعم سوقنا عراقي للإبلاغ عن المشكلات أو تقديم الشكاوى والاستفسارات.

باستخدامك تطبيق سوقنا عراقي، فإنك توافق على شروط الاستخدام والأحكام المذكورة أعلاه.''';

const String kPrivacyText = r'''سياسة الخصوصية – تطبيق سوقنا عراقي

آخر تحديث: 5 ديسمبر 2026

نرحب بكم في تطبيق سوقنا عراقي. نحن نحترم خصوصية المستخدمين ونلتزم بحماية بياناتهم ومعلوماتهم الشخصية، ونسعى إلى توفير بيئة آمنة وموثوقة للبيع والشراء والإعلان داخل جمهورية العراق.

1. المعلومات التي نجمعها

قد نقوم بجمع المعلومات التالية عند استخدام التطبيق:

- الاسم والمعلومات الشخصية التي يقدمها المستخدم.
- رقم الهاتف والبريد الإلكتروني عند التسجيل.
- معلومات الحساب والملف الشخصي.
- الصور والتفاصيل التي يضيفها المستخدم إلى الإعلانات.
- الموقع الجغرافي عند السماح باستخدامه.
- بيانات الاستخدام والتفاعل مع خدمات التطبيق.

2. كيفية استخدام المعلومات

نستخدم المعلومات للأغراض التالية:

- إنشاء الحسابات وإدارتها.
- نشر الإعلانات وعرض المنتجات والخدمات.
- تسهيل التواصل بين البائع والمشتري.
- تحسين أداء التطبيق وتطوير خدماته.
- حماية الحسابات ومنع الاحتيال والإعلانات المخالفة.
- إرسال الإشعارات المتعلقة بالحساب والإعلانات.

3. حماية المعلومات

نتخذ الإجراءات التقنية والتنظيمية المناسبة لحماية بيانات المستخدمين من الوصول غير المصرح به أو التعديل أو الإفصاح أو الاستخدام غير القانوني.

4. مشاركة المعلومات

لا نقوم ببيع البيانات الشخصية للمستخدمين. وقد تتم مشاركة بعض المعلومات عند الضرورة لتشغيل خدمات التطبيق أو الامتثال للمتطلبات القانونية أو حماية حقوق المستخدمين.

5. الإعلانات والمحتوى

المعلومات التي يضيفها المستخدم إلى إعلانه، مثل الصور والوصف والسعر، قد تكون متاحة للعرض العام داخل التطبيق.

6. ملفات تعريف الارتباط والتقنيات المشابهة

قد نستخدم تقنيات تخزين محلية أو تقنيات مشابهة لتحسين تجربة الاستخدام وحفظ بعض الإعدادات وتسهيل عمل التطبيق.

7. حذف الحساب والبيانات

يمكن للمستخدم طلب حذف حسابه من خلال الخيارات المتاحة داخل التطبيق أو التواصل مع فريق الدعم. وقد نحتفظ ببعض البيانات عند وجود التزام قانوني بذلك.

8. خصوصية الأطفال

خدمات التطبيق ليست موجهة للأطفال، ولا نشجع على إنشاء حسابات أو مشاركة معلومات شخصية من قبل من لا يملكون الأهلية القانونية لاستخدام الخدمة.

9. التعديلات على سياسة الخصوصية

يحق لإدارة التطبيق تحديث سياسة الخصوصية عند الحاجة، وسيتم نشر النسخة المحدثة داخل التطبيق.

10. التواصل معنا

إذا كانت لديك أي أسئلة أو استفسارات حول سياسة الخصوصية، يمكنك التواصل مع فريق دعم تطبيق سوقنا عراقي.

باستخدامك تطبيق سوقنا عراقي، فإنك تقر باطلاعك على سياسة الخصوصية هذه.''';

/// شاشة نص قانوني: السطر الأول عنوان، "N. عنوان" عنوان قسم، "- " نقطة.
// ───────────────────────── عن سوقنا ─────────────────────────

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Widget feature(IconData icon, String title, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(sub,
                      style: const TextStyle(
                          fontSize: 13, color: Colors.black54, height: 1.5)),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text('عن سوقنا')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset('assets/app_icon.png',
                            width: 84, height: 84, fit: BoxFit.cover),
                      ),
                      const SizedBox(height: 12),
                      Text('سوقنا',
                          style: const TextStyle(
                              fontSize: 26, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text('بيع واشتري بالقرب منك',
                          style: const TextStyle(
                              fontSize: 14, color: Colors.black54)),
                      const SizedBox(height: 6),
                      mat.Text('1.0.0',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 12.5, color: Colors.black45)),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'سوقنا تطبيق عراقي للإعلانات المبوّبة، يربط البائع بالمشتري '
                  'القريب منه بسهولة وبدون تعقيد. انشر إعلانك بدقائق، '
                  'وتواصل مباشرة مع الطرف الثاني عبر المحادثة داخل التطبيق.',
                  style: const TextStyle(fontSize: 14.5, height: 1.8),
                ),
                const SizedBox(height: 20),
                Text('شنو تلكى بسوقنا',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: primary)),
                const SizedBox(height: 12),
                feature(Icons.sell_outlined, 'انشر إعلانك بسهولة',
                    'سيارات، عقارات، موبايلات، أثاث وملابس بصور وتفاصيل واضحة.'),
                feature(Icons.location_on_outlined, 'قريب منك',
                    'تصفّح الإعلانات حسب منطقتك وابحث بسرعة عن اللي تحتاجه.'),
                feature(Icons.chat_bubble_outline, 'محادثة مباشرة',
                    'تواصل مع البائع أو المشتري من داخل التطبيق.'),
                feature(Icons.campaign_outlined, 'ترويج الإعلان',
                    'ارفع إعلانك للمقدمة بنقاط المحفظة ليوصل لناس أكثر.'),
                feature(Icons.support_agent, 'دعم فني',
                    'عن طريق تذاكر الدعم نرد عليك ونحل مشكلتك.'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LegalScreen extends StatelessWidget {
  final String title;
  final String text;
  const LegalScreen({super.key, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final children = <Widget>[];
    var first = true;
    for (final raw in lines) {
      final l = raw.trim();
      if (l.isEmpty) continue;
      if (first) {
        first = false;
        children.add(Text(
          l,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ));
        continue;
      }
      if (l.startsWith('آخر تحديث')) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(l,
              style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
        ));
      } else if (RegExp(r'^\d+\.\s').hasMatch(l)) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(l,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: primary)),
        ));
      } else if (l.startsWith('- ')) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 5, right: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 8, left: 8),
                child: Icon(Icons.circle, size: 6, color: primary),
              ),
              Expanded(
                child: Text(l.substring(2),
                    style: const TextStyle(fontSize: 14.5, height: 1.6)),
              ),
            ],
          ),
        ));
      } else {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(l, style: const TextStyle(fontSize: 14.5, height: 1.7)),
        ));
      }
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}


/// بطاقة رقم المستخدم (ID) مع زر نسخ
class MyIdCard extends StatefulWidget {
  const MyIdCard({super.key});

  @override
  State<MyIdCard> createState() => _MyIdCardState();
}

class _MyIdCardState extends State<MyIdCard> {
  int? publicId;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (kSkipLogin) return;
    try {
      final r = await supabase
          .from('profiles')
          .select('public_id')
          .eq('id', Repo.myId)
          .maybeSingle();
      final v = r?['public_id'];
      if (mounted && v != null) setState(() => publicId = (v as num).toInt());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (publicId == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: primarySoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.badge_outlined, color: primary),
          const SizedBox(width: 10),
          const Text('رقم حسابك (ID)',
              style: TextStyle(color: Colors.black54)),
          const Spacer(),
          mat.Text(
            '$publicId',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
                fontWeight: FontWeight.w900, fontSize: 18, color: primaryDark),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 20, color: primary),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '$publicId'));
              snack(context, 'تم نسخ الرقم');
            },
          ),
        ],
      ),
    );
  }
}
