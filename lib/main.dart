import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

// ===== رابط الـ API الخاص بنفس قاعدة بيانات الموقع =====
const kApi = 'https://khdmatk.wuaze.com/api.php';

Future<Map<String, dynamic>> api(
  String a, {
  Map<String, String>? query,
  Map<String, dynamic>? body,
}) async {
  final uri = Uri.parse(kApi).replace(queryParameters: {'a': a, ...?query});
  http.Response r;
  try {
    final f = body == null
        ? http.get(uri)
        : http.post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          );
    r = await f.timeout(const Duration(seconds: 15));
  } catch (_) {
    throw 'مفيش اتصال بالإنترنت';
  }

  Map<String, dynamic> j;
  try {
    j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {
    throw 'تعذر الاتصال بالخدمة، جرّب بعد شوية';
  }

  if (r.statusCode >= 400) {
    throw (j['error'] ?? 'حصلت مشكلة').toString();
  }
  return j;
}

class Store {
  static late SharedPreferences p;
  static List<Map<String, dynamic>> books = [];
  static List<dynamic> cachedCats = [];
  static List<dynamic> cachedProviders = [];
  static Map<String, dynamic> siteInfo = {};
  static String name = '', phone = '';

  static Future<void> init() async {
    p = await SharedPreferences.getInstance();
    books = (jsonDecode(p.getString('bk') ?? '[]') as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    cachedCats = jsonDecode(p.getString('cats') ?? '[]') as List;
    cachedProviders = jsonDecode(p.getString('provs') ?? '[]') as List;
    siteInfo = Map<String, dynamic>.from(
      jsonDecode(p.getString('site') ?? '{}') as Map,
    );
    name = p.getString('name') ?? '';
    phone = p.getString('phone') ?? '';
  }

  static void save(Map<String, dynamic> b) {
    final i = books.indexWhere((x) => x['code'] == b['code']);
    if (i < 0) {
      books.add(b);
    } else {
      books[i] = b;
    }
    p.setString('bk', jsonEncode(books));
  }

  static void saveCatalog(List cats, List provs, Map<String, dynamic> site) {
    cachedCats = cats;
    cachedProviders = provs;
    siteInfo = site;
    p.setString('cats', jsonEncode(cats));
    p.setString('provs', jsonEncode(provs));
    p.setString('site', jsonEncode(site));
  }

  static void me(String n, String ph) {
    name = n;
    phone = ph;
    p.setString('name', n);
    p.setString('phone', ph);
  }
}

const dayNames = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

String t12(String t) {
  final a = t.split(':');
  final h = int.parse(a[0]);
  return '${h % 12 == 0 ? 12 : h % 12}:${a[1]} ${h < 12 ? 'صباحًا' : 'مساءً'}';
}

String money(num n) =>
    n == 0 ? 'مجانًا' : '${n == n.roundToDouble() ? n.toInt() : n} ج';

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String dayLabel(String s) {
  final d = DateTime.parse(s);
  return '${dayNames[d.weekday - 1]} ${d.day}/${d.month}';
}

bool isUp(Map b) {
  if (b['status'] != 'booked') return false;
  final dt = DateTime.parse('${b['date']} ${b['time']}:00');
  return dt.add(Duration(minutes: (b['dur'] as num).toInt())).isAfter(DateTime.now());
}

String initial(String n) {
  final s = n.replaceFirst(RegExp(r'^(د\.|أ\.|م\.)\s*'), '');
  return s.isEmpty ? '؟' : String.fromCharCode(s.runes.first);
}

String statusLabel(String s) =>
    {'booked': 'محجوز', 'done': 'تمت الزيارة', 'cancelled': 'ملغي'}[s] ?? s;

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<void> openExternal(String u) =>
    launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);

String waLink(String phone, [String text = '']) =>
    'https://wa.me/${phone.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0'), '2')}${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2F5BEA);
    final title = (Store.siteInfo['site_name'] ?? 'الحجز').toString().trim();
    return MaterialApp(
      title: title.isEmpty ? 'الحجز' : title,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
      home: const Shell(),
    );
  }
}

