import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

// رابط الـ API المتصل مباشرة بنفس قاعدة بيانات الموقع
const String kApiUrl = 'https://khdmatk.wuaze.com/api.php';

class ApiClient {
  static Future<Map<String, dynamic>> call(
    String action, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(kApiUrl).replace(
      queryParameters: <String, String>{
        'a': action,
        ...?query,
      },
    );

    late final http.Response response;
    try {
      final request = body == null
          ? http.get(uri)
          : http.post(
              uri,
              headers: const <String, String>{
                'Content-Type': 'application/json; charset=utf-8',
              },
              body: jsonEncode(body),
            );
      response = await request.timeout(const Duration(seconds: 15));
    } catch (_) {
      throw 'تعذر الاتصال بالإنترنت، تأكد من اتصالك وحاول مرة أخرى.';
    }

    late final Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      if (raw is! Map<String, dynamic>) {
        throw 'استجابة غير متوقعة من الخادم.';
      }
      decoded = raw;
    } catch (_) {
      throw 'تعذر قراءة بيانات الخادم، جرّب بعد قليل.';
    }

    if (response.statusCode >= 400) {
      throw (decoded['error'] ?? 'حدثت مشكلة أثناء تنفيذ الطلب').toString();
    }
    return decoded;
  }
}

class LocalCache {
  static late SharedPreferences _prefs;
  static List<Map<String, dynamic>> bookings = <Map<String, dynamic>>[];
  static List<Map<String, dynamic>> categories = <Map<String, dynamic>>[];
  static List<Map<String, dynamic>> specialties = <Map<String, dynamic>>[];
  static List<Map<String, dynamic>> governorates = <Map<String, dynamic>>[];
  static List<Map<String, dynamic>> cities = <Map<String, dynamic>>[];
  static List<Map<String, dynamic>> providers = <Map<String, dynamic>>[];
  static Map<String, dynamic> site = <String, dynamic>{};
  static String savedName = '';
  static String savedPhone = '';

  static List<Map<String, dynamic>> _toMapList(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return <Map<String, dynamic>>[];
    final list = jsonDecode(jsonStr) as List<dynamic>;
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    bookings = _toMapList(_prefs.getString('app_bookings'));
    categories = _toMapList(_prefs.getString('app_cats'));
    specialties = _toMapList(_prefs.getString('app_specs'));
    governorates = _toMapList(_prefs.getString('app_govs'));
    cities = _toMapList(_prefs.getString('app_cities'));
    providers = _toMapList(_prefs.getString('app_providers'));
    final siteRaw = _prefs.getString('app_site');
    if (siteRaw != null && siteRaw.isNotEmpty) {
      final decodedSite = jsonDecode(siteRaw);
      if (decodedSite is Map) {
        site = Map<String, dynamic>.from(decodedSite);
      }
    }
    savedName = _prefs.getString('app_client_name') ?? '';
    savedPhone = _prefs.getString('app_client_phone') ?? '';
  }

  static Future<void> saveBooking(Map<String, dynamic> booking) async {
    final code = (booking['code'] ?? '').toString();
    if (code.isEmpty) return;
    final idx = bookings.indexWhere((item) => item['code'] == code);
    if (idx < 0) {
      bookings.add(booking);
    } else {
      bookings[idx] = booking;
    }
    await _prefs.setString('app_bookings', jsonEncode(bookings));
  }

  static Future<void> saveMeta({
    required List<Map<String, dynamic>> cats,
    required List<Map<String, dynamic>> specs,
    required List<Map<String, dynamic>> govs,
    required List<Map<String, dynamic>> cityList,
    required Map<String, dynamic> siteConfig,
  }) async {
    categories = cats;
    specialties = specs;
    governorates = govs;
    cities = cityList;
    site = siteConfig;
    await _prefs.setString('app_cats', jsonEncode(cats));
    await _prefs.setString('app_specs', jsonEncode(specs));
    await _prefs.setString('app_govs', jsonEncode(govs));
    await _prefs.setString('app_cities', jsonEncode(cityList));
    await _prefs.setString('app_site', jsonEncode(siteConfig));
  }

  static Future<void> saveProviders(List<Map<String, dynamic>> list) async {
    providers = list;
    await _prefs.setString('app_providers', jsonEncode(list));
  }

  static Future<void> saveClientInfo(String name, String phone) async {
    savedName = name;
    savedPhone = phone;
    await _prefs.setString('app_client_name', name);
    await _prefs.setString('app_client_phone', phone);
  }
}

