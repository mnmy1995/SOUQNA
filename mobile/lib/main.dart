import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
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
    home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: const Text('سوقنا | SOUQNA')),
      body: const Center(child: Padding(padding: EdgeInsets.all(24),
        child: Text('أضف SUPABASE_URL و SUPABASE_ANON_KEY إلى إعدادات البناء لتشغيل التطبيق.'))),
    )),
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
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Colors.black),
    ),
    home: supabase.auth.currentSession == null ? const PhoneLoginScreen() : const MainShell(),
  );
}

void snack(BuildContext context, String message) =>
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});
  @override State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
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
      if (mounted) snack(context, 'تم إرسال رمز التحقق إذا كان الرقم صالحاً');
    } catch (e) { if (mounted) snack(context, 'تعذر إرسال الرمز: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> verify() async {
    setState(() => busy = true);
    try {
      await supabase.auth.verifyOTP(phone: phone.text.trim(), token: otp.text.trim(), type: OtpType.sms);
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainShell()));
    } catch (e) { if (mounted) snack(context, 'رمز غير صحيح أو منتهي: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.storefront, size: 76, color: green),
        const SizedBox(height: 12),
        const Text('سوقنا', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
        const Text('بيع واشتري بالقرب منك'),
        const SizedBox(height: 28),
        TextField(controller: phone, keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'رقم الهاتف مع مفتاح الدولة', border: OutlineInputBorder())),
        if (sent) ...[
          const SizedBox(height: 12),
          TextField(controller: otp, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'رمز التحقق OTP', border: OutlineInputBorder())),
        ],
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(
          onPressed: busy ? null : (sent ? verify : sendCode),
          child: Text(busy ? 'يرجى الانتظار...' : (sent ? 'تحقق ودخول' : 'إرسال رمز التحقق')))),
      ]),
    ))),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override State<MainShell> createState() => _MainShellState();
}
class _MainShellState extends State<MainShell> {
  int index = 0;
  final pages = const [HomeScreen(), CategoriesScreen(), FavoritesScreen(), ChatsScreen(), ProfileScreen()];
  @override Widget build(BuildContext context) => Scaffold(
    body: pages[index],
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateAdScreen())),
      icon: const Icon(Icons.add), label: const Text('أضف إعلاناً')),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (v) => setState(() => index = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'الرئيسية'),
        NavigationDestination(icon: Icon(Icons.grid_view), label: 'الأقسام'),
        NavigationDestination(icon: Icon(Icons.favorite_border), label: 'المفضلة'),
        NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'المحادثات'),
        NavigationDestination(icon: Icon(Icons.person_outline), label: 'حسابي'),
      ],
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override State<HomeScreen> createState() => _HomeScreenState();
}
class _HomeScreenState extends State<HomeScreen> {
  final search = TextEditingController();
  Future<List<Map<String,dynamic>>> load() async {
    var q = supabase.from('ads').select('id,title,description,price,currency,governorate_id,created_at,category_id')
      .eq('status','active').order('created_at', ascending:false).limit(80);
    final rows = await q;
    final term = search.text.trim();
    if (term.isEmpty) return List<Map<String,dynamic>>.from(rows);
    return List<Map<String,dynamic>>.from(rows).where((r) =>
      ('${r['title']} ${r['description']}').toLowerCase().contains(term.toLowerCase())).toList();
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('سوقنا | SOUQNA'), actions: [
      IconButton(icon: const Icon(Icons.refresh), onPressed: () => setState(() {}))
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(controller: search,
        onSubmitted: (_) => setState(() {}),
        decoration: InputDecoration(hintText: 'ابحث عن منتج أو سيارة أو عقار...',
          prefixIcon: const Icon(Icons.search), filled: true, fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)))),
      Expanded(child: FutureBuilder<List<Map<String,dynamic>>>(
        future: load(), builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text('تعذر تحميل الإعلانات: ${snap.error}'));
          final ads = snap.data ?? [];
          if (ads.isEmpty) return const Center(child: Text('لا توجد إعلانات حالياً'));
          return RefreshIndicator(onRefresh: () async => setState(() {}),
            child: ListView.builder(itemCount: ads.length, itemBuilder: (_, i) => AdCard(ad: ads[i])));
        })),
    ]),
  );
}

