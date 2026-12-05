تطبيق الحجز Native (Flutter / Dart) – بيتبني على GitHub من غير Android Studio

الخطوات:
1) اعمل Repository جديد على github.com وارفع كل محتويات الفولدر ده (مهم فولدر .github و lib و pubspec.yaml).
2) Actions > "Build Flutter APK" > Run workflow، واستنى 5-10 دقايق.
3) نزّل booking-app-apk من Artifacts، وجواه app-release.apk، وثبّته على موبايلك.

الربط بالبيانات:
- التطبيق بيكلم api.php (نفس اللي اتحط على موقعك) ومن خلاله بيوصل لقاعدة البيانات.
- رابط الـ API في أول ملف lib/main.dart (المتغير kApi). بعد ما تنقل الاستضافة، غيّر الرابط ده بس وابنِ تاني.
- لازم الاستضافة الجديدة ترد بـ JSON لطلبات التطبيق (من غير صفحة تحقق للزوار الآليين).