class Formatters {
  static const List<String> weekDays = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static String format12h(String time24) {
    final parts = time24.split(':');
    if (parts.length < 2) return time24;
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts[1].padLeft(2, '0');
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final period = hour < 12 ? 'صباحًا' : 'مساءً';
    return '$h12:$minute $period';
  }

  static String formatPrice(num value) {
    if (value == 0) return 'مجانًا';
    final clean = value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(2);
    return '$clean جنيه';
  }

  static String formatIsoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static String formatDayLabel(String isoDate) {
    final parsed = DateTime.tryParse(isoDate);
    if (parsed == null) return isoDate;
    final dayName = weekDays[(parsed.weekday - 1).clamp(0, 6)];
    return '$dayName ${parsed.day}/${parsed.month}';
  }

  static bool isUpcoming(Map<String, dynamic> b) {
    if ((b['status'] ?? '') != 'booked') return false;
    final dateStr = (b['date'] ?? '').toString();
    final timeStr = (b['time'] ?? '').toString();
    final dur = (b['dur'] as num?)?.toInt() ?? 20;
    final dt = DateTime.tryParse('$dateStr $timeStr:00');
    if (dt == null) return false;
    return dt.add(Duration(minutes: dur)).isAfter(DateTime.now());
  }

  static String monogram(String name) {
    final cleaned = name.replaceFirst(RegExp(r'^(د\.|أ\.|م\.)\s*'), '').trim();
    if (cleaned.isEmpty) return 'خ';
    return String.fromCharCode(cleaned.runes.first);
  }

  static String statusText(String status) {
    switch (status) {
      case 'booked':
        return 'مؤكد';
      case 'done':
        return 'مكتمل';
      case 'cancelled':
        return 'ملغي';
      default:
        return status;
    }
  }

  static String buildWhatsAppUrl(String phone, {String text = ''}) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final intl = digits.startsWith('0') && digits.length == 11 ? '2$digits' : digits;
    if (text.isEmpty) return 'https://wa.me/$intl';
    return 'https://wa.me/$intl?text=${Uri.encodeComponent(text)}';
  }
}

void showToast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<void> openLink(BuildContext context, String rawUrl) async {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) {
    showToast(context, 'الرابط غير صالح');
    return;
  }
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    showToast(context, 'تعذر فتح التطبيق الخارجي');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalCache.init();
  runApp(const KhdmatkApp());
}

class KhdmatkApp extends StatelessWidget {
  const KhdmatkApp({super.key});

