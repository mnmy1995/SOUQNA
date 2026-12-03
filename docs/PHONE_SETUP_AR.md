# تشغيل المشروع من الهاتف

## Supabase
1. افتح Supabase وأنشئ مشروعاً جديداً.
2. افتح SQL Editor ونفّذ بالترتيب:
   - `supabase/migrations/001_schema.sql`
   - `supabase/migrations/002_security_and_functions.sql`
   - `supabase/migrations/003_storage.sql`
3. من Authentication فعّل Phone provider واربط مزود SMS مدعوماً للعراق. قد يحتاج ذلك حساباً مدفوعاً لدى مزود الرسائل.
4. انسخ Project URL و anon/publishable key فقط.
5. أضف حساب المدير من SQL Editor بعد إنشاء حسابه بالتطبيق:
   `insert into public.admin_users(user_id,role) values ('UUID','super_admin');`
   استبدل UUID بمعرّف حسابك الحقيقي.

## Flutter
- تحتاج خدمة بناء سحابية تدعم Flutter أو بيئة Flutter على الهاتف.
- من مجلد `mobile`: نفّذ `flutter pub get`.
- البناء:
  `flutter build apk --release --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY`
- لا تضع service_role في الأمر أو ملفات التطبيق.

## لوحة الإدارة
- من مجلد `admin`: `npm install`
- انسخ `.env.example` إلى `.env` واملأ القيم العامة.
- `npm run dev` للتجربة، و`npm run build` للبناء.
- لوحة الإدارة الحالية تتطلب إضافة دور إداري للمستخدم؛ صلاحياتها الفعلية تظل محكومة بـ RLS.

## إعدادات قبل الإطلاق
- ضع بيانات المحافظات والأقضية والمناطق الصحيحة.
- اختبر كل سياسة RLS بحسابين عاديين وحساب مشرف.
- أكمل رفع الصور من التطبيق وتوليد الروابط الموقعة.
- أضف إشعارات FCM، البلاغات من التطبيق، وحظر المستخدم.
- أضف سياسة خصوصية وشروط استخدام ودعم للإبلاغ عن المحتوى.
- لا تنشر التطبيق قبل اختبار أمان مستقل.
