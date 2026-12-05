تطبيق الحجز المستقل (Flutter / Dart) - جاهز للبناء على GitHub Actions

طريقة الرفع والبناء:
1) ارفع محتويات هذا الملف المضغوط إلى Repository جديد على GitHub (تأكد من وجود .github/workflows/build-apk.yml و pubspec.yaml و lib/main.dart).
2) ادخل على تبويب Actions ثم اختر "Build Flutter APK" واضغط "Run workflow".
3) بعد انتهاء البناء، حمّل ملف booking-app-apk من Artifacts واستخرج app-release.apk وثبّته على هاتفك.

ملاحظات الربط:
- التطبيق متصل مباشرة بـ api.php في موقعك لنفس قاعدة البيانات دون فتح صفحات الموقع الخارجية.
- إذا نقلت الموقع لاستضافة جديدة، عدّل قيمة kApi في أعلى ملف lib/main.dart فقط.