class ErrorView extends StatelessWidget {
  final String msg;
  final VoidCallback onRetry;
  const ErrorView(this.msg, this.onRetry, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 48),
              const SizedBox(height: 12),
              Text(msg, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: onRetry,
                child: const Text('حاول تاني'),
              ),
            ],
          ),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  Widget build(BuildContext context) {
    final tabs = [const ExploreTab(), const MyTab(), const MoreTab()];
    return Scaffold(
      body: tabs[i],
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'استكشف'),
          NavigationDestination(
            icon: Icon(Icons.confirmation_number_outlined),
            label: 'حجوزاتي',
          ),
          NavigationDestination(icon: Icon(Icons.menu), label: 'المزيد'),
        ],
      ),
    );
  }
}

class ProvTile extends StatelessWidget {
  final Map p;
  const ProvTile(this.p, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = (p['rc'] as num?) ?? 0;
    final sub = ((p['spec'] ?? '') as String).isNotEmpty
        ? p['spec']
        : (p['cat'] ?? '');
    return Card(
      child: ListTile(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProviderPage(p['id'] as int)),
        ),
        leading: CircleAvatar(child: Text(initial(p['name'] as String))),
        title: Text(
          p['name'] as String,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '$sub · ${p['gov']} – ${p['city']}\nمن ${money((p['minp'] as num?) ?? 0)}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.star, color: Colors.amber, size: 18),
            Text(rc > 0 ? '${p['rate']}' : 'جديد'),
          ],
        ),
      ),
    );
  }
}

class ExploreTab extends StatefulWidget {
  const ExploreTab({super.key});
  @override
  State<ExploreTab> createState() => _ExploreState();
}

class _ExploreState extends State<ExploreTab> {
  List cats = List.of(Store.cachedCats);
  List items = List.of(Store.cachedProviders);
  Map<String, dynamic> site = Map.of(Store.siteInfo);
  int cat = 0;
  String qs = '';
  bool loading = Store.cachedProviders.isEmpty;
  String? err;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    init();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> init() async {
    if (items.isEmpty) {
      setState(() {
        loading = true;
        err = null;
      });
    }
    try {
      final m = await api('meta');
      cats = (m['cats'] as List?) ?? cats;
      site = m['site'] is Map
          ? Map<String, dynamic>.from(m['site'] as Map)
          : site;
      await load(saveCache: cat == 0 && qs.isEmpty);
    } catch (e) {
      if (mounted) {
        setState(() {
          if (items.isEmpty) err = e.toString();
          loading = false;
        });
      }
    }
  }

