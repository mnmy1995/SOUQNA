import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:supabase_flutter/supabase_flutter.dart';

/// true  = تخطي تسجيل الدخول: التطبيق يشتغل كامل بوضع تجريبي (بدون Supabase).
/// false = يرجع تسجيل الدخول برقم الهاتف + OTP ويشتغل على Supabase الحقيقي.
const bool kSkipLogin = true;

SupabaseClient get supabase => Supabase.instance.client;
const green = Color(0xFF087E72);
const greenSoft = Color(0xFFE3F3F0);

typedef Json = Map<String, dynamic>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'سوقنا',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: green),
      scaffoldBackgroundColor: const Color(0xFFF7F9F8),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: greenSoft,
      ),
    ),
    home: const MainShell(),
  );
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
  if (p == null) return 'السعر عند الاتصال';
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
  'directions_car': Icons.directions_car_filled_outlined,
  'home_work': Icons.home_work_outlined,
  'devices': Icons.devices_other,
  'chair': Icons.chair_outlined,
  'checkroom': Icons.checkroom_outlined,
  'work': Icons.work_outline,
  'pets': Icons.pets_outlined,
  'sports_soccer': Icons.sports_soccer_outlined,
  'kitchen': Icons.kitchen_outlined,
  'category': Icons.category_outlined,
};

IconData categoryIcon(String? name) {
  final n = (name ?? '').toLowerCase();
  if (n.contains('سيار') || n.contains('مركب')) {
    return Icons.directions_car_filled_outlined;
  }
  if (n.contains('عقار') || n.contains('بيوت') || n.contains('أراض')) {
    return Icons.home_work_outlined;
  }
  if (n.contains('موبايل') || n.contains('هاتف') || n.contains('الكترون') ||
      n.contains('إلكترون')) {
    return Icons.devices_other;
  }
  if (n.contains('أجهز')) return Icons.kitchen_outlined;
  if (n.contains('أثاث') || n.contains('اثاث') || n.contains('منزل') ||
      n.contains('مفروش')) {
    return Icons.chair_outlined;
  }
  if (n.contains('ملابس') || n.contains('أزياء') || n.contains('ازياء')) {
    return Icons.checkroom_outlined;
  }
  if (n.contains('وظائف') || n.contains('عمل')) return Icons.work_outline;
  if (n.contains('حيوان') || n.contains('طيور')) return Icons.pets_outlined;
  if (n.contains('رياض')) return Icons.sports_soccer_outlined;
  if (n.contains('خدم')) return Icons.handyman_outlined;
  return Icons.category_outlined;
}