class AdCard extends StatelessWidget {
  final Map<String,dynamic> ad;
  const AdCard({super.key, required this.ad});
  @override Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: ListTile(
      leading: const CircleAvatar(backgroundColor: Color(0xFFE0F2EF), child: Icon(Icons.sell, color: green)),
      title: Text('${ad['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(ad['price'] == null ? 'السعر عند التواصل' : '${NumberFormat('#,##0.##').format(ad['price'])} ${ad['currency'] ?? 'IQD'}'),
      trailing: const Icon(Icons.chevron_left),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdDetailsScreen(ad: ad))),
    ),
  );
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الأقسام')),
    body: FutureBuilder<List<Map<String,dynamic>>>(
      future: supabase.from('categories').select('id,name_ar').eq('is_active', true).order('sort_order'),
      builder: (context,s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final rows = s.data!;
        return ListView(children: rows.map((c) => ListTile(
          leading: const Icon(Icons.category, color: green), title: Text('${c['name_ar']}'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryAdsScreen(category: c))),
        )).toList());
      }),
  );
}
class CategoryAdsScreen extends StatelessWidget {
  final Map<String,dynamic> category;
  const CategoryAdsScreen({super.key, required this.category});
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${category['name_ar']}')),
    body: FutureBuilder<List<Map<String,dynamic>>>(
      future: supabase.from('ads').select().eq('category_id',category['id']).eq('status','active').order('created_at',ascending:false),
      builder: (context,s) => s.hasData
        ? ListView(children: s.data!.map((a)=>AdCard(ad:a)).toList())
        : const Center(child:CircularProgressIndicator())),
  );
}

class AdDetailsScreen extends StatelessWidget {
  final Map<String,dynamic> ad;
  const AdDetailsScreen({super.key, required this.ad});
  Future<void> startChat(BuildContext context) async {
    final uid = supabase.auth.currentUser!.id;
    if (ad['seller_id'] == uid) { snack(context,'هذا إعلانك'); return; }
    try {
      final result = await supabase.rpc('get_or_create_conversation', params: {
        'p_ad_id': ad['id'], 'p_seller_id': ad['seller_id']
      });
      if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(conversationId: result.toString())));
    } catch(e) { if(context.mounted) snack(context,'تعذر بدء المحادثة: $e'); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تفاصيل الإعلان')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Container(height:190, decoration: BoxDecoration(color: Colors.teal.shade50,borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.image_outlined,size:64,color:green)),
      const SizedBox(height:16),
      Text('${ad['title']}',style: const TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      Text(ad['price']==null?'السعر عند التواصل':'${ad['price']} ${ad['currency']??'IQD'}',
        style: const TextStyle(fontSize:20,color:green,fontWeight:FontWeight.bold)),
      const Divider(height:28),
      const Text('الوصف',style:TextStyle(fontWeight:FontWeight.bold)),
      Text('${ad['description']??''}'),
      const SizedBox(height:20),
      FilledButton.icon(onPressed:()=>startChat(context),icon:const Icon(Icons.chat),label:const Text('مراسلة البائع')),
      OutlinedButton.icon(onPressed:() async {
        try {
          await supabase.from('favorites').upsert({'user_id':supabase.auth.currentUser!.id,'ad_id':ad['id']});
          if(context.mounted) snack(context,'أضيف الإعلان للمفضلة');
        } catch(e) { if(context.mounted) snack(context,'تعذر الحفظ: $e'); }
      },icon:const Icon(Icons.favorite_border),label:const Text('إضافة للمفضلة')),
    ]),
  );
}

