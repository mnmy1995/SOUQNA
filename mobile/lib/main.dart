import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;
const green = Color(0xFF087E72);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
      ),
    ),
    // السماح للزائر بتصفح التطبيق دون تسجيل دخول.
    home: const MainShell(),
  );
}

void snack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );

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
                MaterialPageRoute(
                  builder: (_) => const PhoneLoginScreen(),
                ),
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

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int index = 0;

  Widget get currentPage {
    // الرئيسية والأقسام متاحة للجميع.
    // المفضلة والمحادثات تحتاجان إلى حساب مسجل.
    if ((index == 2 || index == 3) &&
        supabase.auth.currentUser == null) {
      return const LoginRequiredScreen();
    }

    switch (index) {
      case 0:
        return const HomeScreen();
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
      onPressed: () {
        if (supabase.auth.currentUser == null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const PhoneLoginScreen(),
            ),
          );
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const CreateAdScreen(),
          ),
        );
      },
      icon: const Icon(Icons.add),
      label: const Text('أضف إعلاناً'),
    ),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (v) => setState(() => index = v),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          label: 'الرئيسية',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view),
          label: 'الأقسام',
        ),
        NavigationDestination(
          icon: Icon(Icons.favorite_border),
          label: 'المفضلة',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          label: 'المحادثات',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'حسابي',
        ),
      ],
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

IconData categoryIcon(String? name) {
  final n = (name ?? '').toLowerCase();

  if (n.contains('سيار') || n.contains('مركب')) {
    return Icons.directions_car_filled_outlined;
  }
  if (n.contains('عقار') || n.contains('منزل') || n.contains('بيوت')) {
    return Icons.home_work_outlined;
  }
  if (n.contains('موبايل') ||
      n.contains('هاتف') ||
      n.contains('الكترون')) {
    return Icons.devices_other;
  }
  if (n.contains('أثاث') || n.contains('اثاث') || n.contains('منزل')) {
    return Icons.chair_outlined;
  }
  if (n.contains('ملابس') || n.contains('أزياء') || n.contains('ازياء')) {
    return Icons.checkroom_outlined;
  }
  if (n.contains('وظائف') || n.contains('عمل')) {
    return Icons.work_outline;
  }
  if (n.contains('حيوان') || n.contains('طيور')) {
    return Icons.pets_outlined;
  }
  if (n.contains('رياض')) return Icons.sports_soccer_outlined;
  if (n.contains('خدم')) return Icons.handyman_outlined;

  return Icons.category_outlined;
}

class _HomeScreenState extends State<HomeScreen> {
  final search = TextEditingController();

  Future<List<Map<String, dynamic>>> load() async {
    var q = supabase
        .from('ads')
        .select(
          'id,title,description,price,currency,governorate_id,created_at,category_id',
        )
        .eq('status', 'active')
        .order('created_at', ascending: false)
        .limit(80);

    final rows = await q;
    final term = search.text.trim();

    if (term.isEmpty) {
      return List<Map<String, dynamic>>.from(rows);
    }

    return List<Map<String, dynamic>>.from(rows)
        .where(
          (r) =>
              ('${r['title']} ${r['description']}')
                  .toLowerCase()
                  .contains(term.toLowerCase()),
        )
        .toList();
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
          onPressed: () => setState(() {}),
        ),
        IconButton(
          tooltip: 'الإشعارات',
          icon: const Icon(Icons.notifications_none),
          onPressed: () => snack(context, 'لا توجد إشعارات جديدة'),
        ),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: load(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snap.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('تعذر تحميل الإعلانات: ${snap.error}'),
                  ),
                );
              }

              final ads = snap.data ?? [];

              return RefreshIndicator(
                onRefresh: () async => setState(() {}),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 90),
                  children: [
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: green,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Column(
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
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextField(
                        controller: search,
                        onSubmitted: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'ابحث عن منتج أو سيارة أو عقار...',
                          prefixIcon: const Icon(Icons.search, color: green),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: () => setState(() {}),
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
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'تسوّق حسب القسم',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              final shell = context
                                  .findAncestorStateOfType<_MainShellState>();
                              shell?.setState(() => shell.index = 1);
                            },
                            child: const Text('كل الأقسام'),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 112,
                      child: FutureBuilder<List<Map<String, dynamic>>>(
                        future: supabase
                            .from('categories')
                            .select('id,name_ar')
                            .eq('is_active', true)
                            .order('sort_order')
                            .limit(10),
                        builder: (context, cs) {
                          if (!cs.hasData) {
                            return const Center(
                              child: SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            );
                          }

                          final categoryWidgets = cs.data!.map<Widget>((c) {
                            return SizedBox(
                              width: 88,
                              child: InkWell(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        CategoryAdsScreen(category: c),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE3F3F0),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Icon(
                                        categoryIcon('${c['name_ar']}'),
                                        color: green,
                                        size: 29,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Text(
                                      '${c['name_ar']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList();

                          return ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            children: categoryWidgets,
                          );
                        },
                      ),
                    ),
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
                      const Padding(
                        padding: EdgeInsets.all(36),
                        child: Column(
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
             