IconData categoryIconOf(Json c) =>
    _iconByName['${c['icon']}'] ?? categoryIcon('${c['name_ar']}');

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
    {'id': 6, 'name_ar': 'وظائف وخدمات', 'icon': 'work'},
    {'id': 7, 'name_ar': 'الحيوانات والطيور', 'icon': 'pets'},
    {'id': 8, 'name_ar': 'الرياضة والهوايات', 'icon': 'sports_soccer'},
    {'id': 9, 'name_ar': 'الأجهزة المنزلية', 'icon': 'kitchen'},
    {'id': 10, 'name_ar': 'أخرى', 'icon': 'category'},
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
      'id': 'a6', 'seller_id': 'u3', 'status': 'active', 'category_id': 6,
      'title': 'مطلوب موظف مبيعات لمحل موبايلات',
      'description': 'مطلوب شاب للعمل في محل موبايلات، خبرة سنة على الأقل، الدوام من 10 صباحاً حتى 8 مساءً.',
      'price': null, 'currency': 'IQD', 'negotiable': false,
      'condition': 'unspecified', 'governorate': 'كربلاء', 'created_at': _ago(900),
    },
    {
      'id': 'a7', 'seller_id': 'u1', 'status': 'active', 'category_id': 7,
      'title': 'زوج حمام زاجل أصيل',
      'description': 'زوج حمام زاجل سلالة ممتازة، مطعّم ومجهّز، للجادين فقط.',
      'price': 75000, 'currency': 'IQD', 'negotiable': true,
      'condition': 'unspecified', 'governorate': 'نينوى', 'created_at': _ago(1500),
    },
    {
      'id': 'a8', 'seller_id': 'me', 'status': 'active', 'category_id': 8,
      'title': 'دراجة هوائية جبلية للبيع',
      'description': 'دراجة جبلية 26 إنچ، 21 سرعة، فرامل ديسك، حالتها زينة.',
      'price': 120000, 'currency': 'IQD', 'negotiable': true,
      'condition': 'used', 'governorate': 'بغداد', 'created_at': _ago(2200),
    },
    {
      'id': 'a9', 'seller_id': 'me', 'status': 'active', 'category_id': 9,
      'title': 'غسالة LG أوتوماتيك 9 كيلو',
      'description': 'غسالة LG اوتوماتيك، تشتغل بدون أي مشكلة، سبب البيع شراء غيرها.',
      'price': 350000, 'currency': 'IQD', 'negotiable': false,
      'condition': 'used', 'governorate': 'كركوك', 'created_at': _ago(3000),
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
  static bool get loggedIn => kSkipLogin || supabase.auth.currentUser != null;
  static String get myId =>
      kSkipLogin ? 'me' : (supabase.auth.currentUser?.id ?? '');

  static final Map<int, Json> catById = {};
  static final Set<String> favs = <String>{};

  static IconData iconOfCategoryId(dynamic id) {
    final key = id is num ? id.toInt() : null;
    final c = catById[key];
    return c == null ? Icons.category_outlined : categoryIconOf(c);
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
          .order('sort_order');
      list = List<Json>.from(rows);
    }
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
        .order('name_ar');
    return List<Json>.from(rows);
  }

  static const _cols =
      'id,seller_id,title,description,price,currency,negotiable,condition,created_at,category_id,governorates(name_ar)';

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
        f = f.eq('seller_id', myId);
      } else {
        f = f.eq('status', 'active');
      }
      if (categoryId != null) f = f.eq('category_id', categoryId);
      if (ids != null) f = f.inFilter('id', ids.toList());
      final rows = await f.order('created_at', ascending: false).limit(80);
      list = List<Json>.from(rows);
    }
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

  static Future<List<Json>> conversations() async {
    if (kSkipLogin) {
      return Demo.conversations.map((c) {
        final m = Demo.messages[c['id']] ?? [];
        return <String, dynamic>{
          'id': c['id'],
          'title': c['title'],
          'last': m.isEmpty ? 'ابدأ المحادثة' : '${m.last['body']}',
          'time': m.isEmpty ? '' : timeAgo(m.last['sent_at']),
        };
      }).toList();
    }
    final rows = await supabase
        .from('conversations')
        .select('id,ad_id,buyer_id,seller_id,created_at,ads(title)')
        .order('created_at', ascending: false);
    return List<Json>.from(rows).map((c) {
      final ad = c['ads'];
      return <String, dynamic>{
        'id': c['id'],
        'title': ad is Map ? '${ad['title']}' : 'محادثة',
        'last': 'افتح المحادثة',
        'time': timeAgo(c['created_at']),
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

  static Future<List<Json>> messages(String convId) async {
    if (kSkipLogin) return List<Json>.from(Demo.messages[convId] ?? []);
    final rows = await supabase
        .from('messages')
        .select('id,sender_id,body,sent_at')
        .eq('conversation_id', convId)
        .order('sent_at');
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

  static Future<void> createAd(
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
        'category_id': d['category_id'],
        'governorate': d['governorate_name'] ?? '',
        'images': bytes,
      });
      return;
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
          'status': 'pending',
        })
        .select('id')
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
  }

  static Future<void> report(String adId, String reason) async {
    if (kSkipLogin) return;
    await supabase
        .from('reports')
        .insert({'reporter_id': myId, 'ad_id': adId, 'reason': reason});
  }

  static Future<Json> profile() async {
    if (kSkipLogin) {
      return {'display_name': 'مستخدم تجريبي', 'phone': 'وضع التجربة'};
    }
    final u = supabase.auth.currentUser;
    if (u == null) return {'display_name': 'زائر', 'phone': ''};
    final row = await supabase
        .from('profiles')
        .select('display_name,phone')
        .eq('id', u.id)
        .maybeSingle();
    return row ?? {'display_name': 'مستخدم', 'phone': u.phone ?? ''};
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
            const Icon(Icons.lock_outline, size: 64, color: green),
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
  final phone = TextEditingController(text: '+964');
  final otp = TextEditingController();
  bool sent = false, busy = false;

  Future<void> sendCode() async {
    setState(() => busy = true);
    try {
      await supabase.auth.signInWithOtp(phone: phone.text.trim());
      setState(() => sent = true);
      if (mounted) {
        snack(context, 'تم إرسال رمز التحقق إذا كان الرقم صالحاً');
      }
    } catch (e) {
      if (mounted) snack(context, 'تعذر إرسال الرمز: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verify() async {
    setState(() => busy = true);
    try {
      await supabase.auth.verifyOTP(
        phone: phone.text.trim(),
        token: otp.text.trim(),
        type: OtpType.sms,
      );
      await Repo.loadFavs();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainShell()),
        );
      }
    } catch (e) {
      if (mounted) snack(context, 'رمز غير صحيح أو منتهي: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.storefront, size: 76, color: green),
              const SizedBox(height: 12),
              const Text(
                'سوقنا',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
              ),
              const Text('بيع واشتري بالقرب منك'),
              const SizedBox(height: 28),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف مع مفتاح الدولة',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              if (sent) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: otp,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رمز التحقق OTP',
                    prefixIcon: Icon(Icons.sms_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : (sent ? verify : sendCode),
                  child: Text(
                    busy
                        ? 'يرجى الانتظار...'
                        : (sent ? 'تحقق ودخول' : 'إرسال رمز التحقق'),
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

// ───────────────────────── الهيكل الرئيسي ─────────────────────────

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;

  @override
  void initState() {
    super.initState();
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
        return HomeScreen(onSeeAllCategories: () => setState(() => index = 1));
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

  @override
  Widget build(BuildContext context) => Scaffold(
    body: currentPage,
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () async {
        if (!await ensureLogin(context)) return;
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateAdScreen()),
        );
        if (mounted) setState(() {});
      },
      icon: const Icon(Icons.add),
      label: const Text('أضف إعلاناً'),
    ),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (v) => setState(() => index = v),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home, color: green),
          label: 'الرئيسية',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded, color: green),
          label: 'الأقسام',
        ),
        NavigationDestination(
          icon: Icon(Icons.favorite_border),
          selectedIcon: Icon(Icons.favorite, color: green),
          label: 'المفضلة',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          selectedIcon: Icon(Icons.chat_bubble, color: green),
          label: 'المحادثات',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person, color: green),
          label: 'حسابي',
        ),
      ],
    ),
  );
}