class CreateAdScreen extends StatefulWidget {
  const CreateAdScreen({super.key});
  @override State<CreateAdScreen> createState()=>_CreateAdScreenState();
}
class _CreateAdScreenState extends State<CreateAdScreen> {
  final title=TextEditingController(), desc=TextEditingController(), price=TextEditingController();
  int? categoryId; bool negotiable=false, busy=false;
  String condition='unspecified';
  Future<void> save() async {
    if(title.text.trim().length<5 || desc.text.trim().length<10 || categoryId==null) {
      snack(context,'أكمل العنوان والوصف واختر القسم'); return;
    }
    setState(()=>busy=true);
    try {
      await supabase.from('ads').insert({
        'seller_id':supabase.auth.currentUser!.id,
        'category_id':categoryId,
        'title':title.text.trim(),
        'description':desc.text.trim(),
        'price':price.text.trim().isEmpty?null:double.tryParse(price.text.trim()),
        'currency':'IQD','negotiable':negotiable,'condition':condition,'status':'pending'
      });
      if(mounted){snack(context,'تم إرسال إعلانك للمراجعة');Navigator.pop(context);}
    } catch(e){if(mounted)snack(context,'تعذر نشر الإعلان: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('إضافة إعلان')),
    body:FutureBuilder<List<Map<String,dynamic>>>(
      future:supabase.from('categories').select('id,name_ar').eq('is_active',true).order('sort_order'),
      builder:(context,s){
        if(!s.hasData)return const Center(child:CircularProgressIndicator());
        final cats=s.data!;
        return ListView(padding:const EdgeInsets.all(16),children:[
          TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان الإعلان',border:OutlineInputBorder())),
          const SizedBox(height:12),
          DropdownButtonFormField<int>(value:categoryId,decoration:const InputDecoration(labelText:'القسم',border:OutlineInputBorder()),
            items:cats.map((c)=>DropdownMenuItem<int>(value:c['id'] as int,child:Text('${c['name_ar']}'))).toList(),
            onChanged:(v)=>setState(()=>categoryId=v)),
          const SizedBox(height:12),
          TextField(controller:desc,maxLines:5,decoration:const InputDecoration(labelText:'الوصف',border:OutlineInputBorder())),
          const SizedBox(height:12),
          TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'السعر بالدينار العراقي (اختياري)',border:OutlineInputBorder())),
          SwitchListTile(value:negotiable,onChanged:(v)=>setState(()=>negotiable=v),title:const Text('السعر قابل للتفاوض')),
          DropdownButtonFormField<String>(value:condition,decoration:const InputDecoration(labelText:'حالة المنتج'),
            items:const [DropdownMenuItem(value:'new',child:Text('جديد')),DropdownMenuItem(value:'used',child:Text('مستعمل')),DropdownMenuItem(value:'unspecified',child:Text('غير محدد'))],
            onChanged:(v)=>setState(()=>condition=v??'unspecified')),
          const SizedBox(height:20),
          FilledButton(onPressed:busy?null:save,child:Text(busy?'جارٍ الإرسال...':'إرسال للمراجعة')),
          const SizedBox(height:8),
          const Text('سيظهر الإعلان بعد موافقة الإدارة. إضافة الصور والموقع ستُستكمل ضمن مرحلة الوسائط والمناطق.',style:TextStyle(color:Colors.black54)),
        ]);
      }),
  );
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('المفضلة')),
    body:FutureBuilder<List<Map<String,dynamic>>>(
      future:supabase.from('favorites').select('ad_id, ads(*)').eq('user_id',supabase.auth.currentUser!.id),
      builder:(context,s){
        if(!s.hasData)return const Center(child:CircularProgressIndicator());
        final rows=s.data!;
        return ListView(children:rows.where((r)=>r['ads']!=null).map((r)=>AdCard(ad:Map<String,dynamic>.from(r['ads']))).toList());
      }),
  );
}

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});
  @override Widget build(BuildContext context){
    final uid=supabase.auth.currentUser!.id;
    return Scaffold(appBar:AppBar(title:const Text('المحادثات')),
      body:FutureBuilder<List<Map<String,dynamic>>>(
        future:supabase.from('conversations').select().or('buyer_id.eq.$uid,seller_id.eq.$uid').order('created_at',ascending:false),
        builder:(context,s){
          if(!s.hasData)return const Center(child:CircularProgressIndicator());
          return ListView(children:s.data!.map((c)=>ListTile(
            leading:const CircleAvatar(child:Icon(Icons.person)),
            title:Text('محادثة بخصوص إعلان'),
            subtitle:Text('رقم المحادثة: ${c['id'].toString().substring(0,8)}'),
            onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ChatRoomScreen(conversationId:'${c['id']}'))),
          )).toList());
        }),
    );
  }
}