  @override
  Widget build(BuildContext context) {
    // ألوان مستوحاة من هوية الموقع (#2563EB و #7657D5) مع طابع تطبيق أصلي
    const Color primaryBlue = Color(0xFF2563EB);
    const Color accentViolet = Color(0xFF7657D5);
    final siteTitle = (LocalCache.site['site_name'] ?? 'خدماتك').toString().trim();

    return MaterialApp(
      title: siteTitle.isEmpty ? 'خدماتك' : siteTitle,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          secondary: accentViolet,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF3F6FC),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE2E8F4)),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          secondary: accentViolet,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1220),
        cardTheme: CardThemeData(
          elevation: 0,
          color: const Color(0xFF121C30),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF243452)),
          ),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const MainScaffold(),
    );
  }
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const ExploreScreen(),
      const MyBookingsScreen(),
      const MoreScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'استكشف',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'حجوزاتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  List<Map<String, dynamic>> _cats = List.of(LocalCache.categories);
  List<Map<String, dynamic>> _specs = List.of(LocalCache.specialties);
  List<Map<String, dynamic>> _govs = List.of(LocalCache.governorates);
  List<Map<String, dynamic>> _cities = List.of(LocalCache.cities);
  List<Map<String, dynamic>> _providers = List.of(LocalCache.providers);
  Map<String, dynamic> _site = Map.of(LocalCache.site);

  int _selectedCat = 0;
  int _selectedSpec = 0;
  int _selectedGov = 0;
  int _selectedCity = 0;
  String _searchQuery = '';
  bool _loading = LocalCache.providers.isEmpty;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    if (_providers.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final meta = await ApiClient.call('meta');
      final cats = _castMaps(meta['cats']);
      final specs = _castMaps(meta['specs']);
      final govs = _castMaps(meta['govs']);
      final cityList = _castMaps(meta['cities']);
      final siteConfig = meta['site'] is Map
          ? Map<String, dynamic>.from(meta['site'] as Map)
          : _site;

      await LocalCache.saveMeta(
        cats: cats,
        specs: specs,
        govs: govs,
        cityList: cityList,
        siteConfig: siteConfig,
      );

      if (mounted) {
        setState(() {
          _cats = cats;
          _specs = specs;
          _govs = govs;
          _cities = cityList;
          _site = siteConfig;
        });
      }
      await _fetchProviders(cacheDefault: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_providers.isEmpty) _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> _castMaps(dynamic raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  bool get _hasActiveFilters =>
      _selectedCat == 0 &&
      _selectedSpec == 0 &&
      _selectedGov == 0 &&
      _selectedCity == 0 &&
      _searchQuery.isEmpty;

  Future<void> _fetchProviders({bool cacheDefault = false}) async {
    if (mounted && _providers.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final query = <String, String>{
        'sort': 'rate',
        'limit': '50',
        if (_selectedCat > 0) 'cat': '$_selectedCat',
        if (_selectedSpec > 0) 'spec': '$_selectedSpec',
        if (_selectedGov > 0) 'gov': '$_selectedGov',
        if (_selectedCity > 0) 'city': '$_selectedCity',
        if (_searchQuery.isNotEmpty) 'q': _searchQuery,
      };

      final res = await ApiClient.call('providers', query: query);
      final list = _castMaps(res['items']);
      if (cacheDefault && _hasActiveFilters) {
        await LocalCache.saveProviders(list);
      }
      if (mounted) {
        setState(() {
          _providers = list;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_providers.isEmpty) _error = e.toString();
          _loading = false;
        });
        if (_providers.isNotEmpty) {
          showToast(context, 'تعذر التحديث الآن، يتم عرض البيانات المحفوظة.');
        }
      }
    }
  }

  void _openFilterSheet() {
    int tempGov = _selectedGov;
    int tempCity = _selectedCity;
    int tempSpec = _selectedSpec;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filteredCities = tempGov == 0
                ? _cities
                : _cities.where((c) => c['gid'] == tempGov).toList();
            final filteredSpecs = _selectedCat == 0
                ? _specs
                : _specs.where((s) => s['cid'] == _selectedCat).toList();

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'تصفية النتائج',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  if (filteredSpecs.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                      value: filteredSpecs.any((s) => s['id'] == tempSpec) ? tempSpec : 0,
                      decoration: const InputDecoration(
                        labelText: 'التخصص',
                        border: OutlineInputBorder(),
                      ),
                      items: <DropdownMenuItem<int>>[
                        const DropdownMenuItem<int>(value: 0, child: Text('كل التخصصات')),
                        ...filteredSpecs.map(
                          (s) => DropdownMenuItem<int>(
                            value: s['id'] as int,
                            child: Text('${s['name']}'),
                          ),
                        ),
                      ],
                      onChanged: (v) => setModalState(() => tempSpec = v ?? 0),
                    ),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<int>(
                    value: _govs.any((g) => g['id'] == tempGov) ? tempGov : 0,
                    decoration: const InputDecoration(
                      labelText: 'المحافظة',
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<int>>[
                      const DropdownMenuItem<int>(value: 0, child: Text('كل المحافظات')),
                      ..._govs.map(
                        (g) => DropdownMenuItem<int>(
                          value: g['id'] as int,
                          child: Text('${g['name']}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() {
                      tempGov = v ?? 0;
                      tempCity = 0;
                    }),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: filteredCities.any((c) => c['id'] == tempCity) ? tempCity : 0,
                    decoration: const InputDecoration(
                      labelText: 'المدينة',
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<int>>[
                      const DropdownMenuItem<int>(value: 0, child: Text('كل المدن')),
                      ...filteredCities.map(
                        (c) => DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${c['name']}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => tempCity = v ?? 0),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _selectedGov = 0;
                              _selectedCity = 0;
                              _selectedSpec = 0;
                            });
                            Navigator.pop(ctx);
                            _fetchProviders();
                          },
                          child: const Text('إعادة ضبط'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            setState(() {
                              _selectedGov = tempGov;
                              _selectedCity = tempCity;
                              _selectedSpec = tempSpec;
                            });
                            Navigator.pop(ctx);
                            _fetchProviders();
                          },
                          child: const Text('تطبيق الفلتر'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final brandName = (_site['site_name'] ?? 'خدماتك').toString().trim();
    final hasExtraFilter = _selectedGov > 0 || _selectedCity > 0 || _selectedSpec > 0;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.secondary,
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.calendar_month, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Text(
              brandName.isEmpty ? 'خدماتك' : brandName,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'تصفية',
            onPressed: _openFilterSheet,
            icon: Badge(
              isLabelVisible: hasExtraFilter,
              child: const Icon(Icons.tune),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'ابحث باسم مقدم الخدمة أو التخصص...',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) {
                _searchQuery = val.trim();
                _debounce?.cancel();
                _debounce = Timer(
                  const Duration(milliseconds: 350),
                  () => _fetchProviders(cacheDefault: true),
                );
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: <Widget>[
                _CategoryChip(
                  label: 'الكل',
                  selected: _selectedCat == 0,
                  onTap: () {
                    setState(() {
                      _selectedCat = 0;
                      _selectedSpec = 0;
                    });
                    _fetchProviders(cacheDefault: true);
                  },
                ),
                ..._cats.map(
                  (c) => _CategoryChip(
                    label: '${c['icon'] ?? ''} ${c['name'] ?? ''}'.trim(),
                    selected: _selectedCat == c['id'],
                    onTap: () {
                      setState(() {
                        _selectedCat = c['id'] as int;
                        _selectedSpec = 0;
                      });
                      _fetchProviders(cacheDefault: true);
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _providers.isEmpty) {
      return _RetryBox(message: _error!, onRetry: _bootstrap);
    }
    if (_providers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.search_off, size: 48),
              const SizedBox(height: 10),
              const Text('لا توجد نتائج مطابقة لاختياراتك الحالية.'),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () {
                  setState(() {
                    _selectedCat = 0;
                    _selectedSpec = 0;
                    _selectedGov = 0;
                    _selectedCity = 0;
                    _searchQuery = '';
                  });
                  _fetchProviders(cacheDefault: true);
                },
                child: const Text('عرض الكل'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetchProviders(cacheDefault: true),
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: _providers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, idx) => _ProviderCard(provider: _providers[idx]),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  final Map<String, dynamic> provider;

  const _ProviderCard({required this.provider});

  @override
  Widget build(BuildContext context) {
    final name = (provider['name'] ?? '').toString();
    final spec = (provider['spec'] ?? '').toString();
    final cat = (provider['cat'] ?? '').toString();
    final sub = spec.isNotEmpty ? spec : cat;
    final gov = (provider['gov'] ?? '').toString();
    final city = (provider['city'] ?? '').toString();
    final minPrice = (provider['minp'] as num?) ?? 0;
    final reviewCount = (provider['rc'] as num?)?.toInt() ?? 0;
    final rate = provider['rate'];

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ProviderDetailScreen(providerId: provider['id'] as int),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 26,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  Formatters.monogram(name),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$sub · $gov – $city',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'يبدأ من ${Formatters.formatPrice(minPrice)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                    const SizedBox(width: 3),
                    Text(
                      reviewCount > 0 ? '$rate' : 'جديد',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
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
}

class ProviderDetailScreen extends StatefulWidget {
  final int providerId;

  const ProviderDetailScreen({required this.providerId, super.key});

  @override
  State<ProviderDetailScreen> createState() => _ProviderDetailScreenState();
}

class _ProviderDetailScreenState extends State<ProviderDetailScreen> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProvider();
  }

  Future<void> _loadProvider() async {
    setState(() {
      _data = null;
      _error = null;
    });
    try {
      final res = await ApiClient.call(
        'provider',
        query: <String, String>{'id': '${widget.providerId}'},
      );
      if (mounted) {
        setState(() => _data = res);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    }
  }

  void _startBooking(Map<String, dynamic> service) {
    final p = Map<String, dynamic>.from(_data!['p'] as Map);
    final services = (_data!['services'] as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BookingFlowScreen(
          provider: p,
          services: services,
          initialServiceId: service['id'] as int,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: _RetryBox(message: _error!, onRetry: _loadProvider),
      );
    }
    if (_data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final p = Map<String, dynamic>.from(_data!['p'] as Map);
    final services = ((_data!['services'] as List?) ?? <dynamic>[])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final reviews = ((_data!['reviews'] as List?) ?? <dynamic>[])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final name = (p['name'] ?? '').toString();
    final phone = (p['phone'] ?? '').toString().trim();
    final mapsUrl = (p['maps'] ?? '').toString().trim();
    final about = (p['about'] ?? '').toString().trim();
    final reviewCount = (p['rc'] as num?)?.toInt() ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      bottomNavigationBar: services.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: FilledButton(
                  onPressed: () => _startBooking(services.first),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('احجز موعدك الآن'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: <Widget>[
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Text(
                      Formatters.monogram(name),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    name,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${p['icon'] ?? ''} ${p['cat'] ?? ''}'
                    '${(p['spec'] ?? '').toString().isNotEmpty ? ' · ${p['spec']}' : ''}',
                  ),
                  if ((p['title'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${p['title']}',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        reviewCount > 0 ? '${p['rate']} ($reviewCount تقييم)' : 'لا توجد تقييمات بعد',
                      ),
                    ],
                  ),
                  if (phone.isNotEmpty || mapsUrl.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: <Widget>[
                        if (phone.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => openLink(
                              context,
                              Formatters.buildWhatsAppUrl(
                                phone,
                                text: 'أهلاً، أود الاستفسار بخصوص الحجز',
                              ),
                            ),
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('واتساب'),
                          ),
                        if (mapsUrl.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => openLink(context, mapsUrl),
                            icon: const Icon(Icons.location_on_outlined),
                            label: const Text('الخريطة'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              'الخدمات والأسعار',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          ...services.map(
            (s) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => _startBooking(s),
                title: Text(
                  '${s['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${(s['description'] ?? '').toString().isEmpty ? '' : '${s['description']}\n'}'
                  'المدة: ${s['duration']} دقيقة',
                ),
                trailing: Text(
                  Formatters.formatPrice((s['price'] as num?) ?? 0),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
          if (about.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 14, 4, 8),
              child: Text(
                'نبذة',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(about),
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              'العنوان ومواعيد العمل',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('${p['gov']} – ${p['city']}'),
                  if ((p['address'] ?? '').toString().isNotEmpty) Text('${p['address']}'),
                  const SizedBox(height: 6),
                  Text(
                    'المواعيد: ${Formatters.format12h('${p['start'] ?? '09:00'}')} – '
                    '${Formatters.format12h('${p['end'] ?? '21:00'}')}',
                  ),
                  if (phone.isNotEmpty) Text('الهاتف: $phone'),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              'آراء العملاء',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          if (reviews.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا توجد تقييمات حتى الآن.'),
              ),
            )
          else
            ...reviews.map(
              (r) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${r['n']}  ${'★' * ((r['r'] as int?) ?? 5)}'),
                  subtitle: Text('${r['c']}\n${r['d']}'),
                  isThreeLine: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BookingFlowScreen extends StatefulWidget {
  final Map<String, dynamic> provider;
  final List<Map<String, dynamic>> services;
  final int initialServiceId;

  const BookingFlowScreen({
    required this.provider,
    required this.services,
    required this.initialServiceId,
    super.key,
  });

  @override
  State<BookingFlowScreen> createState() => _BookingFlowScreenState();
}

class _BookingFlowScreenState extends State<BookingFlowScreen> {
  late int _serviceId = widget.initialServiceId;
  String? _selectedDay;
  String? _selectedSlot;
  List<Map<String, dynamic>>? _slots;
  bool _submitting = false;
  String? _formError;

  late final TextEditingController _nameCtrl = TextEditingController(text: LocalCache.savedName);
  late final TextEditingController _phoneCtrl = TextEditingController(text: LocalCache.savedPhone);
  final TextEditingController _detailsCtrl = TextEditingController();

  late final List<DateTime> _upcomingDays = List<DateTime>.generate(10, (i) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + i);
  });

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    if (_selectedDay == null) return;
    setState(() {
      _slots = null;
      _selectedSlot = null;
    });

    try {
      final res = await ApiClient.call(
        'slots',
        query: <String, String>{
          'id': '${widget.provider['id']}',
          'date': _selectedDay!,
          'service': '$_serviceId',
        },
      );
      final raw = (res['slots'] as List?) ?? <dynamic>[];
      if (mounted) {
        setState(() {
          _slots = raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _slots = <Map<String, dynamic>>[]);
        showToast(context, e.toString());
      }
    }
  }

  Future<void> _submitBooking() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');

    if (name.isEmpty) {
      setState(() => _formError = 'يرجى إدخال الاسم.');
      return;
    }
    if (digits.length < 11) {
      setState(() => _formError = 'يرجى إدخال رقم موبايل صحيح من 11 رقم.');
      return;
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      final res = await ApiClient.call(
        'book',
        body: <String, dynamic>{
          'provider_id': widget.provider['id'],
          'service_id': _serviceId,
          'date': _selectedDay,
          'time': _selectedSlot,
          'name': name,
          'phone': phone,
          'details': _detailsCtrl.text.trim(),
        },
      );

      final booking = Map<String, dynamic>.from(res['booking'] as Map);
      await LocalCache.saveClientInfo(
        (booking['name'] ?? name).toString(),
        (booking['phone'] ?? phone).toString(),
      );
      await LocalCache.saveBooking(booking);

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BookingTicketScreen(
            booking: booking,
            bannerMessage: 'تم تأكيد حجزك وحفظ التذكرة على جهازك.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString();
      setState(() {
        _submitting = false;
        _formError = errMsg;
      });
      if (_selectedDay != null && (errMsg.contains('اتحجز') || errMsg.contains('متاح'))) {
        _loadSlots();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentService = widget.services.firstWhere(
      (s) => s['id'] == _serviceId,
      orElse: () => widget.services.first,
    );
    final visibleSlots = _slots?.where((s) => s['state'] != 'past').toList();
    final detailLabel = (widget.provider['dl'] ?? 'ملاحظات إضافية').toString();

    return Scaffold(
      appBar: AppBar(title: Text('حجز – ${widget.provider['name']}')),
      bottomNavigationBar: _selectedSlot == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: FilledButton(
                  onPressed: _submitting ? null : _submitBooking,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(
                    _submitting
                        ? 'جاري تأكيد الحجز...'
                        : 'تأكيد الحجز · ${Formatters.formatPrice((currentService['price'] as num?) ?? 0)}',
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Text('1. اختر الخدمة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: widget.services.map((s) {
              final price = (s['price'] as num?) ?? 0;
              return ChoiceChip(
                label: Text('${s['name']} (${Formatters.formatPrice(price)})'),
                selected: _serviceId == s['id'],
                onSelected: (_) {
                  setState(() => _serviceId = s['id'] as int);
                  if (_selectedDay != null) _loadSlots();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          const Text('2. اختر اليوم', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: _upcomingDays.map((d) {
                final iso = Formatters.formatIsoDate(d);
                final dayName = Formatters.weekDays[(d.weekday - 1).clamp(0, 6)];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text('$dayName\n${d.day}/${d.month}', textAlign: TextAlign.center),
                    selected: _selectedDay == iso,
                    onSelected: (_) {
                      setState(() => _selectedDay = iso);
                      _loadSlots();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          if (_selectedDay != null) ...[
            const SizedBox(height: 18),
            const Text('3. اختر الميعاد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            if (_slots == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visibleSlots == null || visibleSlots.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('لا توجد مواعيد متاحة في هذا اليوم، جرّب يومًا آخر.'),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: visibleSlots.map((slotItem) {
                  final timeVal = (slotItem['t'] ?? '').toString();
                  final isFree = slotItem['state'] == 'available';
                  return ChoiceChip(
                    label: Text(Formatters.format12h(timeVal)),
                    selected: _selectedSlot == timeVal,
                    onSelected: isFree ? (_) => setState(() => _selectedSlot = timeVal) : null,
                  );
                }).toList(),
              ),
          ],
          if (_selectedSlot != null) ...[
            const SizedBox(height: 18),
            const Text('4. بيانات الحجز', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 10),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'الاسم الكامل',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'رقم الموبايل',
                hintText: '01xxxxxxxxx',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _detailsCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: detailLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_formError != null) ...[
              const SizedBox(height: 10),
              Text(
                _formError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class BookingTicketScreen extends StatefulWidget {
  final Map<String, dynamic> booking;
  final String? bannerMessage;

  const BookingTicketScreen({
    required this.booking,
    this.bannerMessage,
    super.key,
  });

  @override
  State<BookingTicketScreen> createState() => _BookingTicketScreenState();
}

class _BookingTicketScreenState extends State<BookingTicketScreen> {
  late Map<String, dynamic> _b = Map.of(widget.booking);
  int _rating = 0;
  bool _sendingReview = false;
  String? _reviewError;
  final TextEditingController _commentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshTicket();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshTicket() async {
    try {
      final res = await ApiClient.call(
        'bookings',
        body: <String, dynamic>{
          'codes': <String>[(_b['code'] ?? '').toString()],
        },
      );
      final items = (res['items'] as List?) ?? <dynamic>[];
      if (items.isNotEmpty && mounted) {
        final updated = Map<String, dynamic>.from(items.first as Map);
        await LocalCache.saveBooking(updated);
        setState(() => _b = updated);
      }
    } catch (_) {}
  }

  Future<void> _cancelBooking() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد إلغاء الحجز'),
        content: const Text('سيتم إلغاء الموعد وإتاحته لغيرك، هل أنت متأكد؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إلغاء الحجز')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ApiClient.call(
        'cancel',
        body: <String, dynamic>{'code': _b['code']},
      );
      final updated = Map<String, dynamic>.from(res['booking'] as Map);
      await LocalCache.saveBooking(updated);
      if (mounted) {
        setState(() => _b = updated);
        showToast(context, 'تم إلغاء الحجز.');
      }
    } catch (e) {
      if (mounted) showToast(context, e.toString());
    }
  }

  Future<void> _submitReview() async {
    if (_rating <= 0) {
      setState(() => _reviewError = 'اختر عدد النجوم أولاً.');
      return;
    }
    if (_commentCtrl.text.trim().isEmpty) {
      setState(() => _reviewError = 'اكتب تعليقك عن التجربة.');
      return;
    }

    setState(() {
      _sendingReview = true;
      _reviewError = null;
    });

    try {
      final res = await ApiClient.call(
        'review',
        body: <String, dynamic>{
          'code': _b['code'],
          'rating': _rating,
          'comment': _commentCtrl.text.trim(),
        },
      );
      final updated = Map<String, dynamic>.from(res['booking'] as Map);
      await LocalCache.saveBooking(updated);
      if (mounted) {
        setState(() {
          _b = updated;
          _sendingReview = false;
        });
        showToast(context, 'تم إرسال تقييمك بنجاح.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sendingReview = false;
          _reviewError = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = (_b['status'] ?? 'booked').toString();
    final code = (_b['code'] ?? '').toString();
    final scanData = (_b['scan'] ?? code).toString();
    final mapsUrl = (_b['maps'] ?? '').toString().trim();
    final shareText =
        'تذكرة حجز: ${_b['provider']}\n'
        'الخدمة: ${_b['service']}\n'
        'التاريخ: ${_b['date']} – الساعة: ${Formatters.format12h('${_b['time'] ?? ''}')}\n'
        'كود الحجز: $code\n'
        'العنوان: ${_b['address']}';

    return Scaffold(
      appBar: AppBar(title: const Text('تذكرة الحجز')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (widget.bannerMessage != null)
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  widget.bannerMessage!,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Chip(label: Text(Formatters.statusText(status))),
                  const SizedBox(height: 8),
                  Text(
                    '${_b['provider']}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  Text('${_b['service']} · ${Formatters.formatPrice((_b['amount'] as num?) ?? 0)}'),
                  const SizedBox(height: 8),
                  Text('التاريخ: ${Formatters.formatDayLabel('${_b['date'] ?? ''}')}'),
                  Text('الموعد: ${Formatters.format12h('${_b['time'] ?? ''}')}'),
                  Text('العنوان: ${_b['address']}'),
                  Text('العميل: ${_b['name']} (${_b['phone']})'),
                  if (status == 'booked' && scanData.isNotEmpty) ...[
                    const Divider(height: 24),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: QrImageView(
                          data: scanData,
                          size: 190,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: SelectableText(
                        code,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Center(child: Text('اعرض رمز QR أو الكود عند الوصول')),
                  ],
                ],
              ),
            ),
          ),
          if (status == 'booked') ...[
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => openLink(
                      context,
                      'https://wa.me/?text=${Uri.encodeComponent(shareText)}',
                    ),
                    child: const Text('مشاركة واتساب'),
                  ),
                ),
                if (mapsUrl.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => openLink(context, mapsUrl),
                      child: const Text('فتح الخريطة'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _cancelBooking,
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('إلغاء الحجز'),
            ),
          ],
          if (status == 'done' && _b['reviewed'] == true)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('تم تسجيل تقييمك لهذه الزيارة شكرًا لك.'),
              ),
            ),
          if (status == 'done' && _b['reviewed'] != true)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'تقييم الزيارة',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: List<Widget>.generate(5, (i) {
                        final starValue = i + 1;
                        return IconButton(
                          onPressed: () => setState(() => _rating = starValue),
                          icon: Icon(
                            starValue <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                            color: Colors.amber,
                            size: 32,
                          ),
                        );
                      }),
                    ),
                    TextField(
                      controller: _commentCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'اكتب رأيك في الخدمة',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_reviewError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _reviewError!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _sendingReview ? null : _submitReview,
                      child: Text(_sendingReview ? 'جاري الإرسال...' : 'إرسال التقييم'),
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

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  String? _offlineNote;

  @override
  void initState() {
    super.initState();
    _syncBookings();
  }

  Future<void> _syncBookings() async {
    final codes = LocalCache.bookings
        .map((b) => (b['code'] ?? '').toString())
        .where((c) => c.isNotEmpty)
        .toList();
    if (codes.isEmpty) return;

    try {
      final res = await ApiClient.call(
        'bookings',
        body: <String, dynamic>{'codes': codes},
      );
      final items = (res['items'] as List?) ?? <dynamic>[];
      for (final item in items) {
        if (item is Map) {
          await LocalCache.saveBooking(Map<String, dynamic>.from(item));
        }
      }
      if (mounted) {
        setState(() => _offlineNote = null);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _offlineNote = 'يتم عرض الحجوزات المحفوظة محليًا.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = LocalCache.bookings;
    final upcoming = all.where(Formatters.isUpcoming).toList()
      ..sort((a, b) => '${a['date']}${a['time']}'.compareTo('${b['date']}${b['time']}'));
    final history = all.where((b) => !Formatters.isUpcoming(b)).toList()
      ..sort((a, b) => '${b['date']}${b['time']}'.compareTo('${a['date']}${a['time']}'));

    return Scaffold(
      appBar: AppBar(title: const Text('حجوزاتي')),
      body: all.isEmpty
          ? const Center(child: Text('لا توجد حجوزات مسجلة على جهازك بعد.'))
          : RefreshIndicator(
              onRefresh: _syncBookings,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: <Widget>[
                  if (_offlineNote != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _offlineNote!,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  if (upcoming.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'الحجوزات القادمة',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                    ...upcoming.map((b) => _BookingTile(booking: b, onReturn: () => setState(() {}))),
                  ],
                  if (history.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(0, 12, 0, 6),
                      child: Text(
                        'سجل الحجوزات السابقة',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                    ...history.map((b) => _BookingTile(booking: b, onReturn: () => setState(() {}))),
                  ],
                ],
              ),
            ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback onReturn;

  const _BookingTile({required this.booking, required this.onReturn});

  @override
  Widget build(BuildContext context) {
    final status = (booking['status'] ?? 'booked').toString();
    final icon = status == 'done'
        ? Icons.check_circle_outline
        : status == 'cancelled'
            ? Icons.cancel_outlined
            : Icons.confirmation_number_outlined;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(
          '${booking['provider']}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${booking['service']}\n'
          '${Formatters.formatDayLabel('${booking['date'] ?? ''}')} · '
          '${Formatters.format12h('${booking['time'] ?? ''}')}',
        ),
        isThreeLine: true,
        trailing: Text(Formatters.statusText(status)),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => BookingTicketScreen(booking: booking),
            ),
          );
          onReturn();
        },
      ),
    );
  }
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = LocalCache.site;
    final phone = (s['footer_phone'] ?? '').toString().trim();
    final email = (s['footer_email'] ?? '').toString().trim();
    final address = (s['footer_address'] ?? '').toString().trim();
    final waNum = (s['whatsapp_number'] ?? '').toString().trim();
    final waEnabled = s['whatsapp_enabled'].toString() == '1' && waNum.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: <Widget>[
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_outlined),
              title: const Text('تطبيق مستقل متصل بقاعدة البيانات'),
              subtitle: const Text('يعمل مباشرة عبر واجهة API الخاصة بالمنصة بدون تحويل لصفحات الويب'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bookmark_added_outlined),
              title: const Text('الحجوزات المحفوظة على الجهاز'),
              subtitle: Text('${LocalCache.bookings.length} تذكرة محفوظة محليًا'),
            ),
          ),
          if (address.isNotEmpty || phone.isNotEmpty || email.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'بيانات التواصل',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    if (address.isNotEmpty) Text('العنوان: $address'),
                    if (phone.isNotEmpty) Text('الهاتف: $phone'),
                    if (email.isNotEmpty) Text('البريد الإلكتروني: $email'),
                  ],
                ),
              ),
            ),
          if (waEnabled)
            Card(
              child: ListTile(
                leading: const Icon(Icons.support_agent),
                title: const Text('التواصل مع الدعم الفني'),
                subtitle: Text(waNum),
                onTap: () => openLink(
                  context,
                  Formatters.buildWhatsAppUrl(waNum, text: 'أهلاً، أحتاج مساعدة بخصوص الحجز'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RetryBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _RetryBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.cloud_off_outlined, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