// ───────────────────────── مكونات مشتركة ─────────────────────────

class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, required this.onTap});
  final Json category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: greenSoft,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(categoryIconOf(category), color: green, size: 29),
        ),
        const SizedBox(height: 7),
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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 92,
                height: 92,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: greenSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: hasImg
                    ? Image.memory(images[0] as Uint8List, fit: BoxFit.cover)
                    : Icon(
                        Repo.iconOfCategoryId(ad['category_id']),
                        color: green,
                        size: 40,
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
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      priceText(ad),
                      style: const TextStyle(
                        color: green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 15, color: Colors.black45),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            gov.isEmpty ? 'العراق' : gov,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black54),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.access_time,
                            size: 15, color: Colors.black45),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            timeAgo(ad['created_at']),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black54),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'المفضلة',
                icon: Icon(
                  fav ? Icons.favorite : Icons.favorite_border,
                  color: fav ? Colors.red : Colors.black45,
                ),
                onPressed: () async {
                  if (!await ensureLogin(context)) return;
                  try {
                    await Repo.toggleFav(id);
                  } catch (e) {
                    if (context.mounted) snack(context, 'تعذر التحديث: $e');
                  }
                  if (mounted) setState(() {});
                },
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
            : ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onSeeAllCategories});
  final VoidCallback? onSeeAllCategories;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final search = TextEditingController();
  late Future<List<Json>> catsF;
  late Future<List<Json>> adsF;

  @override
  void initState() {
    super.initState();
    catsF = Repo.categories();
    adsF = _loadAds();
  }

  Future<List<Json>> _loadAds() async {
    await Repo.categories(); // لتعبئة أيقونات الأقسام قبل رسم الإعلانات
    return Repo.ads(term: search.text);
  }

  Future<void> reload() async {
    setState(() {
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
    appBar: AppBar(
      title: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.storefront, color: green),
          SizedBox(width: 8),
          Text('سوقنا'),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(Icons.refresh),
          onPressed: reload,
        ),
        IconButton(
          tooltip: 'الإشعارات',
          icon: const Icon(Icons.notifications_none),
          onPressed: () => snack(context, 'لا توجد إشعارات جديدة'),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: green,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'كل ما تحتاجه.. أقرب إليك',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'تسوّق، بيع، واكتشف عروض منطقتك',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.local_offer_outlined, color: Colors.white54, size: 44),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => reload(),
              decoration: InputDecoration(
                hintText: 'ابحث عن منتج أو سيارة أو عقار...',
                prefixIcon: const Icon(Icons.search, color: green),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: reload,
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 8, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'تسوّق حسب القسم',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                TextButton(
                  onPressed: widget.onSeeAllCategories,
                  child: const Text('كل الأقسام'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 112,
            child: FutureBuilder<List<Json>>(
              future: catsF,
              builder: (context, cs) {
                if (!cs.hasData) {
                  return const Center(
                    child: SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                return ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: cs.data!
                      .map<Widget>(
                        (c) => SizedBox(
                          width: 88,
                          child: CategoryTile(
                            category: c,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CategoryAdsScreen(category: c),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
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
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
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
                    ),
                  for (final ad in ads)
                    AdCard(
                      ad: ad,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AdDetailsScreen(ad: ad),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              );
            },
          ),
        ],
      ),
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
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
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

class CategoryAdsScreen extends StatelessWidget {
  const CategoryAdsScreen({super.key, required this.category});
  final Json category;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(categoryIconOf(category), color: green),
          const SizedBox(width: 8),
          Flexible(child: Text('${category['name_ar']}')),
        ],
      ),
    ),
    body: AdsFeed(
      loader: () =>
          Repo.ads(categoryId: (category['id'] as num).toInt()),
      emptyText: 'لا توجد إعلانات في هذا القسم حالياً',
      emptyIcon: categoryIconOf(category),
    ),
  );
}

// ───────────────────────── تفاصيل الإعلان ─────────────────────────

class AdDetailsScreen extends StatefulWidget {
  const AdDetailsScreen({super.key, required this.ad});
  final Json ad;

  @override
  State<AdDetailsScreen> createState() => _AdDetailsScreenState();
}

class _AdDetailsScreenState extends State<AdDetailsScreen> {
  bool busy = false;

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
          builder: (_) => ChatScreen(convId: convId, title: '${ad['title']}'),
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
      color: greenSoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: green),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الإعلان'),
        actions: [
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => snack(context, 'المشاركة ستتوفر قريباً'),
          ),
          IconButton(
            tooltip: 'المفضلة',
            icon: Icon(
              fav ? Icons.favorite : Icons.favorite_border,
              color: fav ? Colors.red : null,
            ),
            onPressed: toggleFav,
          ),
          IconButton(
            tooltip: 'إبلاغ',
            icon: const Icon(Icons.flag_outlined),
            onPressed: reportAd,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SizedBox(
            height: 240,
            child: hasImg
                ? PageView(
                    children: [
                      for (final b in images)
                        Image.memory(b as Uint8List, fit: BoxFit.cover),
                    ],
                  )
                : Container(
                    color: greenSoft,
                    child: Icon(
                      Repo.iconOfCategoryId(ad['category_id']),
                      size: 96,
                      color: green,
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
                    color: green,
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
                    if (ad['negotiable'] == true)
                      chip(Icons.sell_outlined, 'قابل للتفاوض'),
                  ],
                ),
                const Divider(height: 32),
                const Text(
                  'الوصف',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text('${ad['description']}', style: const TextStyle(height: 1.6)),
                const Divider(height: 32),
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: greenSoft,
                      child: Icon(Icons.person_outline, color: green),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${ad['seller_id']}' == Repo.myId
                            ? 'أنت صاحب هذا الإعلان'
                            : 'البائع',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.verified_user_outlined, color: green),
                  ],
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : startChat,
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(busy ? 'يرجى الانتظار...' : 'تواصل مع البائع'),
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
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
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
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    return ListTile(
                      tileColor: Colors.white,
                      leading: const CircleAvatar(
                        backgroundColor: greenSoft,
                        child: Icon(Icons.person_outline, color: green),
                      ),
                      title: Text(
                        '${c['title']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${c['last']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        '${c['time']}',
                        style: const TextStyle(
                            fontSize: 11, color: Colors.black45),
                      ),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              convId: '${c['id']}',
                              title: '${c['title']}',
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
  const ChatScreen({super.key, required this.convId, required this.title});
  final String convId;
  final String title;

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
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                            color: mine ? green : Colors.white,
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
                        hintText: 'اكتب رسالتك...',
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
                    tooltip: 'إرسال',
                    icon: const Icon(Icons.send, color: green),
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

class CreateAdScreen extends StatefulWidget {
  const CreateAdScreen({super.key});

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

  @override
  void initState() {
    super.initState();
    Repo.categories().then((v) {
      if (mounted) setState(() => cats = v);
    }).catchError((_) {});
    Repo.governorates().then((v) {
      if (mounted) setState(() => govs = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    title.dispose();
    desc.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> pickImages() async {
    try {
      final picked = await ImagePicker().pickMultiImage(imageQuality: 80);
      for (final x in picked) {
        if (files.length >= 6) break;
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
    if (d.length < 10) {
      snack(context, 'الوصف لازم يكون 10 أحرف على الأقل');
      return;
    }
    if (categoryId == null) {
      snack(context, 'اختر القسم');
      return;
    }
    final p = price.text.trim().isEmpty
        ? null
        : num.tryParse(normalizeDigits(price.text.trim()));
    if (price.text.trim().isNotEmpty && p == null) {
      snack(context, 'السعر غير صحيح');
      return;
    }
    String? govName;
    for (final g in govs) {
      if (g['id'] == govId) govName = '${g['name_ar']}';
    }
    setState(() => busy = true);
    try {
      await Repo.createAd(
        {
          'title': t,
          'description': d,
          'price': p,
          'currency': currency,
          'negotiable': negotiable,
          'condition': condition,
          'category_id': categoryId,
          'governorate_id': govId,
          'governorate_name': govName,
        },
        files,
        bytes,
      );
      if (!mounted) return;
      final msg = kSkipLogin
          ? 'تم نشر الإعلان'
          : 'تم إرسال الإعلان للمراجعة وسيظهر بعد الموافقة';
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
    labelText: label,
    prefixIcon: Icon(icon, color: green),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('أضف إعلاناً')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (files.length < 6)
                InkWell(
                  onTap: pickImages,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 92,
                    margin: const EdgeInsetsDirectional.only(end: 10),
                    decoration: BoxDecoration(
                      color: greenSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, color: green, size: 30),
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
                          files.removeAt(i);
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
          value: categoryId,
          decoration: deco('القسم', Icons.category_outlined),
          items: [
            for (final c in cats)
              DropdownMenuItem<int>(
                value: (c['id'] as num).toInt(),
                child: Text('${c['name_ar']}'),
              ),
          ],
          onChanged: (v) => setState(() => categoryId = v),
        ),
        const SizedBox(height: 12),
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
          secondary: const Icon(Icons.sell_outlined, color: green),
          value: negotiable,
          onChanged: (v) => setState(() => negotiable = v),
        ),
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
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: govId,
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
          decoration: deco('وصف الإعلان', Icons.description_outlined),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : submit,
          icon: const Icon(Icons.check_circle_outline),
          label: Text(busy ? 'يرجى الانتظار...' : 'نشر الإعلان'),
        ),
        const SizedBox(height: 30),
      ],
    ),
  );
}

// ───────────────────────── حسابي ─────────────────────────

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Json> future;

  @override
  void initState() {
    super.initState();
    future = Repo.profile();
  }

  Widget tile(IconData icon, String text, VoidCallback onTap,
      {Color? color}) =>
      ListTile(
        leading: Icon(icon, color: color ?? green),
        title: Text(text, style: TextStyle(color: color)),
        trailing: const Icon(Icons.chevron_left, color: Colors.black38),
        onTap: onTap,
      );

  Future<void> authAction() async {
    if (kSkipLogin) {
      snack(context, 'تسجيل الدخول مؤجّل حالياً. غيّر kSkipLogin إلى false لتفعيله.');
      return;
    }
    if (Repo.loggedIn) {
      await supabase.auth.signOut();
      Repo.favs.clear();
      if (mounted) setState(() => future = Repo.profile());
    } else {
      await ensureLogin(context);
      if (mounted) setState(() => future = Repo.profile());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('حسابي')),
    body: ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        FutureBuilder<Json>(
          future: future,
          builder: (context, snap) {
            final p = snap.data ?? {};
            final name = '${p['display_name'] ?? ''}'.trim();
            return Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: green,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.person, color: Colors.white, size: 34),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'مستخدم سوقنا' : name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${p['phone'] ?? ''}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              tile(Icons.campaign_outlined, 'إعلاناتي', () async {
                if (!await ensureLogin(context)) return;
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('إعلاناتي')),
                      body: AdsFeed(
                        loader: () async {
                          await Repo.categories();
                          return Repo.ads(mine: true);
                        },
                        emptyText: 'ما نشرت أي إعلان بعد',
                        emptyIcon: Icons.campaign_outlined,
                      ),
                    ),
                  ),
                );
              }),
              const Divider(height: 1),
              tile(Icons.edit_outlined, 'تعديل الملف الشخصي',
                  () => snack(context, 'قريباً')),
              const Divider(height: 1),
              tile(Icons.notifications_none, 'الإشعارات',
                  () => snack(context, 'لا توجد إشعارات جديدة')),
              const Divider(height: 1),
              tile(Icons.language, 'اللغة', () => snack(context, 'العربية')),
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
              tile(Icons.help_outline, 'المساعدة والدعم',
                  () => snack(context, 'قريباً')),
              const Divider(height: 1),
              tile(Icons.privacy_tip_outlined, 'سياسة الخصوصية',
                  () => snack(context, 'قريباً')),
              const Divider(height: 1),
              tile(Icons.description_outlined, 'شروط الاستخدام',
                  () => snack(context, 'قريباً')),
              const Divider(height: 1),
              tile(
                Icons.info_outline,
                'عن سوقنا',
                () => showAboutDialog(
                  context: context,
                  applicationName: 'سوقنا',
                  applicationVersion: '1.0.0',
                  applicationIcon:
                      const Icon(Icons.storefront, color: green, size: 40),
                  children: const [Text('بيع واشتري بالقرب منك')],
                ),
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
          child: tile(
            kSkipLogin || !Repo.loggedIn ? Icons.login : Icons.logout,
            kSkipLogin || !Repo.loggedIn
                ? 'تسجيل الدخول برقم الهاتف'
                : 'تسجيل الخروج',
            authAction,
            color: kSkipLogin || !Repo.loggedIn ? null : Colors.red,
          ),
        ),
        if (kSkipLogin)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'وضع التجربة: تسجيل الدخول متخطّى والبيانات محلية مؤقتة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ),
      ],
    ),
  );
}