class ChatRoomScreen extends StatefulWidget {
  final String conversationId;
  const ChatRoomScreen({super.key,required this.conversationId});
  @override State<ChatRoomScreen> createState()=>_ChatRoomScreenState();
}
class _ChatRoomScreenState extends State<ChatRoomScreen>{
  final text=TextEditingController();
  Future<void> send() async {
    final value=text.text.trim(); if(value.isEmpty)return;
    try{
      await supabase.from('messages').insert({'conversation_id':widget.conversationId,'sender_id':supabase.auth.currentUser!.id,'body':value});
      text.clear(); setState((){});
    }catch(e){if(mounted)snack(context,'تعذر إرسال الرسالة: $e');}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('المحادثة')),
    body:Column(children:[
      Expanded(child:StreamBuilder<List<Map<String,dynamic>>>(
        stream:supabase.from('messages').stream(primaryKey:['id']).eq('conversation_id',widget.conversationId).order('sent_at'),
        builder:(context,s){
          if(!s.hasData)return const Center(child:CircularProgressIndicator());
          final uid=supabase.auth.currentUser!.id;
          return ListView(padding:const EdgeInsets.all(12),children:s.data!.map((m){
            final mine=m['sender_id']==uid;
            return Align(alignment:mine?Alignment.centerLeft:Alignment.centerRight,
              child:Container(margin:const EdgeInsets.symmetric(vertical:4),padding:const EdgeInsets.all(12),
                decoration:BoxDecoration(color:mine?Colors.teal.shade100:Colors.white,borderRadius:BorderRadius.circular(12)),
                child:Text('${m['body']}')));
          }).toList());
        })),
      SafeArea(child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[
        Expanded(child:TextField(controller:text,decoration:const InputDecoration(hintText:'اكتب رسالة...',border:OutlineInputBorder()))),
        IconButton(onPressed:send,icon:const Icon(Icons.send,color:green))
      ]))),
    ]),
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override Widget build(BuildContext context){
    final user=supabase.auth.currentUser;
    return Scaffold(appBar:AppBar(title:const Text('حسابي')),
      body:ListView(children:[
        ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(user?.phone??'حساب سوقنا'),subtitle:const Text('عضو في سوقنا')),
        const Divider(),
        ListTile(leading:const Icon(Icons.list_alt),title:const Text('إعلاناتي'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const MyAdsScreen()))),
        ListTile(leading:const Icon(Icons.logout),title:const Text('تسجيل الخروج'),onTap:()async{await supabase.auth.signOut();if(context.mounted)Navigator.pushAndRemoveUntil(context,MaterialPageRoute(builder:(_)=>const PhoneLoginScreen()),(_)=>false);}),
      ]),
    );
  }
}
class MyAdsScreen extends StatelessWidget {
  const MyAdsScreen({super.key});
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('إعلاناتي')),
    body:FutureBuilder<List<Map<String,dynamic>>>(
      future:supabase.from('ads').select().eq('seller_id',supabase.auth.currentUser!.id).order('created_at',ascending:false),
      builder:(context,s){
        if(!s.hasData)return const Center(child:CircularProgressIndicator());
        return ListView(children:s.data!.map((a)=>ListTile(
          title:Text('${a['title']}'),
          subtitle:Text('الحالة: ${a['status']}'),
          trailing:Text('${a['price']??'—'}'),
        )).toList());
      }),
  );
}