  Future<void> load({bool saveCache = false}) async {
    if (mounted && items.isEmpty) {
      setState(() {
        loading = true;
        err = null;
      });
    }
    try {
      final r = await api(
        'providers',
        query: {
          if (cat > 0) 'cat': '$cat',
          if (qs.isNotEmpty) 'q': qs,
          'sort': 'rate',
        },
      );
      items = (r['items'] as List?) ?? [];
      err = null;
      if (saveCache) {
        Store.saveCatalog(cats, items, site);
      }
    } catch (e) {
      if (items.isEmpty) {
        err = e.toString();
      } else if (mounted) {
        snack(context, 'تم عرض البيانات المحفوظة لعدم توفر اتصال');
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Widget chip(String t, int id) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ChoiceChip(
          label: Text(t),
          selected: cat == id,
          onSelected: (_) {
            cat = id;
            load();
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final appBarTitle = (site['site_name'] ?? 'الحجز').toString().trim();
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (err != null && items.isEmpty) {
      body = ErrorView(err!, init);
    } else if (items.isEmpty) {
      body = const Center(child: Text('مفيش نتايج، جرّب قسم تاني.'));
    } else {
      body = RefreshIndicator(
        onRefresh: () => load(saveCache: cat == 0 && qs.isEmpty),
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (_, i) => ProvTile(items[i] as Map),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(appBarTitle.isEmpty ? 'الحجز' : appBarTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'ابحث بالاسم أو التخصص',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
              ),
              onChanged: (v) {
                qs = v.trim();
                _t?.cancel();
                _t = Timer(
                  const Duration(milliseconds: 400),
                  () => load(saveCache: cat == 0 && qs.isEmpty),
                );
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                chip('الكل', 0),
                ...cats.map((x) => chip('${x['icon']} ${x['name']}', x['id'] as int)),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class ProviderPage extends StatefulWidget {
  final int id;
  const ProviderPage(this.id, {super.key});
  @override
  State<ProviderPage> createState() => _ProviderState();
}

class _ProviderState extends State<ProviderPage> {
  Map? d;
  String? err;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      err = null;
      d = null;
    });
    try {
      final r = await api('provider', query: {'id': '${widget.id}'});
      if (mounted) setState(() => d = r);
    } catch (e) {
      if (mounted) setState(() => err = e.toString());
    }
  }

  void book(Map s) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BookPage(d!['p'] as Map, d!['services'] as List, s['id'] as int),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (err != null) {
      return Scaffold(appBar: AppBar(), body: ErrorView(err!, load));
    }
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final p = d!['p'] as Map;
    final sv = (d!['services'] as List?) ?? [];
    final rv = (d!['reviews'] as List?) ?? [];
    final phone = (p['phone'] ?? '').toString();
    final maps = (p['maps'] ?? '').toString();
    final about = (p['about'] ?? '').toString();
    final rc = (p['rc'] as num?) ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(p['name'] as String)),
      bottomNavigationBar: sv.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: () => book(sv[0] as Map),
                  child: const Text('احجز الآن'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 38,
                    child: Text(
                      initial(p['name'] as String),
                      style: const TextStyle(fontSize: 30),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p['name'] as String,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${p['icon'] ?? ''} ${p['cat'] ?? ''}${((p['spec'] ?? '') as String).isNotEmpty ? ' · ${p['spec']}' : ''}',
                  ),
                  if (((p['title'] ?? '') as String).isNotEmpty) Text(p['title'] as String),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 20),
                      Text(rc > 0 ? ' ${p['rate']} ($rc تقييم)' : ' لا توجد تقييمات بعد'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (phone.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => openExternal(
                            waLink(phone, 'أهلاً، عايز أستفسر بخصوص الحجز'),
                          ),
                          icon: const Icon(Icons.chat),
                          label: const Text('واتساب'),
                        ),
                      if (maps.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => openExternal(maps),
                          icon: const Icon(Icons.place),
                          label: const Text('الموقع'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 6),
            child: Text(
              'الخدمات والأسعار',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          ...sv.map(
            (s) => Card(
              child: ListTile(
                onTap: () => book(s as Map),
                title: Text(s['name'] as String),
                subtitle: Text(
                  '${(s['description'] ?? '').toString().isEmpty ? '' : '${s['description']}\n'}${s['duration']} دقيقة',
                ),
                trailing: Text(
                  money((s['price'] as num?) ?? 0),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          if (about.isNotEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(about))),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📍 ${p['gov']} – ${p['city']}'),
                  Text('${p['address'] ?? ''}'),
                  Text('🕒 ${t12(p['start'] as String)} – ${t12(p['end'] as String)}'),
                  if (phone.isNotEmpty) Text('📞 $phone'),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 6),
            child: Text(
              'آراء العملاء',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          if (rv.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('كن أول من يقيّم بعد زيارتك.'),
            ),
          ...rv.map(
            (r) => Card(
              child: ListTile(
                title: Text('${r['n']}  ${'★' * ((r['r'] as int?) ?? 0)}'),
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

class BookPage extends StatefulWidget {
  final Map p;
  final List services;
  final int svc;
  const BookPage(this.p, this.services, this.svc, {super.key});
  @override
  State<BookPage> createState() => _BookState();
}

class _BookState extends State<BookPage> {
  late int svc = widget.svc;
  String? day, slot;
  List? slots;
  bool busy = false;
  String err = '';
  final nm = TextEditingController(text: Store.name);
  final ph = TextEditingController(text: Store.phone);
  final dt = TextEditingController();
  late final List<DateTime> days = List.generate(10, (i) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + i);
  });

  @override
  void dispose() {
    nm.dispose();
    ph.dispose();
    dt.dispose();
    super.dispose();
  }

  Future<void> loadSlots() async {
    setState(() {
      slots = null;
      slot = null;
    });
    try {
      final r = await api(
        'slots',
        query: {'id': '${widget.p['id']}', 'date': day!, 'service': '$svc'},
      );
      if (mounted) setState(() => slots = r['slots'] as List);
    } catch (e) {
      if (mounted) {
        setState(() => slots = []);
        snack(context, e.toString());
      }
    }
  }

  Future<void> confirm() async {
    final name = nm.text.trim(), phone = ph.text.trim();
    if (name.isEmpty) {
      setState(() => err = 'اكتب اسمك من فضلك.');
      return;
    }
    if (phone.replaceAll(RegExp(r'\D'), '').length < 11) {
      setState(() => err = 'رقم الموبايل لازم يكون 11 رقم.');
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await api(
        'book',
        body: {
          'provider_id': widget.p['id'],
          'service_id': svc,
          'date': day,
          'time': slot,
          'name': name,
          'phone': phone,
          'details': dt.text.trim(),
        },
      );
      final b = Map<String, dynamic>.from(r['booking'] as Map);
      Store.me(b['name'] as String, b['phone'] as String);
      Store.save(b);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => TicketPage(b, msg: 'تم الحجز بنجاح وانحفظ على موبايلك ✅'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        err = e.toString();
      });
      if (day != null && RegExp('اتحجز|متاح').hasMatch(err)) loadSlots();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.services.firstWhere(
      (s) => s['id'] == svc,
      orElse: () => widget.services[0],
    ) as Map;
    final free = slots?.where((s) => s['state'] != 'past').toList();

    return Scaffold(
      appBar: AppBar(title: Text('حجز – ${widget.p['name']}')),
      bottomNavigationBar: slot == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: busy ? null : confirm,
                  child: Text(
                    busy
                        ? 'جاري الحجز…'
                        : 'تأكيد الحجز · ${money((cur['price'] as num?) ?? 0)}',
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('الخدمة', style: TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: widget.services
                .map(
                  (s) => ChoiceChip(
                    label: Text('${s['name']} · ${money((s['price'] as num?) ?? 0)}'),
                    selected: svc == s['id'],
                    onSelected: (_) {
                      setState(() => svc = s['id'] as int);
                      if (day != null) loadSlots();
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          const Text('اليوم', style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: days.map((d) {
                final k = ymd(d);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(
                      '${dayNames[d.weekday - 1]}\n${d.day}/${d.month}',
                      textAlign: TextAlign.center,
                    ),
                    selected: day == k,
                    onSelected: (_) {
                      setState(() => day = k);
                      loadSlots();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          if (day != null) ...[
            const SizedBox(height: 10),
            const Text('الميعاد', style: TextStyle(fontWeight: FontWeight.bold)),
            if (slots == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (free != null && free.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('مفيش مواعيد متاحة في اليوم ده، جرّب يوم تاني.'),
              ),
            if (free != null && free.isNotEmpty)
              Wrap(
                spacing: 8,
                children: free
                    .map(
                      (s) => ChoiceChip(
                        label: Text(t12(s['t'] as String)),
                        selected: slot == s['t'],
                        onSelected: s['state'] == 'available'
                            ? (_) => setState(() => slot = s['t'] as String)
                            : null,
                      ),
                    )
                    .toList(),
              ),
          ],
          if (slot != null) ...[
            const SizedBox(height: 16),
            TextField(
              controller: nm,
              decoration: const InputDecoration(
                labelText: 'الاسم',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ph,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'رقم الموبايل',
                hintText: '01xxxxxxxxx',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: dt,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: '${widget.p['dl'] ?? 'ملاحظات'}',
                border: const OutlineInputBorder(),
              ),
            ),
            if (err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  err,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class TicketPage extends StatefulWidget {
  final Map<String, dynamic> b;
  final String? msg;
  const TicketPage(this.b, {this.msg, super.key});
  @override
  State<TicketPage> createState() => _TicketState();
}

class _TicketState extends State<TicketPage> {
  late Map<String, dynamic> b = Map.of(widget.b);
  int stars = 0;
  bool busy = false;
  String err = '';
  final rc = TextEditingController();

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    rc.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final r = await api('bookings', body: {
        'codes': [b['code']],
      });
      final l = r['items'] as List;
      if (l.isNotEmpty && mounted) {
        setState(() => b = Map<String, dynamic>.from(l[0] as Map));
        Store.save(b);
      }
    } catch (_) {}
  }

  Future<void> cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إلغاء الحجز؟'),
        content: const Text('الميعاد هيتفتح لحد تاني ومش هتقدر ترجع فيه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لأ، سيبه')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه، إلغي')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await api('cancel', body: {'code': b['code']});
      if (!mounted) return;
      setState(() => b = Map<String, dynamic>.from(r['booking'] as Map));
      Store.save(b);
    } catch (e) {
      if (mounted) snack(context, e.toString());
    }
  }

  Future<void> review() async {
    if (stars == 0) {
      setState(() => err = 'اختار عدد النجوم.');
      return;
    }
    if (rc.text.trim().isEmpty) {
      setState(() => err = 'اكتب رأيك من فضلك.');
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await api(
        'review',
        body: {'code': b['code'], 'rating': stars, 'comment': rc.text.trim()},
      );
      if (!mounted) return;
      setState(() {
        b = Map<String, dynamic>.from(r['booking'] as Map);
        busy = false;
      });
      Store.save(b);
      snack(context, 'شكرًا على تقييمك!');
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = b['status'] as String;
    final maps = (b['maps'] ?? '').toString();
    final wm =
        'تم حجزك في ${b['provider']}\nالخدمة: ${b['service']}\nالتاريخ: ${b['date']} - الساعة: ${t12(b['time'] as String)}\nكود الحجز: ${b['code']}\nالعنوان: ${b['address']}${maps.isEmpty ? '' : '\nالموقع: $maps'}';

    return Scaffold(
      appBar: AppBar(title: const Text('تذكرة الحجز')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.msg != null)
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  widget.msg!,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Chip(label: Text(statusLabel(st))),
                  Text(
                    '${b['provider']}',
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  Text('${b['service']} · ${money((b['amount'] as num?) ?? 0)}'),
                  Text('📅 ${dayLabel(b['date'] as String)} · ⏰ ${t12(b['time'] as String)}'),
                  Text('📍 ${b['address']}'),
                  Text('باسم ${b['name']} · ${b['phone']}'),
                  if (st == 'booked') ...[
                    const SizedBox(height: 14),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        color: Colors.white,
                        child: QrImageView(
                          data: b['scan'] as String,
                          size: 200,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                    Center(
                      child: Text(
                        b['code'] as String,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Center(child: Text('اعرض الكود ده عند وصولك للمكان')),
                  ],
                ],
              ),
            ),
          ),
          if (st == 'booked') ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => openExternal(
                      'https://wa.me/?text=${Uri.encodeComponent(wm)}',
                    ),
                    child: const Text('إرسال واتساب'),
                  ),
                ),
                if (maps.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => openExternal(maps),
                      child: const Text('الموقع'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: cancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('إلغاء الحجز'),
            ),
          ],
          if (st == 'done' && b['reviewed'] == true)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('شكرًا، تم تسجيل تقييمك ⭐'),
              ),
            ),
          if (st == 'done' && b['reviewed'] != true)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'قيّم تجربتك',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    Row(
                      children: List.generate(
                        5,
                        (i) => IconButton(
                          onPressed: () => setState(() => stars = i + 1),
                          icon: Icon(
                            i < stars ? Icons.star : Icons.star_border,
                            color: Colors.amber,
                            size: 32,
                          ),
                        ),
                      ),
                    ),
                    TextField(
                      controller: rc,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'رأيك في التجربة',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (err.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          err,
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy ? null : review,
                      child: const Text('إرسال التقييم'),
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

class MyTab extends StatefulWidget {
  const MyTab({super.key});
  @override
  State<MyTab> createState() => _MyState();
}

class _MyState extends State<MyTab> {
  String? off;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (Store.books.isEmpty) return;
    try {
      final r = await api('bookings', body: {
        'codes': Store.books.map((b) => b['code']).toList(),
      });
      for (final b in (r['items'] as List)) {
        Store.save(Map<String, dynamic>.from(b as Map));
      }
      if (mounted) setState(() => off = null);
    } catch (_) {
      if (mounted) {
        setState(() => off = 'مفيش اتصال، ده آخر ما اتحفظ على جهازك.');
      }
    }
  }

  Widget tile(Map<String, dynamic> b) => Card(
        child: ListTile(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => TicketPage(b)),
            );
            if (mounted) setState(() {});
          },
          leading: Icon(
            b['status'] == 'done'
                ? Icons.check_circle
                : b['status'] == 'cancelled'
                    ? Icons.cancel
                    : Icons.confirmation_number,
          ),
          title: Text('${b['provider']}'),
          subtitle: Text(
            '${b['service']}\n${dayLabel(b['date'] as String)} · ${t12(b['time'] as String)}',
          ),
          isThreeLine: true,
          trailing: Text(statusLabel(b['status'] as String)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final up = Store.books.where(isUp).toList()
      ..sort((a, b) => '${a['date']}${a['time']}'.compareTo('${b['date']}${b['time']}'));
    final past = Store.books.where((b) => !isUp(b)).toList()
      ..sort((a, b) => '${b['date']}${b['time']}'.compareTo('${a['date']}${a['time']}'));

    return Scaffold(
      appBar: AppBar(title: const Text('حجوزاتي')),
      body: Store.books.isEmpty
          ? const Center(child: Text('لسه مفيش حجوزات.'))
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (off != null)
                    Padding(padding: const EdgeInsets.all(8), child: Text('⚠️ $off')),
                  if (up.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        'القادمة',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ...up.map(tile),
                  if (past.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        'السابقة',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ...past.map(tile),
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'حجوزاتك محفوظة على موبايلك ومش محتاجة حساب.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.siteInfo;
    final phone = (s['footer_phone'] ?? '').toString().trim();
    final email = (s['footer_email'] ?? '').toString().trim();
    final address = (s['footer_address'] ?? '').toString().trim();
    final wa = (s['whatsapp_number'] ?? '').toString().trim();
    final waOn = s['whatsapp_enabled'].toString() == '1' && wa.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.storage_rounded),
              title: const Text('قاعدة البيانات والربط'),
              subtitle: const Text('متصل مباشرة بنفس قاعدة بيانات الموقع عبر API'),
            ),
          ),
          if (address.isNotEmpty || phone.isNotEmpty || email.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بيانات التواصل',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    if (address.isNotEmpty) Text('📍 $address'),
                    if (phone.isNotEmpty) Text('📞 $phone'),
                    if (email.isNotEmpty) Text('✉️ $email'),
                  ],
                ),
              ),
            ),
          if (waOn)
            Card(
              child: ListTile(
                leading: const Icon(Icons.support_agent),
                title: const Text('الدعم الفني عبر واتساب'),
                subtitle: Text(wa),
                onTap: () => openExternal(waLink(wa, 'أهلاً، أحتاج مساعدة بخصوص الحجز')),
              ),
            ),
        ],
      ),
    );
  }
}
