import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart' show InputImage, RecognizedText, TextRecognizer;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'notify.dart';
import 'sync.dart';
import 'v16.dart';

const _fd = '۰۱۲۳۴۵۶۷۸۹', _ad = '٠١٢٣٤٥٦٧٨٩';
class Pal {
  final String name;
  final Color color;
  const Pal(this.name, this.color);
}

const pals = [
  Pal('بنفش', Color(0xFF7B2FA0)),
  Pal('آبی', Color(0xFF1565C0)),
  Pal('سبز', Color(0xFF2E7D32)),
  Pal('فیروزه\u200cای', Color(0xFF00796B)),
  Pal('نارنجی', Color(0xFFD84315)),
  Pal('قرمز', Color(0xFFC62828)),
  Pal('صورتی', Color(0xFFC2185B)),
  Pal('سرمه\u200cای', Color(0xFF283593)),
  Pal('قهوه\u200cای', Color(0xFF5D4037)),
  Pal('خاکستری', Color(0xFF455A64)),
];
const themeLooks = ['ملایم', 'پررنگ', 'گویا', 'خنثی'];
Color brand = pals[0].color;
Color purple = pals[0].color;
Color barColor = pals[0].color;
bool darkUi = false;
Color get cFill => darkUi ? const Color(0xFF26262B) : Colors.white;
Color get cText => darkUi ? Colors.white : Colors.black87;
Color get cSub => darkUi ? Colors.white70 : Colors.black54;
Color get cTint => darkUi ? const Color(0xFF34293D) : const Color(0xFFF3E8F8);
Color get cWarn => darkUi ? const Color(0xFF4A3A1A) : const Color(0xFFFFF3E0);
final themeTick = ValueNotifier<int>(0);

void applyTheme() {
  var i = st.themeColor;
  if (i < 0 || i >= pals.length) i = 0;
  brand = pals[i].color;
  final sys = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
  darkUi = st.themeMode == 1 || (st.themeMode == 2 && sys);
  if (darkUi) {
    purple = Color.lerp(brand, Colors.white, 0.5) ?? brand;
    barColor = Color.alphaBlend(brand.withAlpha(120), const Color(0xFF17171B));
  } else {
    purple = brand;
    barColor = brand;
  }
}

ThemeData buildTheme() {
  const variants = [DynamicSchemeVariant.tonalSpot, DynamicSchemeVariant.vibrant, DynamicSchemeVariant.expressive, DynamicSchemeVariant.neutral];
  var look = st.themeLook;
  if (look < 0 || look >= variants.length) look = 0;
  final bg = darkUi ? const Color(0xFF121216) : Color.alphaBlend(brand.withAlpha(look == 1 ? 8 : 18), Colors.white);
  final dens = st.themeDensity == 0 ? VisualDensity.compact : (st.themeDensity == 2 ? VisualDensity.comfortable : VisualDensity.standard);
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: brand, brightness: darkUi ? Brightness.dark : Brightness.light, dynamicSchemeVariant: variants[look]),
    useMaterial3: true,
    visualDensity: dens,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(backgroundColor: barColor, foregroundColor: Colors.white),
  );
}

void rebuildAll() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }
  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

Future<void> setTheme() async {
  await saveSt();
  applyTheme();
  themeTick.value++;
  WidgetsBinding.instance.addPostFrameCallback((_) => rebuildAll());
}
const appVer = '1.7.0';
int netQ(Map<String, dynamic> l) => (l['q'] as int) - ((l['rq'] ?? 0) as int);
String fa(String s) => s.replaceAllMapped(RegExp(r'[0-9]'), (m) => _fd[int.parse(m[0]!)]);
String en(String s) {
  var r = s;
  for (var i = 0; i < 10; i++) {
    r = r.replaceAll(_fd[i], '$i').replaceAll(_ad[i], '$i');
  }
  return r;
}
String norm(String s) => en(s).replaceAll('ي', 'ی').replaceAll('ك', 'ک').toLowerCase().trim();
String money(int v) {
  final neg = v < 0;
  final s = v.abs().toString(), b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return fa('${neg ? '-' : ''}$b');
}
int pInt(String s) => int.tryParse(en(s).replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
double pDbl(String s) => double.tryParse(en(s).replaceAll('٫', '.').replaceAll(',', '.')) ?? 0;
String shamsi(DateTime d) {
  final j = Jalali.fromDateTime(d);
  return fa('${j.year}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}');
}
int round100(double v) => (v / 100).round() * 100;
void snack(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));
Future<void> logErr(Object e, [StackTrace? s]) async {
  try {
    final f = File('${docDir.path}/errors.log');
    if (await f.exists() && await f.length() > 200000) {
      final t = await f.readAsString();
      await f.writeAsString(t.substring(t.length ~/ 2));
    }
    await f.writeAsString('[${DateTime.now().toIso8601String()}] $e\n${s ?? ''}\n\n', mode: FileMode.append, flush: true);
  } catch (_) {}
}

class Product {
  String id, name, code, barcode, cat;
  int buy, sell, sell2, qty;
  double profit;
  String? photo;
  DateTime updated;
  List<Map<String, dynamic>> hist;
  Product({required this.id, this.name = '', this.code = '', this.barcode = '', this.cat = '', this.buy = 0, this.sell = 0, this.sell2 = 0, this.qty = 0, this.profit = 20, this.photo, DateTime? updated, List<Map<String, dynamic>>? hist})
      : updated = updated ?? DateTime.now(),
        hist = hist ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'code': code, 'barcode': barcode, 'cat': cat, 'buy': buy, 'sell': sell, 'sell2': sell2, 'qty': qty, 'profit': profit, 'photo': photo, 'updated': updated.toIso8601String(), 'hist': hist};
  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'], name: j['name'] ?? '', code: j['code'] ?? '', barcode: j['barcode'] ?? '', cat: j['cat'] ?? '',
        buy: j['buy'] ?? 0, sell: j['sell'] ?? 0, sell2: j['sell2'] ?? 0, qty: j['qty'] ?? 0, profit: (j['profit'] ?? 20).toDouble(), photo: j['photo'],
        updated: DateTime.tryParse(j['updated'] ?? ''), hist: List<Map<String, dynamic>>.from((j['hist'] ?? []).map((e) => Map<String, dynamic>.from(e))));
  void record() {
    updated = DateTime.now();
    hist.add({'d': updated.toIso8601String(), 's': sell, 'b': buy});
  }
  File? get photoFile => photo == null ? null : File('${docDir.path}/photos/$photo');
  bool get low => qty <= st.low;
}

class Settings {
  String shop, phone, address, footer;
  String? logo, lastBackup, pin;
  int low, nextNo, themeColor, themeMode, themeLook, themeDensity, textSize;
  Settings({this.shop = 'فروشگاه من', this.phone = '', this.address = '', this.footer = 'با تشکر از خرید شما', this.logo, this.lastBackup, this.pin, this.low = 3, this.nextNo = 1001, this.themeColor = 0, this.themeMode = 0, this.themeLook = 0, this.themeDensity = 1, this.textSize = 1});
  Map<String, dynamic> toJson() => {'shop': shop, 'phone': phone, 'address': address, 'footer': footer, 'logo': logo, 'lastBackup': lastBackup, 'pin': pin, 'low': low, 'nextNo': nextNo, 'tc': themeColor, 'tm': themeMode, 'tl': themeLook, 'td': themeDensity, 'tz': textSize};
  factory Settings.fromJson(Map<String, dynamic> j) => Settings(shop: j['shop'] ?? '', phone: j['phone'] ?? '', address: j['address'] ?? '', footer: j['footer'] ?? '', logo: j['logo'], lastBackup: j['lastBackup'], pin: j['pin'], low: j['low'] ?? 3, nextNo: j['nextNo'] ?? 1001, themeColor: j['tc'] ?? 0, themeMode: j['tm'] ?? 0, themeLook: j['tl'] ?? 0, themeDensity: j['td'] ?? 1, textSize: j['tz'] ?? 1);
}

class Invoice {
  int no, discount, paid;
  DateTime date;
  String customer, phone, pay, cid;
  bool voided;
  List<Map<String, dynamic>> lines, pays, rets;
  Invoice({required this.no, required this.date, this.customer = '', this.phone = '', this.cid = '', required this.lines, this.discount = 0, this.pay = 'cash', this.paid = 0, this.voided = false, List<Map<String, dynamic>>? pays, List<Map<String, dynamic>>? rets}) : pays = pays ?? [], rets = rets ?? [];
  int get sum => lines.fold<int>(0, (a, l) => a + netQ(l) * (l['p'] as int));
  int get total => sum - discount;
  int get debt => voided ? 0 : total - paid;
  int get profit {
    var t = 0;
    for (final l in lines) {
      final b = (l['b'] ?? 0) as int;
      if (b > 0) t += ((l['p'] as int) - b) * netQ(l);
    }
    return t - discount;
  }
  int get retTotal => rets.fold<int>(0, (a, r) => a + ((r['amt'] ?? 0) as int));
  int refundFor(Map<int, int> r) {
    var list = 0;
    r.forEach((i, q) => list += q * (lines[i]['p'] as int));
    final s0 = sum;
    if (list <= 0 || s0 <= 0) return 0;
    final d1 = discount == 0 ? 0 : (discount * (s0 - list) / s0).round();
    return (s0 - discount) - ((s0 - list) - d1);
  }
  int debtPart(int amt) => debt <= 0 ? 0 : (amt < debt ? amt : debt);
  void applyReturn(Map<int, int> r) {
    final amt = refundFor(r);
    final dRed = debtPart(amt);
    var list = 0;
    r.forEach((i, q) => list += q * (lines[i]['p'] as int));
    final s0 = sum;
    final d1 = (discount == 0 || s0 <= 0) ? 0 : (discount * (s0 - list) / s0).round();
    final its = <Map<String, dynamic>>[];
    r.forEach((i, q) {
      if (q <= 0) return;
      final l = lines[i];
      l['rq'] = ((l['rq'] ?? 0) as int) + q;
      final dq = (l['dq'] ?? l['q']) as int;
      final back = q < dq ? q : dq;
      final pr = prod(l['id']);
      if (pr != null && back > 0) pr.qty += back;
      l['dq'] = dq - back;
      its.add({'name': l['name'], 'q': q});
    });
    discount = d1;
    paid -= amt - dRed;
    rets.add({'d': DateTime.now().toIso8601String(), 'amt': amt, 'cash': amt - dRed, 'items': its});
  }
  Map<String, dynamic> toJson() => {'no': no, 'date': date.toIso8601String(), 'customer': customer, 'phone': phone, 'lines': lines, 'discount': discount, 'pay': pay, 'paid': paid, 'void': voided, 'pays': pays, 'cid': cid, 'rets': rets};
  factory Invoice.fromJson(Map<String, dynamic> j) {
    final v = Invoice(
      no: j['no'], date: DateTime.parse(j['date']), customer: j['customer'] ?? '', cid: j['cid'] ?? '', phone: j['phone'] ?? '', discount: j['discount'] ?? 0,
      pay: j['pay'] ?? 'cash', paid: j['paid'] ?? 0, voided: j['void'] ?? false,
      lines: List<Map<String, dynamic>>.from((j['lines'] ?? []).map((e) => Map<String, dynamic>.from(e))),
      pays: List<Map<String, dynamic>>.from((j['pays'] ?? []).map((e) => Map<String, dynamic>.from(e))),
      rets: List<Map<String, dynamic>>.from((j['rets'] ?? []).map((e) => Map<String, dynamic>.from(e))),
    );
    if (j['paid'] == null) v.paid = v.total;
    return v;
  }
}

class Customer {
  String id, name, phone, note;
  Customer({required this.id, required this.name, this.phone = '', this.note = ''});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'note': note};
  factory Customer.fromJson(Map<String, dynamic> j) => Customer(id: j['id'], name: j['name'] ?? '', phone: j['phone'] ?? '', note: j['note'] ?? '');
}

late Directory docDir;
List<Customer> customers = [];
List<Product> items = [];
List<Invoice> invoices = [];
Settings st = Settings();
File _f(String n) => File('${docDir.path}/$n');
Future<void> _w(String n, String data) async {
  final f = _f(n), t = _f('$n.tmp');
  await t.writeAsString(data, flush: true);
  if (await f.exists()) {
    try {
      await f.copy('${f.path}.bak');
    } catch (_) {}
  }
  await t.rename(f.path);
  if (n != 'sync.json') syncHook();
}
Future<void> wData(String n, String d) => _w(n, d);
File fData(String n) => _f(n);
Future<void> saveDb() => _w('products.json', jsonEncode(items.map((e) => e.toJson()).toList()));
Future<void> saveSt() => _w('settings.json', jsonEncode(st.toJson()));
Future<void> saveInv() async {
  await _w('invoices.json', jsonEncode(invoices.map((e) => e.toJson()).toList()));
  notifyRefresh();
}
Future<void> saveCust() => _w('customers.json', jsonEncode(customers.map((e) => e.toJson()).toList()));
Future<void> loadDb() async {
  docDir = Platform.isWindows ? await getApplicationSupportDirectory() : await getApplicationDocumentsDirectory();
  await Directory('${docDir.path}/photos').create(recursive: true);
  items = [];
  invoices = [];
  customers = [];
  expenses = [];
  suppliers = [];
  cheques = [];
  st = Settings();
  Future<dynamic> rd(String n) async {
    for (final x in [n, '$n.bak']) {
      final f = _f(x);
      if (await f.exists()) {
        try {
          return jsonDecode(await f.readAsString());
        } catch (_) {}
      }
    }
    return null;
  }
  Future<List<T>> ld<T>(String n, T Function(Map<String, dynamic>) fn) async {
    final out = <T>[];
    var bad = false;
    final a = await rd(n);
    if (a is List) {
      for (final e in a) {
        try {
          out.add(fn(Map<String, dynamic>.from(e)));
        } catch (_) {
          bad = true;
        }
      }
    }
    if (bad) {
      try {
        await _f(n).copy('${_f(n).path}.bad');
      } catch (_) {}
    }
    return out;
  }
  items = await ld('products.json', Product.fromJson);
  final s = await rd('settings.json');
  if (s is Map) {
    try {
      st = Settings.fromJson(Map<String, dynamic>.from(s));
    } catch (_) {}
  }
  invoices = await ld('invoices.json', Invoice.fromJson);
  customers = await ld('customers.json', Customer.fromJson);
  expenses = await ld('expenses.json', Expense.fromJson);
  suppliers = await ld('suppliers.json', Supplier.fromJson);
  cheques = await ld('cheques.json', Cheque.fromJson);
  for (final v in invoices) {
    if (v.cid.isEmpty && v.customer.trim().isNotEmpty) {
      final m = customers.where((c) => hn(c.name) == hn(v.customer)).toList();
      if (m.length == 1) v.cid = m.first.id;
    }
  }
  await syncInit();
}
Product? prod(String id) => items.where((e) => e.id == id).firstOrNull;
String hashPin(String p) => sha256.convert(utf8.encode('asia-v1:$p')).toString();
String hn(String s) => norm(s).replaceAll('\u200c', ' ').replaceAll(RegExp(r'\s+'), ' ');
int pMoney(String s) {
  final d = double.tryParse(en(s).replaceAll(RegExp(r'[,،\s]'), ''));
  return d == null ? 0 : d.round();
}
String cleanCell(String s) {
  s = s.trim();
  if (s.startsWith('="') && s.endsWith('"') && s.length >= 3) s = s.substring(2, s.length - 1);
  return s;
}
String csvCell(String s) => (s.contains(',') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
List<List<String>> parseCsv(String text, String d) {
  final rows = <List<String>>[];
  var row = <String>[];
  final f = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (q) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          f.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        f.write(c);
      }
    } else if (c == '"') {
      q = true;
    } else if (c == d) {
      row.add(f.toString());
      f.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(f.toString());
      f.clear();
      if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      f.write(c);
    }
  }
  row.add(f.toString());
  if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
  return rows;
}
List<Invoice> invOf(Customer c) => invoices.where((v) => v.cid.isNotEmpty ? v.cid == c.id : hn(v.customer) == hn(c.name)).toList();
int debtOf(Customer c) => invOf(c).fold<int>(0, (a, v) => a + v.debt);
int boughtOf(Customer c) => invOf(c).where((v) => !v.voided).fold<int>(0, (a, v) => a + v.total);
Widget logoImg(double size) {
  final f = st.logo == null ? null : File('${docDir.path}/photos/${st.logo}');
  return (f != null && f.existsSync()) ? Image.file(f, width: size, height: size, fit: BoxFit.contain) : const SizedBox.shrink();
}
Future<ui.Image> capture(GlobalKey k) async {
  await WidgetsBinding.instance.endOfFrame;
  final ctx = k.currentContext;
  if (ctx == null) throw Exception('صفحه کامل آماده نیست؛ دوباره امتحان کنید');
  final b = ctx.findRenderObject() as RenderRepaintBoundary;
  final pr = b.size.height * 2.5 > 7000 ? 7000 / b.size.height : 2.5;
  return b.toImage(pixelRatio: pr);
}
Future<void> guard(BuildContext c, Future<void> Function() f) async {
  snack(c, 'در حال آماده‌سازی…');
  try {
    await f();
  } catch (e, s) {
    logErr(e, s);
    if (c.mounted) {
      showDialog(
        context: c,
        builder: (_) => AlertDialog(
          title: const Text('خطا'),
          content: SingleChildScrollView(child: SelectableText('$e')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))],
        ),
      );
    }
  }
}
Future<Uint8List> pngOf(ui.Image i) async => (await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
Future<Uint8List> pdfOfKeys(List<GlobalKey> keys) async {
  final doc = pw.Document();
  for (final k in keys) {
    final img = await capture(k);
    final png = await pngOf(img);
    const w = 420.0;
    final h = w * img.height / img.width;
    doc.addPage(pw.Page(pageFormat: PdfPageFormat(w, h), margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), width: w, height: h, fit: pw.BoxFit.fill)));
  }
  return doc.save();
}
Future<void> remindDebt(Invoice v) async {
  final c = v.cid.isEmpty ? null : customers.where((x) => x.id == v.cid).firstOrNull;
  final amt = c != null ? debtOf(c) : v.debt;
  final name = (c?.name ?? v.customer).trim();
  final b = StringBuffer();
  b.writeln(name.isEmpty ? 'سلام 🌷' : 'سلام $name عزیز 🌷');
  b.writeln('یادآوری دوستانه: مانده\u200cی حساب شما نزد «${st.shop.trim()}» ${money(amt)} تومان است.');
  b.writeln('لطفاً در اولین فرصت تسویه بفرمایید. ممنون از لطف شما 🙏');
  if (st.phone.trim().isNotEmpty) b.writeln('تلفن: ${fa(st.phone.trim())}');
  await xShareText(b.toString().trim());
}

Future<void> payDialog(BuildContext c, Invoice v) async {
  final t = TextEditingController(text: fa('${v.debt}'));
  final ok = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      title: Text('ثبت پرداخت — مانده ${money(v.debt)}'),
      content: TextField(controller: t, keyboardType: TextInputType.number, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ثبت')),
      ],
    ),
  );
  if (ok == true) {
    final a = pInt(t.text) > v.debt ? v.debt : pInt(t.text);
    if (a > 0) {
      v.paid += a;
      v.pays.add({'d': DateTime.now().toIso8601String(), 'a': a});
      await saveInv();
    }
  }
}
Future<String?> pickPhoto(ImageSource s) async {
  if (Platform.isWindows) return winPickPhoto();
  final x = await ImagePicker().pickImage(source: s, maxWidth: 900, imageQuality: 70);
  if (x == null) return null;
  final name = '${DateTime.now().millisecondsSinceEpoch}.jpg';
  await File(x.path).copy('${docDir.path}/photos/$name');
  return name;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    logErr(d.exception, d.stack);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (e, s) {
    logErr(e, s);
    return true;
  };
  await loadDb();
  runApp(const App());
  notifyInit();
  syncServerStart();
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: themeTick,
        builder: (_, __, ___) {
          applyTheme();
          return MaterialApp(
            title: 'لیست قیمت آسیا',
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: rootMessenger,
            theme: buildTheme(),
            builder: (c, w) {
              final sc = st.textSize == 0 ? 0.9 : (st.textSize == 2 ? 1.15 : 1.0);
              return MediaQuery(
                data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(sc)),
                child: Directionality(textDirection: TextDirection.rtl, child: LockGate(child: Platform.isWindows ? Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: w!)) : w!)),
              );
            },
            home: const Home(),
          );
        },
      );
}

// ---------------- Home ----------------
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String q = '';
  final sel = <String>{};

  String sort = 'name';
  String? catF;
  bool lowOnly = false, oldOnly = false;

  List<Product> get shown {
    final k = norm(q);
    final now = DateTime.now();
    final l = items.where((p) => (k.isEmpty || norm(p.name).contains(k) || p.code.contains(k) || p.barcode == k) && (catF == null || p.cat == catF) && (!lowOnly || p.low) && (!oldOnly || now.difference(p.updated).inDays > 30)).toList();
    switch (sort) {
      case 'pa':
        l.sort((a, b) => a.sell.compareTo(b.sell));
      case 'pd':
        l.sort((a, b) => b.sell.compareTo(a.sell));
      case 'qa':
        l.sort((a, b) => a.qty.compareTo(b.qty));
      case 'old':
        l.sort((a, b) => a.updated.compareTo(b.updated));
      default:
        l.sort((a, b) => a.name.compareTo(b.name));
    }
    return l;
  }

  Future<void> go(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    setState(() {});
  }

  Future<void> scan() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (code == null || !mounted) return;
    final p = items.where((e) => e.barcode == code || (e.code.isNotEmpty && e.code == en(code))).firstOrNull;
    if (p == null) {
      snack(context, 'کالای جدید است؛ اطلاعاتش را وارد کنید');
      await go(EditPage(barcode: code));
    } else {
      showQuick(p);
    }
  }

  void showQuick(Product p) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (p.photoFile != null && p.photoFile!.existsSync()) Image.file(p.photoFile!, height: 160),
          const SizedBox(height: 8),
          Text(p.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text('${money(p.sell)} تومان', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
          Text('موجودی: ${fa('${p.qty}')}', style: TextStyle(color: p.low ? Colors.red : cText)),
          Text('آخرین تغییر قیمت: ${shamsi(p.updated)}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
          FilledButton(onPressed: () { Navigator.pop(context); go(EditPage(product: p)); }, child: const Text('ویرایش')),
        ],
      ),
    );
  }

  Future<void> bulkMenu() async {
    if (sel.isNotEmpty) {
      bulk(items.where((p) => sel.contains(p.id)).toList());
      return;
    }
    final c = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.select_all), title: const Text('همه‌ی کالاها'), onTap: () => Navigator.pop(context, 'all')),
          ListTile(leading: const Icon(Icons.checklist), title: const Text('انتخاب کالا از لیست'), onTap: () => Navigator.pop(context, 'pick')),
        ]),
      ),
    );
    if (!mounted) return;
    if (c == 'all') {
      bulk(List.of(items));
    } else if (c == 'pick') {
      final ids = await Navigator.push<Set<String>>(context, MaterialPageRoute(builder: (_) => const MultiPickPage()));
      if (ids != null && ids.isNotEmpty) bulk(items.where((p) => ids.contains(p.id)).toList());
    }
  }

  void bulk(List<Product> targets) {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('تغییر قیمت ${fa('${targets.length}')} کالا'),
        content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'درصد افزایش (برای کاهش، منفی بنویسید)', suffixText: '٪')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final pct = double.tryParse(en(c.text).replaceAll('٫', '.')) ?? 0;
              if (pct != 0) {
                for (final p in targets) {
                  if (p.buy > 0) {
                    p.buy = (p.buy * (1 + pct / 100)).round();
                    p.sell = round100(p.buy * (1 + p.profit / 100));
                  } else {
                    p.sell = round100(p.sell * (1 + pct / 100));
                  }
                  if (p.sell2 > 0) p.sell2 = round100(p.sell2 * (1 + pct / 100));
                  p.record();
                }
                await saveDb();
              }
              if (mounted) { Navigator.pop(context); setState(() => sel.clear()); }
            },
            child: const Text('اعمال'),
          ),
        ],
      ),
    );
  }

  Future<void> shareMenu() async {
    final targets = sel.isEmpty ? shown : items.where((p) => sel.contains(p.id)).toList();
    final c = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.text_snippet), title: const Text('ارسال به‌صورت متن'), onTap: () => Navigator.pop(context, 't')),
          ListTile(leading: const Icon(Icons.picture_as_pdf), title: const Text('لیست قیمت مرتب (تصویر / PDF)'), onTap: () => Navigator.pop(context, 'p')),
          ListTile(leading: const Icon(Icons.label_outline), title: const Text('چاپ برچسب قیمت قفسه (A4)'), onTap: () => Navigator.pop(context, 'l')),
        ]),
      ),
    );
    if (!mounted) return;
    if (c == 't') {
      shareText();
    } else if (c == 'p' && targets.isNotEmpty) {
      go(PriceListPage(targets));
    } else if (c == 'l' && targets.isNotEmpty) {
      go(LabelsPage(targets));
    }
  }

  Widget backupBanner() {
    final lb = st.lastBackup == null ? null : DateTime.tryParse(st.lastBackup!);
    final old = lb == null || DateTime.now().difference(lb).inDays >= 7;
    if (!old || (items.isEmpty && invoices.isEmpty)) return const SizedBox.shrink();
    return Card(
      color: cWarn,
      child: ListTile(dense: true, leading: const Icon(Icons.warning_amber, color: Colors.orange), title: Text(lb == null ? 'هنوز پشتیبان نگرفته‌اید' : 'آخرین پشتیبان ${shamsi(lb)} بود'), trailing: const Text('گرفتن'), onTap: () => go(const SettingsPage())),
    );
  }

  void shareText() {
    final targets = sel.isEmpty ? shown : items.where((p) => sel.contains(p.id)).toList();
    final t = StringBuffer('لیست قیمت ${st.shop} — ${shamsi(DateTime.now())}\n\n');
    for (final p in targets) {
      t.writeln('${p.name}: ${money(p.sell)} تومان');
    }
    xShareText(t.toString());
  }

  Color ageColor(Product p) {
    final d = DateTime.now().difference(p.updated).inDays;
    return d > 30 ? Colors.red : (d > 14 ? Colors.orange : Colors.green);
  }

  Widget chequeBanner() {
    final a = chqAlerts();
    if (a.isEmpty) return const SizedBox.shrink();
    final lateN = a.where((c) => chqDays(c) < 0).length;
    return Card(
      color: cWarn,
      child: ListTile(dense: true, leading: const Icon(Icons.event_busy, color: Colors.orange), title: Text('${fa('${a.length}')} چک تا ۳ روز دیگر سررسید دارد${lateN > 0 ? ' (${fa('$lateN')} مورد گذشته)' : ''}'), trailing: const Text('دیدن'), onTap: () => go(const ChequesPage())),
    );
  }

  Future<void> addDemo() async {
    final base = DateTime.now().millisecondsSinceEpoch;
    final demo = [
      ('برنج ایرانی ۱ کیلو', 'خواربار', 95000, 20),
      ('روغن مایع ۱ لیتری', 'خواربار', 72000, 12),
      ('شیر ۱ لیتری', 'لبنیات', 38000, 24),
      ('ماست ۹۰۰ گرم', 'لبنیات', 45000, 2),
      ('شامپو ۴۰۰ میلی‌لیتر', 'بهداشتی', 88000, 8),
      ('مایع ظرفشویی', 'شوینده', 54000, 15),
    ];
    for (var i = 0; i < demo.length; i++) {
      final e = demo[i];
      items.add(Product(id: 'demo${base}_$i', name: e.$1, cat: e.$2, buy: e.$3, sell: round100(e.$3 * 1.2), sell2: i == 0 ? round100(e.$3 * 1.1) : 0, qty: e.$4, profit: 20));
    }
    await saveDb();
    if (mounted) setState(() {});
  }

  Future<void> clearDemo() async {
    if (!await confirmDlg(context, 'همه‌ی کالاهای نمونه پاک شود؟ (کالاهای واقعی شما دست نمی‌خورد)', 'پاک کن')) return;
    items.removeWhere((p) => p.id.startsWith('demo'));
    await saveDb();
    if (mounted) setState(() {});
  }

  Widget startCard() {
    if (items.isEmpty && invoices.isEmpty) {
      return Card(
        color: cTint,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('به برنامه‌ی آسیا خوش آمدید 👋', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('۱) از منوی ☰ بخش «تنظیمات» نام و تلفن فروشگاه را بنویسید.\n۲) با «کالای جدید» یا «اسکن بارکد» کالاهایتان را ثبت کنید.\n۳) از «فروش جدید» یا «فروش سریع» اولین فاکتور را بزنید.', style: TextStyle(height: 1.7)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.tonalIcon(onPressed: addDemo, icon: const Icon(Icons.science_outlined), label: const Text('امتحان با کالاهای نمونه')),
              TextButton.icon(onPressed: () => go(const HelpPage()), icon: const Icon(Icons.help_outline), label: const Text('راهنما')),
            ]),
          ]),
        ),
      );
    }
    if (items.any((p) => p.id.startsWith('demo'))) {
      return Card(color: cWarn, child: ListTile(dense: true, leading: const Icon(Icons.science_outlined), title: const Text('کالاهای نمونه در لیست هست'), trailing: const Text('پاک کردن'), onTap: clearDemo));
    }
    return const SizedBox.shrink();
  }

  Widget dHead(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: purple)),
      );

  Widget dItem(IconData i, String t, Widget page, {int badge = 0}) => ListTile(
        leading: Icon(i),
        title: Text(t),
        trailing: badge > 0 ? Badge(label: Text(fa('$badge'))) : null,
        onTap: () {
          Navigator.pop(context);
          go(page);
        },
      );

  Widget buildDrawer() {
    final chq = chqAlerts().length;
    return Drawer(
      child: SafeArea(
        child: ListView(padding: EdgeInsets.zero, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              logoImg(44),
              const SizedBox(width: 12),
              Expanded(child: Text(st.shop, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            ]),
          ),
          const Divider(),
          dHead('فروش و مشتری'),
          dItem(Icons.people, 'مشتریان', const CustomersPage()),
          dItem(Icons.account_balance_wallet, 'بدهکاران', const DebtPage()),
          dItem(Icons.request_quote_outlined, 'چک\u200cها', const ChequesPage(), badge: chq),
          dHead('انبار و خرید'),
          dItem(Icons.shopping_cart_checkout, 'فاکتور خرید', const PurchasePage()),
          dItem(Icons.local_shipping_outlined, 'تأمین\u200cکننده\u200cها', const SuppliersPage()),
          dItem(Icons.price_change_outlined, 'پیشنهاد قیمت', const PriceAdvicePage()),
          dHead('گزارش\u200cها'),
          dItem(Icons.bar_chart, 'گزارش فروش و سود', const ReportPage()),
          dItem(Icons.payments_outlined, 'هزینه\u200cها', const ExpensesPage()),
          dItem(Icons.table_chart, 'اکسل', const ExcelPage()),
          dHead('ابزار'),
          dItem(Icons.menu_book_outlined, 'کاتالوگ', const CatalogPage()),
          dItem(Icons.notifications_active_outlined, 'اعلان\u200cها', const NotifyPage()),
          dItem(Icons.sync, 'همگام‌سازی', const SyncPage()),
          dItem(Icons.settings, 'تنظیمات', const SettingsPage()),
          dItem(Icons.help_outline, 'راهنما', const HelpPage()),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  Widget stat(String t, String v, Color c) => Expanded(
        child: Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Column(children: [
          Text(v, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: c)),
          const SizedBox(height: 2),
          Text(t, style: const TextStyle(fontSize: 11)),
        ]))),
      );

  Widget nav(IconData i, String t, VoidCallback f) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 6)),
            onPressed: f,
            child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(i), const SizedBox(height: 2), Text(t, style: const TextStyle(fontSize: 12))]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final list = shown;
    final stockVal = items.fold<int>(0, (a, p) => a + p.buy * p.qty);
    final lowCount = items.where((p) => p.low).length;
    final cats = items.map((p) => p.cat).where((c) => c.isNotEmpty).toSet().toList()..sort();
    const sorts = {'name': 'نام', 'pa': 'ارزان‌ترین', 'pd': 'گران‌ترین', 'qa': 'کم‌موجودترین', 'old': 'قدیمی‌ترین قیمت'};
    Widget header() => Column(children: [
          backupBanner(),
          chequeBanner(),
          startCard(),
          Row(children: [
            stat('تعداد کالا', fa('${items.length}'), purple),
            stat('ارزش موجودی (خرید)', money(stockVal), Colors.teal),
            stat('کم‌موجود', fa('$lowCount'), lowCount > 0 ? Colors.red : Colors.green),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(children: [
              Row(children: [
                nav(Icons.flash_on, 'فروش سریع', () => go(const QuickSalePage())),
                nav(Icons.point_of_sale, 'فروش جدید', () => go(const SalePage())),
                nav(Icons.move_to_inbox, 'ورود کالا', () => go(const StockInPage())),
                nav(Icons.receipt_long, 'فاکتورها', () => go(const InvoicesPage())),
              ]),
            ]),
          ),
          if (list.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Text('کالایی پیدا نشد. با دکمه‌ی پایین کالا اضافه کنید.')),
        ]);
    return Scaffold(
      drawer: buildDrawer(),
      appBar: AppBar(
        title: Text(sel.isEmpty ? st.shop : '${fa('${sel.length}')} انتخاب'),
        leading: sel.isEmpty
            ? Builder(builder: (c) => IconButton(tooltip: 'منو', icon: Badge(isLabelVisible: chqAlerts().isNotEmpty, child: const Icon(Icons.menu)), onPressed: () => Scaffold.of(c).openDrawer()))
            : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(sel.clear)),
        actions: [
          IconButton(tooltip: 'تغییر درصدی قیمت', icon: const Icon(Icons.trending_up), onPressed: bulkMenu),
          IconButton(tooltip: 'ارسال لیست', icon: const Icon(Icons.share), onPressed: shareMenu),
          IconButton(tooltip: 'راهنما', icon: const Icon(Icons.help_outline), onPressed: () => go(const HelpPage())),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: TextField(
            decoration: InputDecoration(hintText: 'جست‌وجوی نام یا کد کالا', prefixIcon: const Icon(Icons.search), filled: true, fillColor: cFill, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
            PopupMenuButton<String>(
              onSelected: (v) => setState(() => sort = v),
              itemBuilder: (_) => [for (final e in sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
              child: Chip(avatar: const Icon(Icons.sort, size: 18), label: Text('مرتب‌سازی: ${sorts[sort]}')),
            ),
            const SizedBox(width: 6),
            FilterChip(label: const Text('کم‌موجود'), selected: lowOnly, onSelected: (v) => setState(() => lowOnly = v)),
            const SizedBox(width: 6),
            FilterChip(label: const Text('قیمت قدیمی'), selected: oldOnly, onSelected: (v) => setState(() => oldOnly = v)),
            for (final c in cats) Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: ChoiceChip(label: Text(c), selected: catF == c, onSelected: (v) => setState(() => catF = v ? c : null))),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: list.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) return header();
              final p = list[i - 1];
              final days = DateTime.now().difference(p.updated).inDays;
              final f = p.photoFile;
              return Card(
                child: ListTile(
                  selected: sel.contains(p.id),
                  leading: SizedBox(width: 52, height: 52, child: (f != null && f.existsSync()) ? ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.file(f, fit: BoxFit.cover, cacheWidth: 160)) : const Icon(Icons.inventory_2_outlined, size: 36)),
                  title: Text(p.name),
                  subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                    Icon(Icons.circle, size: 10, color: ageColor(p)),
                    Text(days == 0 ? 'امروز' : '${fa('$days')} روز پیش'),
                    Text('موجودی: ${fa('${p.qty}')}', style: TextStyle(color: p.low ? Colors.red : null, fontWeight: p.low ? FontWeight.bold : null)),
                    if (p.cat.isNotEmpty) Text('• ${p.cat}', style: TextStyle(color: cSub)),
                  ]),
                  trailing: Text(money(p.sell), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                  onTap: () => sel.isNotEmpty ? setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id)) : showQuick(p),
                  onLongPress: () => setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id)),
                ),
              );
            },
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(children: [
            Expanded(flex: 3, child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن بارکد', style: TextStyle(fontSize: 16)))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: FilledButton.tonalIcon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: () => go(const EditPage()), icon: const Icon(Icons.add), label: const Text('کالای جدید'))),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Scan ----------------
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? ctrl;
  bool done = false, torch = false;

  @override
  void dispose() {
    ctrl?.dispose();
    super.dispose();
  }

  void created(QRViewController c) {
    ctrl = c;
    c.scannedDataStream.listen((s) {
      final v = s.code;
      if (done || v == null || v.isEmpty) return;
      done = true;
      if (mounted) Navigator.pop(context, v);
    });
  }

  void typeCode() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('کد یا بارکد را تایپ کنید'),
        content: TextField(controller: c, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () {
              final t = en(c.text).trim();
              Navigator.pop(context);
              if (t.isNotEmpty) {
                done = true;
                Navigator.pop(context, t);
              }
            },
            child: const Text('تأیید'),
          ),
        ],
      ),
    );
  }

  final _wc = TextEditingController();
  Widget _winScan() => Scaffold(
        appBar: AppBar(title: const Text('بارکد را اسکن یا تایپ کنید')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('با بارکدخوان USB اسکن کنید، یا کد را تایپ کنید و Enter بزنید'),
                const SizedBox(height: 12),
                TextField(
                  controller: _wc,
                  autofocus: true,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  onSubmitted: (v) {
                    final t = en(v).trim();
                    if (t.isNotEmpty) {
                      done = true;
                      Navigator.pop(context, t);
                    }
                  },
                ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Platform.isWindows ? _winScan() : Scaffold(
        appBar: AppBar(title: const Text('بارکد را داخل کادر بگیرید'), actions: [
          IconButton(
            icon: Icon(torch ? Icons.flash_on : Icons.flash_off),
            onPressed: () async {
              await ctrl?.toggleFlash();
              final f = await ctrl?.getFlashStatus();
              setState(() => torch = f ?? false);
            },
          ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton.tonalIcon(onPressed: typeCode, icon: const Icon(Icons.keyboard), label: const Text('تایپ دستی کد')),
          ),
        ),
        body: QRView(
          key: qrKey,
          onQRViewCreated: created,
          overlay: QrScannerOverlayShape(borderColor: Colors.white, borderWidth: 6, cutOutWidth: 320, cutOutHeight: 180, overlayColor: const Color(0x99000000)),
        ),
      );
}

// ---------------- Edit product ----------------
class EditPage extends StatefulWidget {
  final Product? product;
  final String barcode;
  const EditPage({super.key, this.product, this.barcode = ''});
  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late final nameC = TextEditingController(text: widget.product?.name ?? '');
  late final codeC = TextEditingController(text: fa(widget.product?.code ?? ''));
  late final barC = TextEditingController(text: widget.product?.barcode ?? widget.barcode);
  late final buyC = TextEditingController(text: widget.product == null || widget.product!.buy == 0 ? '' : fa('${widget.product!.buy}'));
  late final profC = TextEditingController(text: fa((widget.product?.profit ?? 20).toString().replaceAll(RegExp(r'\.0$'), '')));
  late final sellC = TextEditingController(text: widget.product == null ? '' : fa('${widget.product!.sell}'));
  late final sell2C = TextEditingController(text: widget.product == null || widget.product!.sell2 == 0 ? '' : fa('${widget.product!.sell2}'));
  late final qtyC = TextEditingController(text: fa('${widget.product?.qty ?? 0}'));
  late final catC = TextEditingController(text: widget.product?.cat ?? '');
  String? photo;

  @override
  void initState() {
    super.initState();
    photo = widget.product?.photo;
  }

  void calc() {
    final buy = pInt(buyC.text);
    if (buy > 0) sellC.text = fa('${round100(buy * (1 + pDbl(profC.text) / 100))}');
  }

  Future<void> pick(ImageSource s) async {
    final n = await pickPhoto(s);
    if (n != null) setState(() => photo = n);
  }

  Future<void> scanBar() async {
    final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (c != null) setState(() => barC.text = c);
  }

  Future<void> save() async {
    final name = nameC.text.trim();
    if (name.isEmpty) {
      snack(context, 'اسم کالا را بنویسید');
      return;
    }
    final buy = pInt(buyC.text), sell = pInt(sellC.text);
    final bc = barC.text.trim();
    final dup = bc.isEmpty ? null : items.where((e) => e.barcode == bc && e.id != widget.product?.id).firstOrNull;
    if (dup != null) {
      snack(context, 'این بارکد قبلاً برای «${dup.name}» ثبت شده');
      return;
    }
    var p = widget.product;
    final isNew = p == null;
    final changed = isNew || p.sell != sell || p.buy != buy;
    p ??= Product(id: '${DateTime.now().millisecondsSinceEpoch}');
    p..name = name..code = en(codeC.text).trim()..barcode = barC.text.trim()..buy = buy..sell = sell..sell2 = pInt(sell2C.text)..qty = pInt(qtyC.text)..cat = catC.text.trim()..profit = pDbl(profC.text)..photo = photo;
    if (changed) p.record();
    if (isNew) items.add(p);
    await saveDb();
    if (mounted) Navigator.pop(context);
  }

  Future<void> del() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(title: const Text('حذف کالا؟'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('خیر')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
      ]),
    );
    if (ok == true) {
      items.remove(widget.product);
      await saveDb();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = photo == null ? null : File('${docDir.path}/photos/$photo');
    final hist = widget.product?.hist.reversed.take(10).toList() ?? [];
    const bd = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: Text(widget.product == null ? 'کالای جدید' : 'ویرایش کالا'), actions: [
        if (widget.product != null) IconButton(icon: const Icon(Icons.delete_outline), onPressed: del),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Center(
          child: Container(
            width: 160, height: 160,
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(8)),
            child: (f != null && f.existsSync()) ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(f, fit: BoxFit.cover)) : const Icon(Icons.image_outlined, size: 60, color: Colors.grey),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(onPressed: () => pick(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('عکس بگیر')),
          TextButton.icon(onPressed: () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('از گالری')),
        ]),
        const SizedBox(height: 8),
        TextField(controller: nameC, decoration: InputDecoration(labelText: 'نام کالا', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: codeC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'کد (عدد زیر بارکد)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: barC, decoration: InputDecoration(labelText: 'بارکد', border: bd, filled: true, fillColor: cFill, suffixIcon: IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: scanBar))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: buyC, keyboardType: TextInputType.number, onChanged: (_) => calc(), decoration: InputDecoration(labelText: 'قیمت خرید (تومان)', border: bd, filled: true, fillColor: cFill))),
          const SizedBox(width: 8),
          SizedBox(width: 100, child: TextField(controller: profC, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => calc(), decoration: InputDecoration(labelText: 'سود ٪', border: bd, filled: true, fillColor: cFill))),
        ]),
        const SizedBox(height: 12),
        TextField(controller: sellC, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold), decoration: InputDecoration(labelText: 'قیمت فروش (تومان)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: sell2C, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'قیمت عمده (اختیاری)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: qtyC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'موجودی (تعداد)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: catC, decoration: InputDecoration(labelText: 'دسته‌بندی (اختیاری)', border: bd, filled: true, fillColor: cFill)),
        Wrap(spacing: 6, children: [for (final c in items.map((p) => p.cat).where((c) => c.isNotEmpty).toSet()) ActionChip(label: Text(c), onPressed: () => setState(() => catC.text = c))]),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Padding(padding: EdgeInsets.all(10), child: Text('ذخیره', style: TextStyle(fontSize: 18)))),
        if (hist.isNotEmpty) ...[
          const Divider(height: 32),
          const Text('تاریخچه‌ی قیمت فروش', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final h in hist) ListTile(dense: true, title: Text('${money(h['s'])} تومان'), trailing: Text(shamsi(DateTime.parse(h['d'])))),
        ],
      ]),
    );
  }
}

// ---------------- Pick product ----------------
class PickPage extends StatefulWidget {
  const PickPage({super.key});
  @override
  State<PickPage> createState() => _PickState();
}

class _PickState extends State<PickPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final k = norm(q);
    final l = items.where((p) => k.isEmpty || norm(p.name).contains(k) || p.code.contains(k)).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(autofocus: true, style: const TextStyle(color: Colors.white), cursorColor: Colors.white, decoration: const InputDecoration(hintText: 'جست‌وجوی کالا', hintStyle: TextStyle(color: Colors.white70), border: InputBorder.none), onChanged: (v) => setState(() => q = v)),
      ),
      body: ListView(children: [
        for (final p in l)
          ListTile(title: Text(p.name), subtitle: Text('موجودی: ${fa('${p.qty}')}'), trailing: Text(money(p.sell), style: const TextStyle(fontWeight: FontWeight.bold)), onTap: () => Navigator.pop(context, p)),
      ]),
    );
  }
}

class MultiPickPage extends StatefulWidget {
  const MultiPickPage({super.key});
  @override
  State<MultiPickPage> createState() => _MultiPickState();
}

class _MultiPickState extends State<MultiPickPage> {
  String q = '';
  final ids = <String>{};
  List<Product> get list {
    final k = norm(q);
    return items.where((p) => k.isEmpty || norm(p.name).contains(k) || p.code.contains(k)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = list;
    return Scaffold(
      appBar: AppBar(
        title: TextField(style: const TextStyle(color: Colors.white), cursorColor: Colors.white, decoration: const InputDecoration(hintText: 'جست‌وجو', hintStyle: TextStyle(color: Colors.white70), border: InputBorder.none), onChanged: (v) => setState(() => q = v)),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              if (l.every((p) => ids.contains(p.id))) {
                ids.removeAll(l.map((p) => p.id));
              } else {
                ids.addAll(l.map((p) => p.id));
              }
            }),
            child: const Text('همه', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(children: [
        for (final p in l)
          CheckboxListTile(
            value: ids.contains(p.id),
            onChanged: (v) => setState(() {
              if (v == true) {
                ids.add(p.id);
              } else {
                ids.remove(p.id);
              }
            }),
            title: Text(p.name),
            subtitle: Text('${money(p.sell)} تومان'),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton(onPressed: ids.isEmpty ? null : () => Navigator.pop(context, ids), child: Text('ادامه (${fa('${ids.length}')} کالا)')),
        ),
      ),
    );
  }
}

// ---------------- Sale ----------------
class SalePage extends StatefulWidget {
  final Invoice? edit;
  const SalePage({super.key, this.edit});
  @override
  State<SalePage> createState() => _SaleState();
}

class _SaleState extends State<SalePage> {
  final lines = <Map<String, dynamic>>[];
  final custC = TextEditingController(), phoneC = TextEditingController(), discC = TextEditingController(), paidC = TextEditingController();
  String pay = 'cash';
  bool busy = false;
  String? custId;
  bool wholesale = false;
  late final Map<String, int> held = () {
    final m = <String, int>{};
    final e = widget.edit;
    if (e != null) {
      for (final l in e.lines) {
        final k = '${l['id']}';
        m[k] = (m[k] ?? 0) + ((l['dq'] ?? l['q']) as int);
      }
    }
    return m;
  }();
  int avail(Product p) => p.qty + (held[p.id] ?? 0);
  int priceOf(Product p) => (wholesale && p.sell2 > 0) ? p.sell2 : p.sell;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      for (final l in e.lines) {
        lines.add({'id': l['id'], 'name': l['name'], 'q': l['q'], 'p': l['p'], 'b': l['b'] ?? 0});
      }
      custC.text = e.customer;
      phoneC.text = e.phone;
      custId = e.cid.isEmpty ? null : e.cid;
      discC.text = e.discount > 0 ? fa('${e.discount}') : '';
      pay = e.pay;
      if (e.pay == 'credit' && e.paid > 0) paidC.text = fa('${e.paid}');
    }
  }

  void setWholesale(bool v) {
    setState(() {
      wholesale = v;
      for (final l in lines) {
        final p = prod(l['id']);
        if (p == null || p.sell2 <= 0) continue;
        if (l['p'] == (v ? p.sell : p.sell2)) l['p'] = v ? p.sell2 : p.sell;
      }
    });
  }
  int get sum => lines.fold<int>(0, (a, l) => a + (l['q'] as int) * (l['p'] as int));
  int get disc => pInt(discC.text) > sum ? sum : pInt(discC.text);
  int get total => sum - disc;
  int get profitNow => lines.fold<int>(0, (a, l) {
        final b = (l['b'] ?? 0) as int;
        return b > 0 ? a + ((l['p'] as int) - b) * (l['q'] as int) : a;
      }) - disc;

  void add(Product p) {
    final i = lines.indexWhere((l) => l['id'] == p.id);
    if ((i >= 0 ? lines[i]['q'] as int : 0) + 1 > avail(p)) {
      snack(context, 'موجودی «${p.name}» فقط ${fa('${avail(p)}')} عدد است؛ اول موجودی را اصلاح کنید');
      return;
    }
    if (i >= 0) {
      lines[i]['q'] = (lines[i]['q'] as int) + 1;
    } else {
      lines.add({'id': p.id, 'name': p.name, 'q': 1, 'p': priceOf(p), 'b': p.buy});
    }
    setState(() {});
  }

  Future<void> scan() async {
    final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (c == null || !mounted) return;
    final p = items.where((e) => e.barcode == c || (e.code.isNotEmpty && e.code == en(c))).firstOrNull;
    if (p == null) {
      snack(context, 'این بارکد ثبت نشده است');
    } else {
      add(p);
    }
  }

  Future<void> pickItem() async {
    final p = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const PickPage()));
    if (p != null) add(p);
  }

  void editPrice(int i) {
    final c = TextEditingController(text: fa('${lines[i]['p']}'));
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('قیمت واحد در این فاکتور'),
        content: TextField(controller: c, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(onPressed: () { setState(() => lines[i]['p'] = pInt(c.text)); Navigator.pop(context); }, child: const Text('تأیید')),
        ],
      ),
    );
  }

  Future<void> pickCust() async {
    final c = await Navigator.push<Customer>(context, MaterialPageRoute(builder: (_) => const CustomersPage(pick: true)));
    if (c != null) setState(() {
      custC.text = c.name;
      phoneC.text = c.phone;
      custId = c.id;
    });
  }

  Future<void> finish() async {
    if (lines.isEmpty || busy) return;
    if (profitNow < 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('فروش با ضرر'),
          content: Text('با این قیمت/تخفیف ${money(-profitNow)} تومان ضرر می\u200cکنید. ثبت شود؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('برگرد')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ثبت کن')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    if (pay == 'credit' && custC.text.trim().isEmpty) {
      snack(context, 'برای فروش نسیه نام مشتری را بنویسید');
      return;
    }
    for (final l in lines) {
      final sp = prod(l['id']);
      if (sp != null && (l['q'] as int) > avail(sp)) {
        snack(context, 'موجودی «${l['name']}» فقط ${fa('${avail(sp)}')} عدد است');
        return;
      }
    }
    final cn0 = custC.text.trim();
    Customer? cust;
    if (cn0.isNotEmpty) {
      if (custId != null) cust = customers.where((c) => c.id == custId).firstOrNull;
      if (cust == null) {
        final m = customers.where((c) => hn(c.name) == hn(cn0)).toList();
        if (m.length > 1) {
          snack(context, 'چند مشتری با این نام هست؛ با دکمه‌ی جست‌وجوی مشتری یکی را انتخاب کنید');
          return;
        }
        if (m.length == 1) cust = m.first;
      }
    }
    busy = true;
    final old = widget.edit;
    if (old != null) {
      for (final ol in old.lines) {
        final op = prod(ol['id']);
        if (op != null) op.qty += ((ol['dq'] ?? ol['q']) as int);
      }
    }
    final inv = Invoice(
      no: old?.no ?? st.nextNo, date: old?.date ?? DateTime.now(), customer: custC.text.trim(), phone: phoneC.text.trim(), cid: cust?.id ?? '', discount: disc,
      pay: pay, paid: pay == 'credit' ? (pInt(paidC.text) > total ? total : pInt(paidC.text)) : total,
      lines: lines.map((l) => Map<String, dynamic>.from(l)).toList(),
    );
    if (old == null) st.nextNo++;
    for (final l in inv.lines) {
      final p = prod(l['id']);
      if (p != null) {
        final q = l['q'] as int;
        final d = p.qty <= 0 ? 0 : (q > p.qty ? p.qty : q);
        p.qty -= d;
        l['dq'] = d;
      }
    }
    final cn = inv.customer;
    if (cn.isNotEmpty) {
      final ex = cust;
      if (ex == null) {
        final nc = Customer(id: '${DateTime.now().millisecondsSinceEpoch}', name: cn, phone: inv.phone);
        customers.add(nc);
        inv.cid = nc.id;
      } else if (ex.phone.isEmpty && inv.phone.isNotEmpty) {
        ex.phone = inv.phone;
      }
      await saveCust();
    }
    if (old != null) {
      old
        ..lines = inv.lines
        ..customer = inv.customer
        ..phone = inv.phone
        ..cid = inv.cid
        ..discount = inv.discount
        ..pay = inv.pay
        ..paid = inv.paid;
    } else {
      invoices.add(inv);
    }
    await saveDb();
    await saveSt();
    await saveInv();
    if (!mounted) return;
    if (old != null) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => InvoicePage(inv)));
    }
  }

  @override
  Widget build(BuildContext context) {
    const bd = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? 'فروش جدید' : 'ویرایش فاکتور ${fa('${widget.edit!.no}')}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: FilledButton.icon(onPressed: scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن بارکد'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.tonalIcon(onPressed: pickItem, icon: const Icon(Icons.search), label: const Text('انتخاب از لیست'))),
          ]),
        ),
        Expanded(
          child: lines.isEmpty
              ? const Center(child: Text('کالایی اضافه نشده'))
              : ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (_, i) {
                    final l = lines[i];
                    final p = prod(l['id']);
                    final over = p != null && (l['q'] as int) > avail(p);
                    return Card(
                      child: ListTile(
                        title: Text(l['name']),
                        subtitle: Wrap(spacing: 8, children: [
                          InkWell(onTap: () => editPrice(i), child: Text('${money(l['p'])} ✎', style: TextStyle(color: purple, fontWeight: FontWeight.bold))),
                          if (over) Text('موجودی فقط ${fa('${avail(p)}')}', style: const TextStyle(color: Colors.red)),
                          if (((l['b'] ?? 0) as int) > 0 && (l['p'] as int) < (l['b'] as int)) const Text('زیر قیمت خرید!', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                        ]),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => setState(() { if ((l['q'] as int) > 1) { l['q'] = (l['q'] as int) - 1; } else { lines.removeAt(i); } })),
                          Text(fa('${l['q']}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () { if (p != null && (l['q'] as int) + 1 > avail(p)) { snack(context, 'موجودی فقط ${fa('${avail(p)}')} عدد است'); } else { setState(() => l['q'] = (l['q'] as int) + 1); } }),
                          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => setState(() => lines.removeAt(i))),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        Flexible(child: SingleChildScrollView(child: Container(
          color: cFill,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (items.any((p) => p.sell2 > 0)) SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('فروش عمده (قیمت عمده‌ی کالاها)'), value: wholesale, onChanged: setWholesale),
              Row(children: [
                Expanded(child: TextField(controller: custC, onChanged: (_) => custId = null, decoration: InputDecoration(labelText: 'نام مشتری', border: bd, isDense: true, suffixIcon: IconButton(icon: const Icon(Icons.person_search), onPressed: pickCust)))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: phoneC, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'تلفن', border: bd, isDense: true))),
              ]),
              const SizedBox(height: 8),
              TextField(controller: discC, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'تخفیف (تومان)', border: bd, isDense: true)),
              const SizedBox(height: 8),
              Row(children: [
                for (final e in const {'cash': 'نقد', 'card': 'کارت', 'credit': 'نسیه'}.entries)
                  Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: ChoiceChip(label: Text(e.value), selected: pay == e.key, onSelected: (_) => setState(() => pay = e.key))),
              ]),
              if (pay == 'credit') ...[
                const SizedBox(height: 8),
                TextField(controller: paidC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'پیش‌پرداخت (اختیاری)', border: bd, isDense: true)),
              ],
              const SizedBox(height: 8),
              if (lines.isNotEmpty && profitNow < 0) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('⚠️ با این قیمت/تخفیف ${money(-profitNow)} تومان ضرر می\u200cکنید', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
              Row(children: [
                Expanded(child: Text('جمع: ${money(total)} تومان', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                FilledButton(onPressed: lines.isEmpty ? null : finish, child: Text(widget.edit == null ? 'ثبت فاکتور' : 'ذخیره تغییرات')),
              ]),
            ]),
          ),
        ))),
      ]),
    );
  }
}

// ---------------- Invoice ----------------
class InvoiceView extends StatelessWidget {
  final Invoice inv;
  const InvoiceView(this.inv, {super.key});
  Widget row(List<String> c, {bool head = false}) {
    const fl = [1, 5, 2, 3, 3];
    return Container(
      color: head ? const Color(0xFFEBDDF3) : null,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: head ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFDDDDDD)))),
      child: Row(children: [for (var i = 0; i < 5; i++) Expanded(flex: fl[i], child: Text(c[i], textAlign: i == 1 ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: head ? FontWeight.bold : FontWeight.normal)))]),
    );
  }

  List<String> lineRow(int i) {
    final l = inv.lines[i];
    final r = (l['rq'] ?? 0) as int;
    final n = netQ(l);
    return [fa('${i + 1}'), '${l['name']}${r > 0 ? '\n(${fa('$r')} عدد برگشت خورده)' : ''}', fa('$n'), money(l['p']), money(n * (l['p'] as int))];
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.black87, fontSize: 13),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (st.logo != null) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: logoImg(70)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(st.shop, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: brand)),
                if (st.phone.isNotEmpty) Text('تلفن: ${fa(st.phone)}'),
                if (st.address.isNotEmpty) Text(st.address),
              ])),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('فاکتور فروش', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                Text('شماره: ${fa('${inv.no}')}'),
                Text('تاریخ: ${shamsi(inv.date)}'),
              ]),
            ]),
            Divider(height: 20, thickness: 2, color: brand),
            if (inv.customer.isNotEmpty || inv.phone.isNotEmpty)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('خریدار: ${inv.customer}${inv.phone.isNotEmpty ? '   تلفن: ${fa(inv.phone)}' : ''}')),
            row(['ردیف', 'شرح کالا', 'تعداد', 'قیمت واحد', 'مبلغ'], head: true),
            for (var i = 0; i < inv.lines.length; i++) row(lineRow(i)),
            const SizedBox(height: 10),
            Align(alignment: AlignmentDirectional.centerEnd, child: Text('جمع کل: ${money(inv.sum)} تومان')),
            if (inv.discount > 0) Align(alignment: AlignmentDirectional.centerEnd, child: Text('تخفیف: ${money(inv.discount)} تومان')),
            if (inv.rets.isNotEmpty) Align(alignment: AlignmentDirectional.centerEnd, child: Text('مبلغ\u200cها پس از برگشت کالا (${money(inv.retTotal)} تومان) حساب شده\u200cاند', style: const TextStyle(fontSize: 11, color: Colors.black54))),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(8)),
              child: Text('مبلغ قابل پرداخت: ${money(inv.total)} تومان', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 8),
            Text('نحوه‌ی پرداخت: ${inv.pay == 'cash' ? 'نقد' : inv.pay == 'card' ? 'کارت' : 'نسیه'}${inv.pay == 'credit' ? ' — پرداخت‌شده: ${money(inv.paid)} • مانده: ${money(inv.total - inv.paid)} تومان' : ''}'),
            if (inv.voided) const Padding(padding: EdgeInsets.only(top: 8), child: Text('این فاکتور باطل شده است', textAlign: TextAlign.center, style: TextStyle(color: Colors.red, fontSize: 18, fontWeight: FontWeight.bold))),
            const SizedBox(height: 18),
            Row(children: const [
              Expanded(child: Text('مهر و امضای فروشنده', textAlign: TextAlign.center, style: TextStyle(fontSize: 11))),
              Expanded(child: Text('امضای خریدار', textAlign: TextAlign.center, style: TextStyle(fontSize: 11))),
            ]),
            const SizedBox(height: 40),
            if (st.footer.isNotEmpty) Text(st.footer, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ]),
        ),
      ),
    );
  }
}

class InvoicePage extends StatefulWidget {
  final Invoice inv;
  const InvoicePage(this.inv, {super.key});
  @override
  State<InvoicePage> createState() => _InvState();
}

class _InvState extends State<InvoicePage> {
  final key = GlobalKey();

  Future<Uint8List> makePdf() => pdfOfKeys([key]);

  Future<void> editInv() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => SalePage(edit: widget.inv)));
    if (mounted) setState(() {});
  }

  Future<void> returnItems() async {
    final inv = widget.inv;
    final rq = <int, int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) {
          final amt = inv.refundFor(rq);
          final dRed = inv.debtPart(amt);
          return AlertDialog(
            title: const Text('برگشت جزئی کالا'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(shrinkWrap: true, children: [
                for (var i = 0; i < inv.lines.length; i++)
                  if (netQ(inv.lines[i]) > 0)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${inv.lines[i]['name']}'),
                      subtitle: Text('${fa('${netQ(inv.lines[i])}')} عدد × ${money(inv.lines[i]['p'])}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => set(() { final c = rq[i] ?? 0; if (c > 0) rq[i] = c - 1; })),
                        Text(fa('${rq[i] ?? 0}'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => set(() { final c = rq[i] ?? 0; if (c < netQ(inv.lines[i])) rq[i] = c + 1; })),
                      ]),
                    ),
                const Divider(),
                Text('ارزش برگشتی: ${money(amt)} تومان'),
                if (dRed > 0) Text('از بدهی مشتری کم می\u200cشود: ${money(dRed)} تومان'),
                if (amt - dRed > 0) Text('باید به مشتری پس بدهید: ${money(amt - dRed)} تومان', style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
              FilledButton(onPressed: rq.values.any((q) => q > 0) ? () => Navigator.pop(ctx, true) : null, child: const Text('ثبت برگشت')),
            ],
          );
        },
      ),
    );
    if (ok != true || inv.voided) return;
    inv.applyReturn(rq);
    await saveDb();
    await saveInv();
    if (mounted) setState(() {});
  }

  Future<void> voidIt() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ابطال فاکتور؟'),
        content: const Text('کالاها به موجودی برمی‌گردند و فاکتور از گزارش‌ها و بدهی‌ها حذف می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('خیر')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ابطال')),
        ],
      ),
    );
    if (ok != true || widget.inv.voided) return;
    for (final l in widget.inv.lines) {
      final p = prod(l['id']);
      if (p != null) p.qty += ((l['dq'] ?? l['q']) as int);
    }
    widget.inv.voided = true;
    await saveDb();
    await saveInv();
    if (mounted) setState(() {});
  }

  Future<void> savePdf() async {
    final bytes = await makePdf();
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'invoice-${widget.inv.no}');
  }

  Future<void> sharePdf() async {
    final bytes = await makePdf();
    await xSharePdf(bytes: bytes, filename: 'invoice-${widget.inv.no}.pdf');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('فاکتور ${fa('${widget.inv.no}')}'), actions: [
          if (widget.inv.debt > 0) IconButton(tooltip: 'ثبت پرداخت', icon: const Icon(Icons.payments), onPressed: () async { await payDialog(context, widget.inv); if (mounted) setState(() {}); }),
          if (!widget.inv.voided && widget.inv.rets.isEmpty) IconButton(tooltip: 'ویرایش فاکتور', icon: const Icon(Icons.edit_note), onPressed: editInv),
          if (!widget.inv.voided && widget.inv.lines.any((l) => netQ(l) > 0)) IconButton(tooltip: 'برگشت جزئی کالا', icon: const Icon(Icons.assignment_return), onPressed: returnItems),
          if (!widget.inv.voided) IconButton(tooltip: 'ابطال فاکتور', icon: const Icon(Icons.undo), onPressed: voidIt),
        ]),
        body: SingleChildScrollView(padding: const EdgeInsets.all(8), child: RepaintBoundary(key: key, child: InvoiceView(widget.inv))),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => guard(context, savePdf), icon: const Icon(Icons.picture_as_pdf), label: const Text('ذخیره PDF'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, sharePdf), icon: const Icon(Icons.share), label: const Text('ارسال'))),
            ]),
          ),
        ),
      );
}

class InvoicesPage extends StatefulWidget {
  const InvoicesPage({super.key});
  @override
  State<InvoicesPage> createState() => _InvListState();
}

class _InvListState extends State<InvoicesPage> {
  @override
  Widget build(BuildContext context) {
    final l = invoices.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('فاکتورها')),
      body: l.isEmpty
          ? const Center(child: Text('هنوز فاکتوری صادر نشده'))
          : ListView(children: [
              for (final v in l)
                Card(
                  child: ListTile(
                    title: Text('فاکتور ${fa('${v.no}')}${v.customer.isNotEmpty ? ' — ${v.customer}' : ''}'),
                    subtitle: Text('${shamsi(v.date)}${v.voided ? ' • باطل' : ''}${v.debt > 0 ? ' • مانده ${money(v.debt)}' : ''}', style: TextStyle(color: v.voided ? Colors.red : (v.debt > 0 ? Colors.orange.shade800 : null))),
                    trailing: Text('${money(v.total)} تومان', style: TextStyle(fontWeight: FontWeight.bold, decoration: v.voided ? TextDecoration.lineThrough : null)),
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(v)));
                      setState(() {});
                    },
                  ),
                ),
            ]),
    );
  }
}

// ---------------- Settings ----------------
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  late final shopC = TextEditingController(text: st.shop);
  late final phoneC = TextEditingController(text: st.phone);
  late final addrC = TextEditingController(text: st.address);
  late final footC = TextEditingController(text: st.footer);
  late final lowC = TextEditingController(text: fa('${st.low}'));
  late final noC = TextEditingController(text: fa('${st.nextNo}'));
  String? logo;
  @override
  void initState() {
    super.initState();
    logo = st.logo;
  }

  Future<void> setPin() async {
    final a = TextEditingController(), b = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('رمز جدید (حداقل ۴ کاراکتر)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'رمز')),
          TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'تکرار رمز')),
          const Text('بهتر است رمز از حروف انگلیسی و عدد باشد. اگر رمز را فراموش کنید، فقط با پاک کردن برنامه و بازگردانی یک پشتیبانِ قدیمی (بدون رمز) می‌توانید وارد شوید. پس پشتیبان بگیرید.', style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ذخیره')),
        ],
      ),
    );
    if (ok != true) return;
    final p = en(a.text);
    if (p.length < 4 || p != en(b.text)) {
      if (mounted) snack(context, 'رمز باید حداقل ۴ کاراکتر و در هر دو کادر یکسان باشد');
      return;
    }
    st.pin = hashPin(p);
    await saveSt();
    if (mounted) setState(() {});
  }

  Future<void> clearPin() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('رمز فعلی را وارد کنید'),
        content: TextField(controller: c, obscureText: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('خاموش کردن')),
        ],
      ),
    );
    if (ok == true) {
      if (hashPin(en(c.text)) == st.pin) {
        st.pin = null;
        await saveSt();
      } else if (mounted) {
        snack(context, 'رمز اشتباه است');
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> backup() async {
    final ar = Archive();
    for (final n in dataFiles) {
      final f = _f(n);
      if (await f.exists()) {
        final b = await f.readAsBytes();
        ar.addFile(ArchiveFile(n, b.length, b));
      }
    }
    for (final e in Directory('${docDir.path}/photos').listSync()) {
      if (e is File) {
        final b = await e.readAsBytes();
        ar.addFile(ArchiveFile('photos/${e.uri.pathSegments.last}', b.length, b));
      }
    }
    final data = ZipEncoder().encode(ar);
    if (data == null) return;
    final tmp = await getTemporaryDirectory();
    final j = Jalali.now();
    final path = '${tmp.path}/asia-backup-${j.year}-${j.month}-${j.day}.zip';
    await File(path).writeAsBytes(data);
    st.lastBackup = DateTime.now().toIso8601String();
    await saveSt();
    await xShareFiles([XFile(path)], text: 'پشتیبان لیست قیمت');
    if (mounted) setState(() {});
  }

  Future<void> sendLog() async {
    final f = File('${docDir.path}/errors.log');
    if (!await f.exists() || await f.length() == 0) {
      if (mounted) snack(context, 'تا حالا خطایی ثبت نشده است');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final out = File('${tmp.path}/asia-errors.txt');
    await out.writeAsString('asia_prices $appVer | ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n\n${await f.readAsString()}');
    await xShareFiles([XFile(out.path)], text: 'گزارش خطای برنامه آسیا');
  }

  Future<void> restore() async {
    final x = await openFile();
    if (x == null) return;
    try {
      final ar = ZipDecoder().decodeBytes(await x.readAsBytes());
      if (!ar.files.any((f) => f.name == 'products.json' || f.name == 'invoices.json')) {
        if (mounted) snack(context, 'این فایل، پشتیبان این برنامه نیست');
        return;
      }
      if (!mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('بازگردانی پشتیبان؟'),
          content: const Text('اطلاعات فعلی برنامه با اطلاعات فایل پشتیبان جایگزین می‌شود.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('بازگردانی')),
          ],
        ),
      );
      if (yes != true) return;
      for (final n in dataFiles) {
        for (final x in [n, '$n.bak', '$n.tmp']) {
          final old = _f(x);
          if (await old.exists()) await old.delete();
        }
      }
      for (final f in ar.files) {
        if (!f.isFile || f.name.contains('..')) continue;
        final ok = dataFiles.contains(f.name) || RegExp(r'^photos/[^/]+$').hasMatch(f.name);
        if (!ok) continue;
        final out = File('${docDir.path}/${f.name}');
        await out.parent.create(recursive: true);
        await out.writeAsBytes(f.content as List<int>);
      }
      await loadDb();
      if (mounted) {
        snack(context, 'بازگردانی انجام شد');
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) snack(context, 'خطا در خواندن فایل پشتیبان');
    }
  }

  Future<void> save() async {
    st.shop = shopC.text.trim();
    st.phone = en(phoneC.text).trim();
    st.address = addrC.text.trim();
    st.footer = footC.text.trim();
    st.low = pInt(lowC.text);
    st.nextNo = pInt(noC.text) == 0 ? st.nextNo : pInt(noC.text);
    st.logo = logo;
    await saveSt();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const bd = OutlineInputBorder();
    final f = logo == null ? null : File('${docDir.path}/photos/$logo');
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات فروشگاه')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const ThemeCard(),
        Card(child: ListTile(leading: const Icon(Icons.help_outline), title: const Text('راهنمای برنامه'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpPage())))),
        Card(child: ListTile(leading: const Icon(Icons.bug_report_outlined), title: const Text('ارسال گزارش خطا'), subtitle: const Text('اگر برنامه مشکل داشت، این فایل را برای پشتیبانی بفرستید'), onTap: sendLog)),
        Card(child: ListTile(leading: const Icon(Icons.lock_outline), title: const Text('قفل برنامه با رمز'), subtitle: Text(st.pin == null ? 'خاموش' : 'روشن'), trailing: Switch(value: st.pin != null, onChanged: (v) => v ? setPin() : clearPin()))),
        Center(
          child: Container(
            width: 110, height: 110,
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(8)),
            child: (f != null && f.existsSync()) ? Image.file(f, fit: BoxFit.contain) : const Icon(Icons.storefront, size: 50, color: Colors.grey),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(onPressed: () async { final n = await pickPhoto(ImageSource.gallery); if (n != null) setState(() => logo = n); }, icon: const Icon(Icons.image), label: const Text('انتخاب لوگو')),
          if (logo != null) TextButton(onPressed: () => setState(() => logo = null), child: const Text('حذف لوگو')),
        ]),
        const SizedBox(height: 8),
        TextField(controller: shopC, decoration: InputDecoration(labelText: 'نام فروشگاه', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: phoneC, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: 'تلفن', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: addrC, maxLines: 2, decoration: InputDecoration(labelText: 'آدرس', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: footC, decoration: InputDecoration(labelText: 'متن پایین فاکتور', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: lowC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'هشدار کم‌موجودی (تعداد)', border: bd, filled: true, fillColor: cFill))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: noC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'شماره‌ی فاکتور بعدی', border: bd, filled: true, fillColor: cFill))),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Padding(padding: EdgeInsets.all(10), child: Text('ذخیره', style: TextStyle(fontSize: 18)))),
        const Divider(height: 32),
        const Text('پشتیبان‌گیری', style: TextStyle(fontWeight: FontWeight.bold)),
        Text(st.lastBackup == null ? 'هنوز پشتیبان نگرفته‌اید' : 'آخرین پشتیبان: ${shamsi(DateTime.parse(st.lastBackup!))}'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.tonalIcon(onPressed: backup, icon: const Icon(Icons.upload_file), label: const Text('گرفتن پشتیبان'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.tonalIcon(onPressed: restore, icon: const Icon(Icons.restore), label: const Text('بازگردانی'))),
        ]),
      ]),
    );
  }
}


// ---------------- Stock in ----------------
class StockInPage extends StatefulWidget {
  const StockInPage({super.key});
  @override
  State<StockInPage> createState() => _StockInState();
}

class _StockInState extends State<StockInPage> {
  final log = <String>[];

  Future<void> scan() async {
    final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (c == null || !mounted) return;
    final p = items.where((e) => e.barcode == c || (e.code.isNotEmpty && e.code == en(c))).firstOrNull;
    if (p == null) {
      snack(context, 'این کالا ثبت نشده؛ اول از صفحه‌ی اصلی ثبتش کنید');
      return;
    }
    await receive(p);
  }

  Future<void> pick() async {
    final p = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const PickPage()));
    if (p != null) await receive(p);
  }

  Future<void> receive(Product p) async {
    final qC = TextEditingController(text: fa('1'));
    final bC = TextEditingController(text: p.buy == 0 ? '' : fa('${p.buy}'));
    var upd = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(p.name),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('موجودی فعلی: ${fa('${p.qty}')}'),
            TextField(controller: qC, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'تعداد ورودی')),
            TextField(controller: bC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'قیمت خرید جدید (تومان)')),
            CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: upd, onChanged: (v) => set(() => upd = v ?? true), title: const Text('قیمت فروش با درصد سود به‌روز شود')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ثبت ورود')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final n = pInt(qC.text);
    if (n <= 0) return;
    p.qty += n;
    final nb = pInt(bC.text);
    if (nb > 0 && nb != p.buy) {
      p.buy = nb;
      if (upd) p.sell = round100(nb * (1 + p.profit / 100));
      p.record();
    }
    await saveDb();
    setState(() => log.insert(0, '${p.name} — ${fa('+$n')} (موجودی: ${fa('${p.qty}')})'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ورود کالا به انبار')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: FilledButton.icon(onPressed: scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن بارکد'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.tonalIcon(onPressed: pick, icon: const Icon(Icons.search), label: const Text('انتخاب از لیست'))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final r = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const WholesalePage()));
                  if (r == true) setState(() => log.insert(0, 'ورود از فاکتور عمده‌فروش ثبت شد'));
                },
                icon: const Icon(Icons.document_scanner),
                label: const Text('اسکن فاکتور عمده‌فروش'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StocktakePage())),
                icon: const Icon(Icons.fact_check),
                label: const Text('انبارگردانی (شمارش موجودی)'),
              ),
            ),
          ),
          Expanded(
            child: log.isEmpty
                ? const Center(child: Text('کالا را اسکن کنید و تعداد ورودی را بزنید'))
                : ListView(children: [for (final t in log) Card(child: ListTile(leading: const Icon(Icons.check_circle, color: Colors.green), title: Text(t)))]),
          ),
        ]),
      );
}

// ---------------- Stocktake ----------------
class StocktakePage extends StatefulWidget {
  const StocktakePage({super.key});
  @override
  State<StocktakePage> createState() => _StocktakeState();
}

class _StocktakeState extends State<StocktakePage> {
  final counted = <String, int>{};

  Product? byCode(String c) => items.where((e) => e.barcode == c || (e.code.isNotEmpty && e.code == en(c))).firstOrNull;

  Future<void> scanLoop() async {
    while (mounted) {
      final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
      if (c == null || !mounted) return;
      final p = byCode(c);
      if (p == null) {
        snack(context, 'این کالا ثبت نشده؛ اول از صفحه\u200cی اصلی ثبتش کنید');
        return;
      }
      await count(p);
    }
  }

  Future<void> pick() async {
    final p = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const PickPage()));
    if (p != null) await count(p);
  }

  Future<void> count(Product p) async {
    final c = TextEditingController(text: counted.containsKey(p.id) ? fa('${counted[p.id]}') : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(p.name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('موجودی ثبت\u200cشده در برنامه: ${fa('${p.qty}')}'),
          TextField(controller: c, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'تعداد شمارش\u200cشده')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ثبت شمارش')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty || !mounted) return;
    setState(() {
      counted.remove(p.id);
      counted[p.id] = pInt(c.text);
    });
  }

  Future<void> apply() async {
    var changed = 0;
    for (final e in counted.entries) {
      final p = prod(e.key);
      if (p != null && p.qty != e.value) changed++;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('اعمال شمارش؟'),
        content: Text('موجودی ${fa('${counted.length}')} کالا با عدد شمارش\u200cشده جایگزین می\u200cشود (${fa('$changed')} مورد اختلاف دارد). کالاهایی که نشمرده\u200cاید تغییری نمی\u200cکنند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('خیر')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('اعمال')),
        ],
      ),
    );
    if (ok != true) return;
    for (final e in counted.entries) {
      final p = prod(e.key);
      if (p != null) p.qty = e.value;
    }
    await saveDb();
    if (!mounted) return;
    setState(() => counted.clear());
    snack(context, 'انبارگردانی ثبت شد');
  }

  @override
  Widget build(BuildContext context) {
    var lack = 0, over = 0, lackVal = 0;
    for (final e in counted.entries) {
      final p = prod(e.key);
      if (p == null) continue;
      final d = e.value - p.qty;
      if (d < 0) {
        lack += -d;
        lackVal += -d * p.buy;
      } else {
        over += d;
      }
    }
    final rows = counted.entries.toList().reversed.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('انبارگردانی')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton.icon(
            onPressed: counted.isEmpty ? null : apply,
            icon: const Icon(Icons.check),
            label: Text('اعمال شمارش روی موجودی (${fa('${counted.length}')} کالا)'),
          ),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: FilledButton.icon(onPressed: scanLoop, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن و شمارش'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.tonalIcon(onPressed: pick, icon: const Icon(Icons.search), label: const Text('انتخاب از لیست'))),
          ]),
        ),
        if (counted.isNotEmpty)
          Card(
            color: cTint,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text('کسری: ${fa('$lack')} عدد (ارزش خرید ${money(lackVal)} تومان) • اضافه: ${fa('$over')} عدد'),
            ),
          ),
        Expanded(
          child: counted.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('کالا را اسکن کنید و تعداد واقعیِ روی قفسه را بنویسید. بعد از هر ثبت، اسکنر دوباره باز می\u200cشود؛ با دکمه\u200cی برگشت از آن بیرون بیایید.', textAlign: TextAlign.center)))
              : ListView(children: [
                  for (final e in rows)
                    Builder(builder: (_) {
                      final p = prod(e.key);
                      if (p == null) return const SizedBox.shrink();
                      final d = e.value - p.qty;
                      return Card(
                        child: ListTile(
                          title: Text(p.name),
                          subtitle: Text('در برنامه: ${fa('${p.qty}')} • شمارش: ${fa('${e.value}')}'),
                          onTap: () => count(p),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(d == 0 ? '✓' : (d > 0 ? '+${fa('$d')}' : '-${fa('${-d}')}'), style: TextStyle(fontWeight: FontWeight.bold, color: d == 0 ? Colors.green : (d > 0 ? Colors.blue : Colors.red))),
                            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => counted.remove(e.key))),
                          ]),
                        ),
                      );
                    }),
                ]),
        ),
      ]),
    );
  }
}

// ---------------- Wholesale invoice scan ----------------
class WRow {
  String code, name, note;
  int qty, price;
  bool ok, use;
  WRow({this.code = '', this.name = '', this.note = '', this.qty = 0, this.price = 0, this.ok = true, this.use = true});
  Product? get match => code.isEmpty ? null : items.where((p) => p.code == code || (p.barcode.isNotEmpty && p.barcode == code)).firstOrNull;
}

class _Tok {
  final String t;
  final double x, y, h;
  _Tok(this.t, this.x, this.y, this.h);
}

List<WRow> parseWholesale(RecognizedText rt) {
  final angles = <double>[];
  for (final b in rt.blocks) {
    for (final l in b.lines) {
      final c = l.cornerPoints;
      if (c.length == 4) {
        final w = math.sqrt((c[1].x - c[0].x) * (c[1].x - c[0].x) + (c[1].y - c[0].y) * (c[1].y - c[0].y));
        final h = math.sqrt((c[3].x - c[0].x) * (c[3].x - c[0].x) + (c[3].y - c[0].y) * (c[3].y - c[0].y));
        if (h > 0 && w > 3 * h) angles.add(math.atan2(c[1].y - c[0].y, c[1].x - c[0].x));
      }
    }
  }
  angles.sort();
  final a = angles.isEmpty ? 0.0 : angles[angles.length ~/ 2];
  final toks = <_Tok>[];
  for (final b in rt.blocks) {
    for (final l in b.lines) {
      for (final e in l.elements) {
        var t = en(e.text).replaceAll(RegExp(r'[,،٬./\s]'), '');
        if (!RegExp(r'[0-9]').hasMatch(t)) continue;
        t = t.replaceAll(RegExp(r'[Oo]'), '0').replaceAll(RegExp(r'[lI|]'), '1');
        if (!RegExp(r'^[0-9]+$').hasMatch(t)) continue;
        final r = e.boundingBox;
        final cx = r.center.dx, cy = r.center.dy;
        toks.add(_Tok(t, cx * math.cos(a) + cy * math.sin(a), -cx * math.sin(a) + cy * math.cos(a), r.height));
      }
    }
  }
  if (toks.isEmpty) return [];
  final hs = toks.map((t) => t.h).toList()..sort();
  final thr = hs[hs.length ~/ 2] * 0.7;
  toks.sort((p, q) => p.y.compareTo(q.y));
  final groups = <List<_Tok>>[];
  var avg = 0.0;
  for (final t in toks) {
    if (groups.isEmpty || (t.y - avg).abs() > thr) {
      groups.add([t]);
      avg = t.y;
    } else {
      groups.last.add(t);
      avg = groups.last.fold<double>(0, (s, e) => s + e.y) / groups.last.length;
    }
  }
  final rows = <WRow>[];
  for (final g in groups) {
    if (g.length < 5) continue;
    g.sort((p, q) => q.x.compareTo(p.x));
    final n = g.length;
    final i = (g[0].t.length <= 3 && (int.tryParse(g[0].t) ?? 999) <= 300) ? 1 : 0;
    var q = int.tryParse(g[n - 3].t) ?? 0, pr = int.tryParse(g[n - 2].t) ?? 0;
    final tot = int.tryParse(g[n - 1].t) ?? 0;
    var ok = q > 0 && pr > 0 && q * pr == tot;
    var note = '';
    if (!ok && tot > 0) {
      if (pr > 0 && tot % pr == 0 && tot ~/ pr < 100000) {
        q = tot ~/ pr;
        note = 'تعداد از روی مبلغ اصلاح شد';
      } else if (q > 0 && tot % q == 0) {
        pr = tot ~/ q;
        note = 'قیمت از روی مبلغ اصلاح شد';
      } else {
        note = 'تعداد × قیمت با مبلغ نمی‌خواند';
      }
    }
    rows.add(WRow(code: g[i].t, qty: q, price: pr, ok: ok, note: note));
  }
  return rows;
}

class WholesalePage extends StatefulWidget {
  const WholesalePage({super.key});
  @override
  State<WholesalePage> createState() => _WholesaleState();
}

class _WholesaleState extends State<WholesalePage> {
  final rows = <WRow>[];
  bool busy = false, rial = true, updBuy = true, updSell = true;
  String? info;

  Future<void> pickPhoto(ImageSource src) async {
    if (Platform.isWindows) {
      setState(() => info = 'خواندن عکس فاکتور فقط روی گوشی ممکن است');
      return;
    }
    final x = await ImagePicker().pickImage(source: src, maxWidth: 2800, imageQuality: 92);
    if (x == null) return;
    setState(() {
      busy = true;
      info = null;
    });
    final rec = TextRecognizer();
    try {
      final res = await rec.processImage(InputImage.fromFilePath(x.path));
      final r = parseWholesale(res);
      if (!mounted) return;
      setState(() {
        rows.addAll(r);
        info = r.isEmpty ? 'ردیفی خوانده نشد. عکس را صاف‌تر، نزدیک‌تر و با نور بهتر بگیرید، یا ردیف‌ها را دستی اضافه کنید.' : 'ردیف‌های خوانده‌شده را با کاغذ مقایسه کنید.';
      });
    } catch (e, s) {
      logErr(e, s);
      if (mounted) setState(() => info = 'خواندن عکس ناموفق بود: $e');
    } finally {
      await rec.close();
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> edit(WRow r, {bool isNew = false}) async {
    final cC = TextEditingController(text: fa(r.code));
    final nC = TextEditingController(text: r.name);
    final qC = TextEditingController(text: r.qty == 0 ? '' : fa('${r.qty}'));
    final pC = TextEditingController(text: r.price == 0 ? '' : fa('${r.price}'));
    final act = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isNew ? 'ردیف جدید' : 'ویرایش ردیف'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: cC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'کد کالا')),
            TextField(controller: nC, decoration: const InputDecoration(labelText: 'نام (فقط برای کالای جدید)')),
            TextField(controller: qC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تعداد')),
            TextField(controller: pC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: rial ? 'قیمت واحد (ریال، مطابق فاکتور)' : 'قیمت واحد (تومان)')),
          ]),
        ),
        actions: [
          if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('حذف', style: TextStyle(color: Colors.red))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('ذخیره')),
        ],
      ),
    );
    if (act == null) return;
    setState(() {
      if (act == 'del') {
        rows.remove(r);
        return;
      }
      r.code = en(cC.text).trim();
      r.name = nC.text.trim();
      r.qty = pInt(qC.text);
      r.price = pInt(pC.text);
      r.ok = true;
      r.note = '';
      if (isNew) rows.add(r);
    });
  }

  int get sumQty => rows.where((r) => r.use).fold<int>(0, (a, r) => a + r.qty);
  int get sumAmt => rows.where((r) => r.use).fold<int>(0, (a, r) => a + r.qty * r.price);

  Future<void> apply() async {
    final use = rows.where((r) => r.use && r.qty > 0 && r.code.isNotEmpty).toList();
    if (use.isEmpty) {
      snack(context, 'ردیفی برای ثبت نیست');
      return;
    }
    for (final r in use) {
      if (r.match == null && r.name.isEmpty) {
        snack(context, 'برای کالای جدید با کد ${fa(r.code)} نام بنویسید (ردیف را لمس کنید)');
        return;
      }
    }
    var created = 0;
    for (final r in use) {
      final buy = rial ? r.price ~/ 10 : r.price;
      final p = r.match;
      if (p != null) {
        p.qty += r.qty;
        if (updBuy && buy > 0 && buy != p.buy) {
          p.buy = buy;
          if (updSell) p.sell = round100(buy * (1 + p.profit / 100));
          p.record();
        }
      } else {
        final np = Product(id: '${DateTime.now().millisecondsSinceEpoch}_$created', name: r.name, code: r.code, buy: buy, sell: buy > 0 ? round100(buy * 1.2) : 0, qty: r.qty);
        np.record();
        items.add(np);
        created++;
      }
    }
    await saveDb();
    if (!mounted) return;
    snack(context, '${fa('${use.length}')} ردیف ثبت شد${created > 0 ? ' (${fa('$created')} کالای جدید)' : ''}');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اسکن فاکتور عمده‌فروش')),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(8), children: [
            Text('از فاکتور کاغذی عکس صاف و واضح بگیرید (کل جدول داخل کادر، نور خوب). چند عکس پشت‌سرهم هم می‌شود. بعد از خواندن، همه‌چیز را بررسی کنید.', style: TextStyle(fontSize: 12, color: cSub)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: busy ? null : () => pickPhoto(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('دوربین'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.tonalIcon(onPressed: busy ? null : () => pickPhoto(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('گالری'))),
            ]),
            if (busy) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: LinearProgressIndicator()),
            if (info != null) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(info!, style: TextStyle(color: purple))),
            SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, value: rial, onChanged: (v) => setState(() => rial = v), title: const Text('مبالغ فاکتور ریال است (تقسیم بر ۱۰)')),
            SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, value: updBuy, onChanged: (v) => setState(() => updBuy = v), title: const Text('قیمت خرید کالاها به‌روز شود')),
            SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, value: updSell, onChanged: (v) => setState(() => updSell = v), title: const Text('قیمت فروش با درصد سود به‌روز شود')),
            for (final r in rows)
              Card(
                color: r.ok && r.match != null ? null : cWarn,
                child: ListTile(
                  leading: Checkbox(value: r.use, onChanged: (v) => setState(() => r.use = v ?? true)),
                  title: Text(r.match?.name ?? (r.name.isEmpty ? 'کالای جدید؛ نام را وارد کنید' : r.name)),
                  subtitle: Text('کد ${fa(r.code)} • ${fa('${r.qty}')} عدد × ${money(rial ? r.price ~/ 10 : r.price)} تومان${r.note.isEmpty ? '' : '\n${r.note}'}'),
                  trailing: Icon(r.match != null ? Icons.check_circle : Icons.fiber_new, color: r.match != null ? Colors.green : Colors.orange),
                  onTap: () => edit(r),
                ),
              ),
            TextButton.icon(onPressed: () => edit(WRow(), isNew: true), icon: const Icon(Icons.add), label: const Text('افزودن ردیف دستی')),
          ]),
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('جمع تعداد: ${fa('$sumQty')}   |   جمع مبلغ: ${money(sumAmt)} ${rial ? 'ریال' : 'تومان'}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: rows.isEmpty ? null : apply, child: const Text('تایید و افزودن به انبار'))),
          ]),
        ),
      ]),
    );
  }
}

// ---------------- Report ----------------
class ReportPage extends StatefulWidget {
  const ReportPage({super.key});
  @override
  State<ReportPage> createState() => _ReportState();
}

class _ReportState extends State<ReportPage> {
  int period = 0;
  DateTime? from() {
    final n = DateTime.now();
    final t = DateTime(n.year, n.month, n.day);
    if (period == 0) return t;
    if (period == 1) return t.subtract(const Duration(days: 6));
    if (period == 2) {
      final j = Jalali.fromDateTime(n);
      return Jalali(j.year, j.month, 1).toDateTime();
    }
    return null;
  }

  Widget box(String t, String v, Color c) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [Expanded(child: Text(t)), Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: c))]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = from();
    final l = invoices.where((v) => !v.voided && (f == null || !v.date.isBefore(f))).toList();
    final sales = l.fold<int>(0, (a, v) => a + v.total);
    final profit = l.fold<int>(0, (a, v) => a + v.profit);
    final debt = l.fold<int>(0, (a, v) => a + v.debt);
    final exp = expenses.where((e) => f == null || !e.date.isBefore(f)).fold<int>(0, (a, e) => a + e.amt);
    final sold = <String, int>{};
    for (final v in l) {
      for (final x in v.lines) {
        sold[x['name']] = (sold[x['name']] ?? 0) + netQ(x);
      }
    }
    final top = sold.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    const names = ['امروز', '۷ روز اخیر', 'این ماه', 'همه'];
    return Scaffold(
      appBar: AppBar(title: const Text('گزارش فروش')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Wrap(spacing: 8, children: [for (var i = 0; i < 4; i++) ChoiceChip(label: Text(names[i]), selected: period == i, onSelected: (_) => setState(() => period = i))]),
        const SizedBox(height: 8),
        box('تعداد فاکتور', fa('${l.length}'), cText),
        box('جمع فروش', '${money(sales)} تومان', purple),
        box('سود تقریبی', '${money(profit)} تومان', Colors.green.shade700),
        box('هزینه‌های مغازه', '${money(exp)} تومان', exp > 0 ? Colors.red : cText),
        box('سود خالص', '${money(profit - exp)} تومان', profit - exp < 0 ? Colors.red : Colors.green.shade700),
        box('مانده‌ی نسیه', '${money(debt)} تومان', debt > 0 ? Colors.red : cText),
        Padding(padding: EdgeInsets.fromLTRB(8, 4, 8, 0), child: Text('سود فقط برای کالاهایی حساب می‌شود که قیمت خرید دارند.', style: TextStyle(fontSize: 11, color: cSub))),
        const SizedBox(height: 6),
        Card(child: ListTile(leading: Icon(Icons.payments_outlined, color: purple), title: const Text('ثبت و مرور هزینه‌ها'), trailing: const Icon(Icons.chevron_left), onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesPage())); setState(() {}); })),
        Card(child: ListTile(leading: Icon(Icons.point_of_sale, color: purple), title: const Text('بستن صندوق روزانه'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CashClosePage())))),
        Card(child: ListTile(leading: Icon(Icons.list_alt, color: purple), title: const Text('لیست خرید (کم\u200cموجودها)'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShoppingListPage())))),
        Card(child: ListTile(leading: Icon(Icons.bar_chart, color: purple), title: const Text('فروش ماهانه (نمودار)'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MonthlyPage())))),
        Card(child: ListTile(leading: Icon(Icons.trending_up, color: purple), title: const Text('سود هر کالا'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfitPage())))),
        Card(child: ListTile(leading: Icon(Icons.inventory, color: purple), title: const Text('کالاهای راکد'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeadStockPage())))),
        if (top.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.fromLTRB(8, 14, 8, 4), child: Text('پرفروش‌ترین‌ها', style: TextStyle(fontWeight: FontWeight.bold))),
          for (final e in top.take(5)) Card(child: ListTile(dense: true, title: Text(e.key), trailing: Text('${fa('${e.value}')} عدد'))),
        ],
      ]),
    );
  }
}

// ---------------- Daily cash close ----------------
class CashClosePage extends StatefulWidget {
  const CashClosePage({super.key});
  @override
  State<CashClosePage> createState() => _CashCloseState();
}

class _CashCloseState extends State<CashClosePage> {
  DateTime day = DateTime.now();

  bool same(DateTime d) => d.year == day.year && d.month == day.month && d.day == day.day;
  bool sameIso(dynamic s) {
    final d = DateTime.tryParse('$s');
    return d != null && same(d);
  }

  Map<String, int> calc() {
    var cash = 0, card = 0, credit = 0, prepay = 0, debtIn = 0, refund = 0, retVal = 0, profit = 0, n = 0;
    for (final v in invoices) {
      if (v.voided) continue;
      final later = v.pays.fold<int>(0, (a, p) => a + ((p['a'] ?? 0) as int));
      final back = v.rets.fold<int>(0, (a, r) => a + ((r['cash'] ?? 0) as int));
      if (same(v.date)) {
        n++;
        profit += v.profit;
        final orig = v.total + v.retTotal;
        if (v.pay == 'card') {
          card += orig;
        } else if (v.pay == 'credit') {
          credit += orig;
          final p0 = v.paid - later + back;
          prepay += p0 > 0 ? p0 : 0;
        } else {
          cash += orig;
        }
      }
      for (final p in v.pays) {
        if (sameIso(p['d'])) debtIn += (p['a'] ?? 0) as int;
      }
      for (final r in v.rets) {
        if (sameIso(r['d'])) {
          refund += (r['cash'] ?? 0) as int;
          retVal += (r['amt'] ?? 0) as int;
        }
      }
    }
    return {'n': n, 'cash': cash, 'card': card, 'credit': credit, 'prepay': prepay, 'debtIn': debtIn, 'refund': refund, 'retVal': retVal, 'profit': profit};
  }

  int inTotal(Map<String, int> m) => m['cash']! + m['card']! + m['prepay']! + m['debtIn']! - m['refund']!;

  String summary(Map<String, int> m) => [
        'صندوق ${st.shop} — ${shamsi(day)}',
        'تعداد فاکتور: ${fa('${m['n']}')}',
        'فروش نقد: ${money(m['cash']!)}',
        'فروش کارت: ${money(m['card']!)}',
        'فروش نسیه: ${money(m['credit']!)} (پیش\u200cپرداخت ${money(m['prepay']!)})',
        'دریافت از بدهکاران: ${money(m['debtIn']!)}',
        'برگشت نقدی به مشتری: ${money(m['refund']!)}',
        'جمع دریافتی: ${money(inTotal(m))} تومان',
        'سود: ${money(m['profit']!)} تومان',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    final m = calc();
    final now = DateTime.now();
    final isToday = day.year == now.year && day.month == now.month && day.day == now.day;
    Widget row(String t, int v, {Color? c, bool bold = false}) => Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Expanded(child: Text(t)),
              Text('${money(v)} تومان', style: TextStyle(fontSize: bold ? 18 : 16, fontWeight: FontWeight.bold, color: c)),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('بستن صندوق روزانه'), actions: [
        IconButton(tooltip: 'ارسال خلاصه', icon: const Icon(Icons.share), onPressed: () => xShareText(summary(m))),
      ]),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => day = day.subtract(const Duration(days: 1)))),
          TextButton(onPressed: () => setState(() => day = DateTime.now()), child: Text(isToday ? 'امروز — ${shamsi(day)}' : shamsi(day), style: const TextStyle(fontSize: 18))),
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: isToday ? null : () => setState(() => day = day.add(const Duration(days: 1)))),
        ]),
        Card(child: ListTile(title: const Text('تعداد فاکتور'), trailing: Text(fa('${m['n']}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
        row('فروش نقد', m['cash']!),
        row('فروش کارت', m['card']!),
        row('فروش نسیه', m['credit']!),
        row('پیش\u200cپرداخت نسیه\u200cها', m['prepay']!),
        row('دریافت از بدهکاران', m['debtIn']!),
        row('برگشت نقدی به مشتری', m['refund']!, c: Colors.red),
        const Divider(),
        row('جمع دریافتی', inTotal(m), c: purple, bold: true),
        row('سود تقریبی', m['profit']!, c: Colors.green.shade700),
        Padding(padding: EdgeInsets.all(8), child: Text('جمع دریافتی = نقد + کارت + پیش\u200cپرداخت نسیه + دریافت بدهی − برگشت نقدی. سود فقط برای کالاهایی حساب می\u200cشود که قیمت خرید دارند.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

// ---------------- Shopping list ----------------
class ShoppingListPage extends StatefulWidget {
  const ShoppingListPage({super.key});
  @override
  State<ShoppingListPage> createState() => _ShopListState();
}

class _ShopListState extends State<ShoppingListPage> {
  final qtyOf = <String, int>{};
  final off = <String>{};
  final sold = <String, int>{};
  late final List<Product> low;

  @override
  void initState() {
    super.initState();
    final since = DateTime.now().subtract(const Duration(days: 30));
    for (final v in invoices) {
      if (v.voided || v.date.isBefore(since)) continue;
      for (final l in v.lines) {
        final k = '${l['id']}';
        sold[k] = (sold[k] ?? 0) + netQ(l);
      }
    }
    low = items.where((p) => p.low).toList()..sort((a, b) => a.name.compareTo(b.name));
    for (final p in low) {
      final want = st.low * 2 - p.qty;
      final s30 = (sold[p.id] ?? 0) - p.qty;
      final n = want > s30 ? want : s30;
      qtyOf[p.id] = n < 1 ? 1 : n;
    }
  }

  String text() {
    final sel = low.where((p) => !off.contains(p.id)).toList();
    final b = StringBuffer('لیست سفارش — ${st.shop}\n${shamsi(DateTime.now())}\n\n');
    for (var i = 0; i < sel.length; i++) {
      final p = sel[i];
      b.writeln('${fa('${i + 1}')}. ${p.name}${p.code.isNotEmpty ? ' (${p.code})' : ''} — ${fa('${qtyOf[p.id] ?? 1}')} عدد');
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final sel = low.where((p) => !off.contains(p.id)).length;
    return Scaffold(
      appBar: AppBar(title: const Text('لیست خرید')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton.icon(
            onPressed: sel == 0 ? null : () => xShareText(text()),
            icon: const Icon(Icons.send),
            label: Text('ارسال لیست (${fa('$sel')} قلم)'),
          ),
        ),
      ),
      body: low.isEmpty
          ? const Center(child: Text('کالای کم\u200cموجود ندارید 👌'))
          : ListView(children: [
              Padding(padding: EdgeInsets.fromLTRB(12, 8, 12, 4), child: Text('تعداد پیشنهادی از موجودی و فروش ۳۰ روز اخیر حساب شده؛ هر ردیف را می\u200cتوانید کم و زیاد یا حذف کنید.', style: TextStyle(fontSize: 11, color: cSub))),
              for (final p in low)
                Card(
                  child: ListTile(
                    leading: Checkbox(value: !off.contains(p.id), onChanged: (v) => setState(() { if (v == true) { off.remove(p.id); } else { off.add(p.id); } })),
                    title: Text(p.name),
                    subtitle: Text('موجودی: ${fa('${p.qty}')} • فروش ۳۰ روز: ${fa('${sold[p.id] ?? 0}')}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => setState(() { final c = qtyOf[p.id] ?? 1; if (c > 1) qtyOf[p.id] = c - 1; })),
                      Text(fa('${qtyOf[p.id] ?? 1}'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => setState(() => qtyOf[p.id] = (qtyOf[p.id] ?? 1) + 1)),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

// ---------------- Debtors ----------------
class DebtPage extends StatefulWidget {
  const DebtPage({super.key});
  @override
  State<DebtPage> createState() => _DebtState();
}

class _DebtState extends State<DebtPage> {
  @override
  Widget build(BuildContext context) {
    final l = invoices.where((v) => v.debt > 0).toList()..sort((a, b) => a.date.compareTo(b.date));
    final total = l.fold<int>(0, (a, v) => a + v.debt);
    return Scaffold(
      appBar: AppBar(title: const Text('بدهکاران')),
      body: Column(children: [
        Card(child: ListTile(title: const Text('جمع مطالبات'), trailing: Text('${money(total)} تومان', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red)))),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('بدهکاری وجود ندارد'))
              : ListView(children: [
                  for (final v in l)
                    Card(
                      child: ListTile(
                        title: Text(v.customer.isEmpty ? 'بدون نام' : v.customer),
                        subtitle: Text('فاکتور ${fa('${v.no}')} • ${shamsi(v.date)}${v.phone.isNotEmpty ? ' • ${fa(v.phone)}' : ''}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(money(v.debt), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                          IconButton(tooltip: 'ارسال یادآوری', icon: Icon(Icons.send_outlined, color: purple), onPressed: () => remindDebt(v)),
                        ]),
                        onTap: () async {
                          await payDialog(context, v);
                          setState(() {});
                        },
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

// ---------------- Price list (image / PDF) ----------------
class PriceListPage extends StatefulWidget {
  final List<Product> list;
  const PriceListPage(this.list, {super.key});
  @override
  State<PriceListPage> createState() => _PLState();
}

class _PLState extends State<PriceListPage> {
  static const per = 28;
  late final sorted = [...widget.list]..sort((a, b) => a.name.compareTo(b.name));
  late final chunks = [for (var i = 0; i < sorted.length; i += per) sorted.sublist(i, i + per > sorted.length ? sorted.length : i + per)];
  late final keys = List.generate(chunks.length, (_) => GlobalKey());

  Future<void> savePdf() async {
    final b = await pdfOfKeys(keys);
    await Printing.layoutPdf(onLayout: (_) async => b, name: 'price-list');
  }

  Future<void> sharePdf() async {
    final b = await pdfOfKeys(keys);
    await xSharePdf(bytes: b, filename: 'price-list.pdf');
  }

  Future<void> shareImg() async {
    final tmp = await getTemporaryDirectory();
    final files = <XFile>[];
    for (var i = 0; i < keys.length; i++) {
      final png = await pngOf(await capture(keys[i]));
      final f = File('${tmp.path}/price-list-${i + 1}.png');
      await f.writeAsBytes(png);
      files.add(XFile(f.path));
    }
    await xShareFiles(files);
  }

  Widget chunk(int i) => Material(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (i == 0) ...[
              Row(children: [
                if (st.logo != null) ...[logoImg(56), const SizedBox(width: 10)],
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(st.shop, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: brand)),
                  Text('لیست قیمت — ${shamsi(DateTime.now())}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ])),
              ]),
              Divider(height: 18, thickness: 2, color: brand),
            ],
            for (var k = 0; k < chunks[i].length; k++)
              Container(
                color: k.isEven ? const Color(0xFFF6F2F9) : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                child: Row(children: [
                  Expanded(child: Text(chunks[i][k].name, style: const TextStyle(fontSize: 13, color: Colors.black87))),
                  Text('${money(chunks[i][k].sell)} تومان', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87)),
                ]),
              ),
            if (i == chunks.length - 1 && st.phone.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('تلفن: ${fa(st.phone)}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('لیست قیمت')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < chunks.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: RepaintBoundary(key: keys[i], child: chunk(i))),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => guard(context, savePdf), icon: const Icon(Icons.picture_as_pdf), label: const Text('ذخیره PDF'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, sharePdf), icon: const Icon(Icons.share), label: const Text('PDF'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, shareImg), icon: const Icon(Icons.image), label: const Text('عکس'))),
            ]),
          ),
        ),
      );
}


// ---------------- Shelf labels ----------------
class LabelsPage extends StatefulWidget {
  final List<Product> list;
  const LabelsPage(this.list, {super.key});
  @override
  State<LabelsPage> createState() => _LabelsState();
}

class _LabelsState extends State<LabelsPage> {
  static const cols = 3, rows = 8;
  late final sorted = [...widget.list]..sort((a, b) => a.name.compareTo(b.name));
  late final pages = [for (var i = 0; i < sorted.length; i += cols * rows) sorted.sublist(i, i + cols * rows > sorted.length ? sorted.length : i + cols * rows)];
  late final keys = List.generate(pages.length, (_) => GlobalKey());
  bool wholesale = false;
  bool showCode = true;

  int priceOf(Product p) => (wholesale && p.sell2 > 0) ? p.sell2 : p.sell;

  Future<Uint8List> makePdf() async {
    final doc = pw.Document();
    for (final k in keys) {
      await WidgetsBinding.instance.endOfFrame;
      final ctx = k.currentContext;
      if (ctx == null) throw Exception('صفحه کامل آماده نیست؛ دوباره امتحان کنید');
      final b = ctx.findRenderObject() as RenderRepaintBoundary;
      final png = await pngOf(await b.toImage(pixelRatio: 4));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), width: PdfPageFormat.a4.width, height: PdfPageFormat.a4.height, fit: pw.BoxFit.fill)));
    }
    return doc.save();
  }

  Widget cell(Product? p) => Container(
        margin: const EdgeInsets.all(1.5),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(border: Border.all(color: p == null ? Colors.transparent : const Color(0xFFBBBBBB), width: 0.7), borderRadius: BorderRadius.circular(3)),
        child: p == null
            ? null
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.black87, fontWeight: FontWeight.w600))),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(money(priceOf(p)), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black)))),
                  Text(showCode && p.code.isNotEmpty ? fa(p.code) : 'تومان', style: const TextStyle(fontSize: 8, color: Colors.black54)),
                ]),
              ]),
      );

  Widget page(int i) => AspectRatio(
        aspectRatio: 210 / 297,
        child: Material(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              for (var r = 0; r < rows; r++)
                Expanded(
                  child: Row(children: [
                    for (var c = 0; c < cols; c++) Expanded(child: cell(r * cols + c < pages[i].length ? pages[i][r * cols + c] : null)),
                  ]),
                ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('برچسب قیمت قفسه')),
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(children: [
                Text('${fa('${sorted.length}')} برچسب در ${fa('${pages.length}')} صفحه\u200cی A4 (۳×۸). برای کاغذ برچسب\u200cخور استاندارد یا کاغذ معمولی و برش.'),
                if (items.any((p) => p.sell2 > 0)) SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('قیمت عمده'), value: wholesale, onChanged: (v) => setState(() => wholesale = v)),
                SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('نمایش کد کالا'), value: showCode, onChanged: (v) => setState(() => showCode = v)),
              ]),
            ),
          ),
          for (var i = 0; i < pages.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: RepaintBoundary(key: keys[i], child: page(i))),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => guard(context, () async {
                    final b = await makePdf();
                    await Printing.layoutPdf(onLayout: (_) async => b, name: 'labels');
                  }),
                  icon: const Icon(Icons.print),
                  label: const Text('چاپ / ذخیره PDF'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => guard(context, () async {
                    final b = await makePdf();
                    await xSharePdf(bytes: b, filename: 'labels.pdf');
                  }),
                  icon: const Icon(Icons.share),
                  label: const Text('ارسال'),
                ),
              ),
            ]),
          ),
        ),
      );
}

// ---------------- Theme settings card ----------------
class ThemeCard extends StatefulWidget {
  const ThemeCard({super.key});
  @override
  State<ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<ThemeCard> {
  Future<void> change(void Function() f) async {
    f();
    await setTheme();
    if (mounted) setState(() {});
  }

  Widget seg(String title, List<String> labels, int value, void Function(int) onPick) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (var i = 0; i < labels.length; i++) ButtonSegment<int>(value: i, label: Text(labels[i]))],
            selected: {value},
            onSelectionChanged: (sel) => change(() => onPick(sel.first)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.palette_outlined, color: purple),
            const SizedBox(width: 8),
            const Text('ظاهر برنامه', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 10),
          const Text('رنگ اصلی', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < pals.length; i++)
              GestureDetector(
                onTap: () => change(() => st.themeColor = i),
                child: Tooltip(
                  message: pals[i].name,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: pals[i].color,
                    child: st.themeColor == i ? const Icon(Icons.check, color: Colors.white) : null,
                  ),
                ),
              ),
          ]),
          seg('حالت', const ['روشن', 'تیره', 'طبق گوشی'], st.themeMode, (v) => st.themeMode = v),
          seg('طرح رنگی', themeLooks, st.themeLook, (v) => st.themeLook = v),
          seg('اندازه\u200cی نوشته', const ['کوچک', 'عادی', 'بزرگ'], st.textSize, (v) => st.textSize = v),
          seg('فشردگی صفحه\u200cها', const ['فشرده', 'عادی', 'راحت'], st.themeDensity, (v) => st.themeDensity = v),
        ]),
      ),
    );
  }
}

// ---------------- Help ----------------
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  static const items2 = [
    ['شروع سریع', 'ابتدا از «تنظیمات» نام فروشگاه، تلفن، آدرس و لوگوی خودتان را وارد کنید؛ همه‌ی فاکتورها و لیست قیمت‌ها با همین اطلاعات ساخته می‌شوند. بعد کالاهایتان را ثبت کنید.'],
    ['ثبت کالا', 'دکمه‌ی + (یا اسکن بارکدِ کالای جدید) صفحه‌ی ثبت را باز می‌کند. نام، کد، بارکد، قیمت خرید، درصد سود و موجودی را بنویسید. قیمت فروش خودکار از قیمت خرید و درصد سود حساب می‌شود، ولی می‌توانید دستی تغییرش دهید. عکس کالا را هم با دوربین یا از گالری اضافه کنید.'],
    ['اسکن بارکد', 'دکمه‌ی بزرگ دوربین، بارکد را می‌خواند. اگر کالا ثبت شده باشد قیمت و موجودی‌اش را بزرگ نشان می‌دهد و اگر نه، صفحه‌ی ثبت کالای جدید باز می‌شود. برای جای کم‌نور از دکمه‌ی فلش بالای صفحه‌ی اسکن استفاده کنید. اگر بارکد خراب بود، «تایپ دستی کد» را بزنید.'],
    ['رنگ‌های لیست', 'نقطه‌ی کنار هر کالا نشان می‌دهد قیمتش چند وقت پیش عوض شده: سبز تازه، نارنجی بعد از ۱۴ روز و قرمز بعد از ۳۰ روز. موجودی قرمز یعنی کمتر از حد هشدار (در تنظیمات قابل تغییر است).'],
    ['تغییر قیمت گروهی', 'دکمه‌ی فلشِ بالای صفحه: برای همه‌ی کالاها یا فقط کالاهای انتخاب‌شده درصد افزایش یا کاهش می‌زند. برای انتخاب چند کالا، انگشت را روی آن‌ها نگه دارید.'],
    ['فروش و فاکتور', 'از «فروش جدید» کالاها را با اسکن یا از لیست اضافه کنید، تعداد را تنظیم کنید و در صورت نیاز قیمت یا تخفیف را عوض کنید. نحوه‌ی پرداخت (نقد، کارت، نسیه) را انتخاب و «ثبت فاکتور» را بزنید؛ موجودی کالاها خودکار کم می‌شود. فاکتور را می‌توانید PDF کنید یا برای مشتری بفرستید.'],
    ['نسیه و بدهکاران', 'در فروش نسیه، نام مشتری لازم است و می‌توانید پیش‌پرداخت بگیرید. در صفحه‌ی «بدهکاران» با لمس هر مورد، پرداخت‌های بعدی را ثبت کنید.'],
    ['ابطال فاکتور', 'داخل فاکتور، دکمه‌ی فلش برگشت: کالاها به موجودی برمی‌گردند و فاکتور از گزارش و بدهی‌ها حذف می‌شود.'],
    ['ورود کالا', 'وقتی جنس جدید می‌خرید، از «ورود کالا» آن را اسکن کنید، تعداد و قیمت خرید جدید را بزنید تا موجودی زیاد و در صورت تمایل قیمت فروش به‌روز شود.'],
    ['گزارش', 'فروش، سود تقریبی، مانده‌ی نسیه و پرفروش‌ترین کالاها برای امروز، ۷ روز اخیر، این ماه و کل. از همین صفحه نمودار فروش ماهانه، سود هر کالا و کالاهای راکد را هم می‌بینید. سود فقط برای کالاهایی حساب می‌شود که قیمت خرید دارند.'],
    ['لیست قیمت برای مشتری', 'دکمه‌ی اشتراک بالای صفحه‌ی اصلی: ارسال به‌صورت متن، یا «لیست قیمت مرتب» با لوگو و تاریخ که به‌صورت PDF یا عکس ذخیره و ارسال می‌شود.'],
    ['مشتریان', 'از «مشتریان» نام و تلفن هر مشتری را نگه دارید. مشتری‌هایی که در فروش اسمشان را می‌نویسید خودکار اضافه می‌شوند. داخل هر مشتری، تاریخچه‌ی خرید و مانده‌ی بدهی دیده می‌شود و با «ثبت دریافتی» پول گرفته‌شده از قدیمی‌ترین بدهی کم می‌شود.'],
    ['اسکن فاکتور عمده‌فروش', 'در «ورود کالا» دکمه‌ی «اسکن فاکتور عمده‌فروش» را بزنید و از فاکتور کاغذی عکس بگیرید (صاف، واضح و با نور خوب). برنامه کد، تعداد و قیمت هر ردیف را می‌خواند و شما قبل از ثبت همه را بررسی و اصلاح می‌کنید. جمع تعداد و مبلغ پایین صفحه را با جمع کاغذ مقایسه کنید.'],
    ['اکسل (ورود و خروج)', 'در صفحه‌ی «اکسل» می‌توانید کالاها و فاکتورها را به‌صورت فایل CSV (قابل باز شدن در اکسل) بگیرید. برای وارد کردن کالاها، اول «فایل نمونه» را بگیرید، در اکسل پر کنید، به‌صورت CSV ذخیره کنید (ترجیحاً CSV UTF-8) و با «ورود کالا از فایل» انتخابش کنید. کالاهایی که بارکد، کد یا نامشان تکراری باشد به‌روز می‌شوند.'],
    ['جست‌وجو، مرتب‌سازی و دسته‌بندی', 'زیر کادر جست‌وجو می‌توانید لیست را مرتب کنید (ارزان‌ترین، گران‌ترین، کم‌موجودترین، قدیمی‌ترین قیمت) و فقط کالاهای کم‌موجود، قیمت‌قدیمی یا یک دسته را ببینید. دسته‌ی هر کالا را هنگام ثبت یا ویرایش می‌نویسید.'],
    ['قفل برنامه', 'از تنظیمات می‌توانید رمز (حروف و عدد، با هر طول دلخواه، حداقل ۴ کاراکتر) بگذارید. برنامه بعد از ورود و همچنین وقتی بیش از یک دقیقه بیرون از آن بوده‌اید، رمز می‌خواهد. رمز را فراموش نکنید؛ بدون آن فقط با پاک کردن برنامه و بازگردانی پشتیبانِ بدون رمز وارد می‌شوید.'],
    ['پشتیبان‌گیری (مهم)', 'همه‌ی اطلاعات فقط روی همین گوشی ذخیره است و جای دیگری ارسال نمی‌شود؛ پس اگر گوشی گم یا خراب شود یا برنامه پاک شود، اطلاعات از بین می‌رود. مرتب از «تنظیمات ← گرفتن پشتیبان» یک فایل بگیرید و در تلگرام، Google Drive یا کامپیوتر نگه دارید. برای انتقال به گوشی جدید از «بازگردانی» استفاده کنید.'],
    ['برگشت جزئی کالا', 'داخل فاکتور، دکمه\u200cی برگشت کالا (بالای صفحه) را بزنید و تعداد برگشتیِ هر قلم را مشخص کنید. موجودی به\u200cروز می\u200cشود و مبلغ فاکتور کم می\u200cشود. اگر فاکتور بدهی داشته باشد اول از بدهی کم می\u200cشود و بقیه را باید به مشتری پس بدهید.'],
    ['انبارگردانی', 'در «ورود کالا» دکمه\u200cی «انبارگردانی» را بزنید؛ کالاها را اسکن کنید و تعداد واقعیِ روی قفسه را بنویسید. برنامه کسری و اضافه را نشان می\u200cدهد و با «اعمال شمارش» موجودی همان کالاها اصلاح می\u200cشود. کالاهایی که نشمرده\u200cاید تغییری نمی\u200cکنند.'],
    ['هشدار ضرر', 'اگر قیمت یا تخفیف فاکتور از قیمت خرید کمتر شود، ردیف قرمز می\u200cشود و قبل از ثبت فاکتور تأیید می\u200cخواهد.'],
    ['بستن صندوق', 'گزارش\u200cها ← بستن صندوق روزانه: فروش نقد و کارت و نسیه، دریافت از بدهکاران و برگشتی\u200cهای هر روز را یک\u200cجا می\u200cبینید؛ با دکمه\u200cی اشتراک\u200cگذاری خلاصه را می\u200cفرستید.'],
    ['لیست خرید', 'گزارش\u200cها ← لیست خرید: کالاهای کم\u200cموجود با تعداد پیشنهادی نمایش داده می\u200cشود؛ ویرایش کنید و برای تأمین\u200cکننده بفرستید.'],
    ['فاکتور خرید', 'از «فاکتور خرید» کالاهای خریداری‌شده را اسکن یا انتخاب کنید و تعداد و قیمت خرید را بزنید. با ثبت، موجودی و قیمت خرید (و در صورت تیک‌خوردن، قیمت فروش) به‌روز می‌شود و اگر تأمین‌کننده انتخاب کرده باشید، مانده‌ی بدهی به او هم ثبت می‌شود.'],
    ['پیشنهاد قیمت', 'کالاهایی را نشان می‌دهد که قیمت فروششان کمتر از «قیمت خرید + درصد سود» است. چند کالا را تیک بزنید و با «اعمال» قیمت پیشنهادی را بگذارید.'],
    ['کاتالوگ', 'از «کاتالوگ» یک PDF یا عکس با عکس و قیمت کالاهای موجود بسازید و برای مشتری بفرستید. با انتخاب دسته می‌توانید کاتالوگ جداگانه بسازید.'],
    ['اعلان\u200cها', 'سررسید چک‌ها (یک روز قبل و روز سررسید) و یادآوری هفتگی بدهی مشتریان روی گوشی اعلان می‌شود. در «اعلان‌ها» اجازه‌ی اعلان را بدهید و با «اعلان آزمایشی» امتحان کنید.'],
    ['یادآوری بدهی', 'در «بدهکاران» یا صفحه\u200cی مشتری، دکمه\u200cی ارسال یک پیام آماده با مبلغ مانده می\u200cسازد که با تلگرام، واتساپ یا پیامک می\u200cفرستید.'],
    ['قیمت عمده', 'در صفحه\u200cی ثبت یا ویرایش کالا، «قیمت عمده» را (اختیاری) بنویسید. در فروش، کلید «فروش عمده» قیمت همه\u200cی کالاهایی را که قیمت عمده دارند عوض می\u200cکند؛ قیمت هر ردیف را هم می\u200cتوانید دستی تغییر دهید.'],
    ['ویرایش فاکتور', 'داخل فاکتور، دکمه\u200cی ویرایش را بزنید؛ اقلام، مشتری، تخفیف و نوع پرداخت را عوض کنید و «ذخیره تغییرات» را بزنید. شماره و تاریخ فاکتور همان می\u200cماند و موجودی خودکار اصلاح می\u200cشود. فاکتورِ دارای برگشت کالا را نمی\u200cتوان ویرایش کرد.'],
    ['برچسب قیمت قفسه', 'در صفحه\u200cی اصلی چند کالا را انتخاب کنید (یا بدون انتخاب، همه\u200cی لیست)، دکمه\u200cی ارسال را بزنید و «چاپ برچسب قیمت قفسه» را انتخاب کنید. برچسب\u200cها روی صفحه\u200cهای A4 (۳×۸) ساخته می\u200cشوند.'],
    ['ظاهر برنامه', 'تنظیمات ← ظاهر برنامه: رنگ اصلی، حالت روشن یا تیره، طرح رنگی، اندازه\u200cی نوشته و فشردگی صفحه\u200cها را عوض کنید. انتخاب شما ذخیره می\u200cشود.'],
    ['هزینه\u200cها و سود خالص', 'از «هزینه\u200cها» اجاره، حقوق، قبض و غیره را ثبت کنید. در «گزارش» و صفحه\u200cی هزینه\u200cها، سود خالص (سود فروش منهای هزینه\u200cها) برای همان بازه دیده می\u200cشود.'],
    ['فروش سریع', 'برای فروش نقد یا کارتِ پشت\u200cسرهم: «اسکن پشت\u200cسرهم» را بزنید و کالاها را یکی\u200cیکی اسکن کنید (بعد از هر اسکن دوباره دوربین باز می\u200cشود؛ برای بستن، دکمه\u200cی برگشت). برای تعداد بیشتر از دکمه\u200cی + استفاده کنید. با «ثبت نقد» یا «ثبت کارت» فاکتور فوری ثبت می\u200cشود. برای نسیه، تخفیف یا مشتری از «فروش جدید» استفاده کنید.'],
    ['تأمین\u200cکننده\u200cها', 'نام و تلفن عمده\u200cفروش\u200cها را ثبت کنید. داخل هر کدام «خرید نسیه» (بدهکار شدن به او) و «ثبت پرداخت» را بزنید تا مانده\u200cی حسابتان با او همیشه معلوم باشد.'],
    ['چک\u200cها', 'چک دریافتی یا پرداختی را با مبلغ و تاریخ سررسید (مثلاً ۱۴۰۵/۰۹/۱۵) ثبت کنید. تا ۳ روز مانده به سررسید و بعد از آن، در صفحه\u200cی اصلی هشدار می\u200cبینید. بعد از وصول یا پرداخت، دکمه\u200cی تیک را بزنید.'],
    ['کالاهای نمونه', 'در برنامه\u200cی خالی می\u200cتوانید «امتحان با کالاهای نمونه» را بزنید تا برنامه را بدون ثبت کالای واقعی امتحان کنید. بعد با «پاک کردن» در صفحه\u200cی اصلی فقط کالاهای نمونه حذف می\u200cشوند.'],
    ['منوی کناری', 'دکمه\u200cی ☰ بالای صفحه\u200cی اصلی همه\u200cی بخش\u200cها را به\u200cصورت دسته\u200cبندی\u200cشده نشان می\u200cدهد: مشتریان، بدهکاران، چک\u200cها، فاکتور خرید، تأمین\u200cکننده\u200cها، گزارش\u200cها، هزینه\u200cها، اکسل، کاتالوگ، اعلان\u200cها و تنظیمات. روی دکمه\u200cی ☰ وقتی چکی نزدیک سررسید باشد، نقطه\u200cی هشدار می\u200cآید. چهار دکمه\u200cی پرکاربرد (فروش سریع، فروش جدید، ورود کالا، فاکتورها) همیشه در صفحه\u200cی اصلی هستند.'],
    ['گزارش خطا', 'اگر برنامه خطا داد یا درست کار نکرد، از «تنظیمات ← ارسال گزارش خطا» فایل را برای پشتیبانی بفرستید.'],
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('راهنمای برنامه')),
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Center(child: Padding(padding: const EdgeInsets.all(12), child: Image.asset('assets/logo.png', height: 90))),
          Center(child: Text('نسخه‌ی ${fa(appVer).replaceAll('.', '٫')}', style: TextStyle(color: cSub))),
          const SizedBox(height: 8),
          for (final e in items2) Card(child: ExpansionTile(title: Text(e[0], style: const TextStyle(fontWeight: FontWeight.bold)), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), expandedCrossAxisAlignment: CrossAxisAlignment.start, children: [Text(e[1], style: const TextStyle(height: 1.7))])),
        ]),
      );
}


// ---------------- v1.5: expenses, quick sale, suppliers, cheques ----------------
const dataFiles = ['sync.json', 'products.json', 'settings.json', 'invoices.json', 'customers.json', 'expenses.json', 'suppliers.json', 'cheques.json'];
const expCats = ['اجاره', 'حقوق', 'قبض', 'حمل\u200cونقل', 'تعمیرات', 'سایر'];

class Expense {
  String id, cat, note;
  int amt;
  DateTime date;
  Expense({required this.id, required this.date, this.cat = 'سایر', this.amt = 0, this.note = ''});
  Map<String, dynamic> toJson() => {'id': id, 'd': date.toIso8601String(), 'cat': cat, 'amt': amt, 'note': note};
  factory Expense.fromJson(Map<String, dynamic> j) => Expense(id: '${j['id']}', date: DateTime.parse(j['d']), cat: j['cat'] ?? 'سایر', amt: j['amt'] ?? 0, note: j['note'] ?? '');
}

class Supplier {
  String id, name, phone, note;
  List<Map<String, dynamic>> led;
  Supplier({required this.id, required this.name, this.phone = '', this.note = '', List<Map<String, dynamic>>? led}) : led = led ?? [];
  int get bal => led.fold<int>(0, (a, e) => a + ((e['a'] ?? 0) as int));
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'note': note, 'led': led};
  factory Supplier.fromJson(Map<String, dynamic> j) => Supplier(
        id: '${j['id']}', name: j['name'] ?? '', phone: j['phone'] ?? '', note: j['note'] ?? '',
        led: List<Map<String, dynamic>>.from((j['led'] ?? []).map((e) => Map<String, dynamic>.from(e))));
}

class Cheque {
  String id, party, note;
  bool inc, done;
  int amt;
  DateTime due;
  Cheque({required this.id, required this.due, this.party = '', this.note = '', this.inc = true, this.done = false, this.amt = 0});
  Map<String, dynamic> toJson() => {'id': id, 'party': party, 'note': note, 'inc': inc, 'done': done, 'amt': amt, 'due': due.toIso8601String()};
  factory Cheque.fromJson(Map<String, dynamic> j) => Cheque(id: '${j['id']}', due: DateTime.parse(j['due']), party: j['party'] ?? '', note: j['note'] ?? '', inc: j['inc'] ?? true, done: j['done'] ?? false, amt: j['amt'] ?? 0);
}

List<Expense> expenses = [];
List<Supplier> suppliers = [];
List<Cheque> cheques = [];
Future<void> saveExp() => _w('expenses.json', jsonEncode(expenses.map((e) => e.toJson()).toList()));
Future<void> saveSup() => _w('suppliers.json', jsonEncode(suppliers.map((e) => e.toJson()).toList()));
Future<void> saveChq() async {
  await _w('cheques.json', jsonEncode(cheques.map((e) => e.toJson()).toList()));
  notifyRefresh();
}

Future<bool> confirmDlg(BuildContext c, String msg, [String yes = 'حذف']) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

DateTime? parseJDate(String s) {
  final m = RegExp(r'^(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})$').firstMatch(en(s).trim());
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  if (y < 1300 || y > 1500 || mo < 1 || mo > 12 || d < 1 || d > (mo <= 6 ? 31 : 30)) return null;
  return Jalali(y, mo, d).toDateTime();
}

int chqDays(Cheque c) {
  final n = DateTime.now();
  return c.due.difference(DateTime(n.year, n.month, n.day)).inDays;
}

List<Cheque> chqAlerts() => cheques.where((c) => !c.done && chqDays(c) <= 3).toList();

// ----- Expenses -----
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesState();
}

class _ExpensesState extends State<ExpensesPage> {
  int period = 0;
  DateTime? from() {
    final n = DateTime.now();
    if (period == 0) {
      final j = Jalali.fromDateTime(n);
      return Jalali(j.year, j.month, 1).toDateTime();
    }
    if (period == 1) return n.subtract(const Duration(days: 90));
    return null;
  }

  Future<void> add() async {
    final amtC = TextEditingController(), noteC = TextEditingController();
    var cat = expCats[0];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d1) => StatefulBuilder(
        builder: (d2, setD) => AlertDialog(
          title: const Text('ثبت هزینه'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(spacing: 6, children: [for (final c in expCats) ChoiceChip(label: Text(c), selected: cat == c, onSelected: (_) => setD(() => cat = c))]),
              const SizedBox(height: 8),
              TextField(controller: amtC, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'مبلغ (تومان)')),
              TextField(controller: noteC, decoration: const InputDecoration(labelText: 'توضیح (اختیاری)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d2, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(d2, true), child: const Text('ثبت')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final a = pInt(amtC.text);
    if (a <= 0) {
      if (mounted) snack(context, 'مبلغ را وارد کنید');
      return;
    }
    expenses.add(Expense(id: '${DateTime.now().millisecondsSinceEpoch}', date: DateTime.now(), cat: cat, amt: a, note: noteC.text.trim()));
    await saveExp();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final f = from();
    final l = expenses.where((e) => f == null || !e.date.isBefore(f)).toList()..sort((a, b) => b.date.compareTo(a.date));
    final total = l.fold<int>(0, (a, e) => a + e.amt);
    final profit = invoices.where((v) => !v.voided && (f == null || !v.date.isBefore(f))).fold<int>(0, (a, v) => a + v.profit);
    final byCat = <String, int>{};
    for (final e in l) {
      byCat[e.cat] = (byCat[e.cat] ?? 0) + e.amt;
    }
    const names = ['این ماه', '۳ ماه اخیر', 'همه'];
    return Scaffold(
      appBar: AppBar(title: const Text('هزینه\u200cهای مغازه')),
      floatingActionButton: FloatingActionButton(onPressed: add, child: const Icon(Icons.add)),
      body: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 80), children: [
        Wrap(spacing: 8, children: [for (var i = 0; i < 3; i++) ChoiceChip(label: Text(names[i]), selected: period == i, onSelected: (_) => setState(() => period = i))]),
        Card(child: ListTile(title: const Text('جمع هزینه\u200cها'), trailing: Text('${money(total)} تومان', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.red)))),
        Card(child: ListTile(title: const Text('سود فروش'), trailing: Text('${money(profit)} تومان', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade700)))),
        Card(child: ListTile(title: const Text('سود خالص'), subtitle: const Text('سود فروش منهای هزینه\u200cها'), trailing: Text('${money(profit - total)} تومان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: profit - total < 0 ? Colors.red : Colors.green.shade700)))),
        if (byCat.isNotEmpty) Wrap(spacing: 6, children: [for (final e in byCat.entries) Chip(label: Text('${e.key}: ${money(e.value)}'))]),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('هزینه\u200cای ثبت نشده؛ با دکمه\u200cی + اضافه کنید'))),
        for (final e in l)
          Card(
            child: ListTile(
              title: Text('${e.cat}${e.note.isEmpty ? '' : ' — ${e.note}'}'),
              subtitle: Text(shamsi(e.date)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(money(e.amt), style: const TextStyle(fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () async {
                    if (!await confirmDlg(context, 'این هزینه حذف شود؟')) return;
                    expenses.remove(e);
                    await saveExp();
                    if (mounted) setState(() {});
                  },
                ),
              ]),
            ),
          ),
        Padding(padding: const EdgeInsets.all(8), child: Text('سود فروش فقط برای کالاهایی حساب می\u200cشود که قیمت خرید دارند.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

// ----- Quick sale -----
class QuickSalePage extends StatefulWidget {
  const QuickSalePage({super.key});
  @override
  State<QuickSalePage> createState() => _QuickState();
}

class _QuickState extends State<QuickSalePage> {
  final lines = <Map<String, dynamic>>[];
  bool busy = false;
  String? lastCode;
  DateTime lastAt = DateTime(2000);
  int get total => lines.fold<int>(0, (a, l) => a + (l['q'] as int) * (l['p'] as int));

  void add(Product p) {
    final i = lines.indexWhere((l) => l['id'] == p.id);
    if ((i >= 0 ? lines[i]['q'] as int : 0) + 1 > p.qty) {
      snack(context, 'موجودی «${p.name}» فقط ${fa('${p.qty}')} عدد است');
      return;
    }
    if (i >= 0) {
      lines[i]['q'] = (lines[i]['q'] as int) + 1;
    } else {
      lines.add({'id': p.id, 'name': p.name, 'q': 1, 'p': p.sell, 'b': p.buy});
    }
    setState(() {});
  }

  Future<void> scanLoop() async {
    while (mounted) {
      final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
      if (c == null || !mounted) break;
      final now = DateTime.now();
      if (c == lastCode && now.difference(lastAt).inSeconds < 4) {
        await Future.delayed(const Duration(milliseconds: 1200));
        continue;
      }
      lastCode = c;
      lastAt = now;
      final p = items.where((e) => e.barcode == c || (e.code.isNotEmpty && e.code == en(c))).firstOrNull;
      if (p == null) {
        snack(context, 'این بارکد ثبت نشده است');
      } else {
        add(p);
        snack(context, '«${p.name}» اضافه شد');
      }
      await Future.delayed(const Duration(milliseconds: 1200));
    }
  }

  Future<void> pickItem() async {
    final p = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const PickPage()));
    if (p != null) add(p);
  }

  Future<void> finish(String pay) async {
    if (lines.isEmpty || busy) return;
    for (final l in lines) {
      final sp = prod(l['id']);
      if (sp != null && (l['q'] as int) > sp.qty) {
        snack(context, 'موجودی «${l['name']}» فقط ${fa('${sp.qty}')} عدد است');
        return;
      }
    }
    busy = true;
    final inv = Invoice(no: st.nextNo, date: DateTime.now(), lines: lines.map((l) => Map<String, dynamic>.from(l)).toList(), pay: pay, paid: total);
    st.nextNo++;
    for (final l in inv.lines) {
      final p = prod(l['id']);
      if (p != null) {
        final q = l['q'] as int;
        final d = p.qty <= 0 ? 0 : (q > p.qty ? p.qty : q);
        p.qty -= d;
        l['dq'] = d;
      }
    }
    invoices.add(inv);
    await saveDb();
    await saveSt();
    await saveInv();
    if (!mounted) return;
    setState(() {
      lines.clear();
      busy = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('فاکتور ${fa('${inv.no}')} — ${money(inv.total)} تومان ثبت شد'),
      action: SnackBarAction(label: 'نمایش', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(inv)))),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فروش سریع')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(flex: 3, child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: scanLoop, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن پشت\u200cسرهم'))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: FilledButton.tonalIcon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: pickItem, icon: const Icon(Icons.search), label: const Text('از لیست'))),
          ]),
        ),
        Expanded(
          child: lines.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('کالاها را یکی\u200cیکی اسکن کنید.\nبرای بستن دوربین، دکمه\u200cی برگشت را بزنید.', textAlign: TextAlign.center)))
              : ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (_, i) {
                    final l = lines[i];
                    final p = prod(l['id']);
                    return Card(
                      child: ListTile(
                        title: Text(l['name']),
                        subtitle: Text('${money(l['p'])} تومان'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => setState(() { if ((l['q'] as int) > 1) { l['q'] = (l['q'] as int) - 1; } else { lines.removeAt(i); } })),
                          Text(fa('${l['q']}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () { if (p != null && (l['q'] as int) + 1 > p.qty) { snack(context, 'موجودی فقط ${fa('${p.qty}')} عدد است'); } else { setState(() => l['q'] = (l['q'] as int) + 1); } }),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        Container(
          color: cFill,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('جمع: ${money(total)} تومان', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: (lines.isEmpty || busy) ? null : () => finish('cash'), icon: const Icon(Icons.payments_outlined), label: const Text('ثبت نقد'))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton.tonalIcon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: (lines.isEmpty || busy) ? null : () => finish('card'), icon: const Icon(Icons.credit_card), label: const Text('ثبت کارت'))),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ----- Suppliers -----
Future<bool> supDialog(BuildContext c, [Supplier? s]) async {
  final n = TextEditingController(text: s?.name ?? ''), p = TextEditingController(text: s?.phone ?? ''), t = TextEditingController(text: s?.note ?? '');
  final ok = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(s == null ? 'تأمین\u200cکننده\u200cی جدید' : 'ویرایش تأمین\u200cکننده'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: n, autofocus: true, decoration: const InputDecoration(labelText: 'نام (شرکت یا فروشنده)')),
          TextField(controller: p, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'تلفن')),
          TextField(controller: t, decoration: const InputDecoration(labelText: 'یادداشت (اختیاری)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('ذخیره')),
      ],
    ),
  );
  if (ok != true || n.text.trim().isEmpty) return false;
  if (s == null) {
    suppliers.add(Supplier(id: '${DateTime.now().millisecondsSinceEpoch}', name: n.text.trim(), phone: en(p.text).trim(), note: t.text.trim()));
  } else {
    s.name = n.text.trim();
    s.phone = en(p.text).trim();
    s.note = t.text.trim();
  }
  await saveSup();
  return true;
}

class SuppliersPage extends StatefulWidget {
  const SuppliersPage({super.key});
  @override
  State<SuppliersPage> createState() => _SuppliersState();
}

class _SuppliersState extends State<SuppliersPage> {
  @override
  Widget build(BuildContext context) {
    final l = List<Supplier>.of(suppliers)..sort((a, b) => a.name.compareTo(b.name));
    final owed = l.fold<int>(0, (a, s) => a + (s.bal > 0 ? s.bal : 0));
    return Scaffold(
      appBar: AppBar(title: const Text('تأمین\u200cکننده\u200cها')),
      floatingActionButton: FloatingActionButton(onPressed: () async { if (await supDialog(context)) setState(() {}); }, child: const Icon(Icons.add)),
      body: Column(children: [
        Card(child: ListTile(title: const Text('جمع بدهی من به تأمین\u200cکننده\u200cها'), trailing: Text('${money(owed)} تومان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: owed > 0 ? Colors.red : cText)))),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('تأمین\u200cکننده\u200cای ثبت نشده'))
              : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                  for (final s in l)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text(s.name.isEmpty ? '?' : s.name[0])),
                        title: Text(s.name),
                        subtitle: s.phone.isEmpty ? null : Text(fa(s.phone)),
                        trailing: s.bal == 0 ? null : Text(s.bal > 0 ? 'بدهی ${money(s.bal)}' : 'طلب ${money(-s.bal)}', style: TextStyle(fontWeight: FontWeight.bold, color: s.bal > 0 ? Colors.red : Colors.green.shade700)),
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => SupplierPage(s)));
                          setState(() {});
                        },
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class SupplierPage extends StatefulWidget {
  final Supplier s;
  const SupplierPage(this.s, {super.key});
  @override
  State<SupplierPage> createState() => _SupplierState();
}

class _SupplierState extends State<SupplierPage> {
  Supplier get s => widget.s;

  Future<void> entry(bool purchase) async {
    final amtC = TextEditingController(), noteC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(purchase ? 'خرید نسیه (بدهکار می\u200cشوم)' : 'پرداخت به تأمین\u200cکننده'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amtC, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'مبلغ (تومان)')),
          TextField(controller: noteC, decoration: const InputDecoration(labelText: 'توضیح (شماره فاکتور و ...)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('ثبت')),
        ],
      ),
    );
    if (ok != true) return;
    final a = pInt(amtC.text);
    if (a <= 0) return;
    s.led.add({'d': DateTime.now().toIso8601String(), 'a': purchase ? a : -a, 'n': noteC.text.trim()});
    await saveSup();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = s.led.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(s.name), actions: [
        IconButton(tooltip: 'فاکتور خرید', icon: const Icon(Icons.shopping_cart_checkout), onPressed: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => PurchasePage(supplier: s))); if (mounted) setState(() {}); }),
        IconButton(icon: const Icon(Icons.edit), onPressed: () async { if (await supDialog(context, s)) setState(() {}); }),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (!await confirmDlg(context, 'این تأمین\u200cکننده با تمام سابقه\u200cاش حذف شود؟')) return;
            suppliers.remove(s);
            await saveSup();
            if (mounted) Navigator.pop(context);
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Card(
          child: ListTile(
            title: Text(s.bal >= 0 ? 'بدهی من' : 'طلب من'),
            subtitle: Text('${s.phone.isEmpty ? '' : '${fa(s.phone)} '}${s.note}'.trim()),
            trailing: Text('${money(s.bal.abs())} تومان', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: s.bal > 0 ? Colors.red : cText)),
          ),
        ),
        Row(children: [
          Expanded(child: FilledButton.tonalIcon(onPressed: () => entry(true), icon: const Icon(Icons.add_shopping_cart), label: const Text('خرید نسیه'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.tonalIcon(onPressed: () => entry(false), icon: const Icon(Icons.payments_outlined), label: const Text('ثبت پرداخت'))),
        ]),
        const SizedBox(height: 8),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('هنوز تراکنشی ثبت نشده'))),
        for (final e in l)
          Card(
            child: ListTile(
              dense: true,
              leading: Icon(((e['a'] ?? 0) as int) > 0 ? Icons.add_shopping_cart : Icons.payments_outlined, color: ((e['a'] ?? 0) as int) > 0 ? Colors.red : Colors.green.shade700),
              title: Text(((e['a'] ?? 0) as int) > 0 ? 'خرید نسیه' : 'پرداخت'),
              subtitle: Text('${shamsi(DateTime.tryParse('${e['d']}') ?? DateTime.now())}${('${e['n'] ?? ''}').isEmpty ? '' : ' • ${e['n']}'}'),
              trailing: Text(money(((e['a'] ?? 0) as int).abs()), style: const TextStyle(fontWeight: FontWeight.bold)),
              onLongPress: () async {
                if (!await confirmDlg(context, 'این تراکنش حذف شود؟')) return;
                s.led.remove(e);
                await saveSup();
                if (mounted) setState(() {});
              },
            ),
          ),
        if (l.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('برای حذف یک تراکنش، روی آن نگه دارید.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

// ----- Cheques -----
class ChequesPage extends StatefulWidget {
  const ChequesPage({super.key});
  @override
  State<ChequesPage> createState() => _ChequesState();
}

class _ChequesState extends State<ChequesPage> {
  bool showDone = false;

  Future<void> add() async {
    final partyC = TextEditingController(), amtC = TextEditingController(), noteC = TextEditingController();
    final dateC = TextEditingController(text: shamsi(DateTime.now().add(const Duration(days: 30))));
    var inc = true;
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d1) => StatefulBuilder(
        builder: (d2, setD) => AlertDialog(
          title: const Text('ثبت چک'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(spacing: 8, children: [
                ChoiceChip(label: const Text('دریافتی'), selected: inc, onSelected: (_) => setD(() => inc = true)),
                ChoiceChip(label: const Text('پرداختی'), selected: !inc, onSelected: (_) => setD(() => inc = false)),
              ]),
              TextField(controller: partyC, decoration: InputDecoration(labelText: inc ? 'از طرف (نام)' : 'به نام')),
              TextField(controller: amtC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مبلغ (تومان)')),
              TextField(controller: dateC, keyboardType: TextInputType.datetime, decoration: InputDecoration(labelText: 'سررسید (سال/ماه/روز)', errorText: err)),
              TextField(controller: noteC, decoration: const InputDecoration(labelText: 'توضیح (بانک، شماره و ...)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d2, false), child: const Text('انصراف')),
            FilledButton(
              onPressed: () {
                if (parseJDate(dateC.text) == null) {
                  setD(() => err = 'تاریخ را مثل ۱۴۰۵/۰۹/۱۵ بنویسید');
                } else if (pInt(amtC.text) <= 0) {
                  setD(() => err = null);
                  snack(context, 'مبلغ را وارد کنید');
                } else {
                  Navigator.pop(d2, true);
                }
              },
              child: const Text('ثبت'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final due = parseJDate(dateC.text);
    if (due == null) return;
    cheques.add(Cheque(id: '${DateTime.now().millisecondsSinceEpoch}', due: due, party: partyC.text.trim(), note: noteC.text.trim(), inc: inc, amt: pInt(amtC.text)));
    await saveChq();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pend = cheques.where((c) => !c.done).toList();
    final l = cheques.where((c) => c.done == showDone).toList()..sort((a, b) => showDone ? b.due.compareTo(a.due) : a.due.compareTo(b.due));
    final inSum = pend.where((c) => c.inc).fold<int>(0, (a, c) => a + c.amt);
    final outSum = pend.where((c) => !c.inc).fold<int>(0, (a, c) => a + c.amt);
    return Scaffold(
      appBar: AppBar(title: const Text('چک\u200cها')),
      floatingActionButton: FloatingActionButton(onPressed: add, child: const Icon(Icons.add)),
      body: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 80), children: [
        Row(children: [
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [Text(money(inSum), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green.shade700)), const Text('دریافتیِ در انتظار', style: TextStyle(fontSize: 11))])))),
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [Text(money(outSum), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red)), const Text('پرداختیِ در انتظار', style: TextStyle(fontSize: 11))])))),
        ]),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('در انتظار'), selected: !showDone, onSelected: (_) => setState(() => showDone = false)),
          ChoiceChip(label: const Text('انجام\u200cشده'), selected: showDone, onSelected: (_) => setState(() => showDone = true)),
        ]),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('چکی در این بخش نیست'))),
        for (final c in l)
          Builder(builder: (_) {
            final days = chqDays(c);
            final col = c.done ? cSub : (days < 0 ? Colors.red : (days <= 3 ? Colors.orange.shade800 : cText));
            final when = c.done ? shamsi(c.due) : '${shamsi(c.due)} • ${days < 0 ? '${fa('${-days}')} روز گذشته' : (days == 0 ? 'امروز' : '${fa('$days')} روز دیگر')}';
            return Card(
              child: ListTile(
                leading: Icon(c.inc ? Icons.south_west : Icons.north_east, color: c.inc ? Colors.green.shade700 : Colors.red),
                title: Text('${c.inc ? 'از' : 'به'} ${c.party.isEmpty ? 'نامشخص' : c.party}'),
                subtitle: Text('$when${c.note.isEmpty ? '' : '\n${c.note}'}', style: TextStyle(color: col)),
                isThreeLine: c.note.isNotEmpty,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(money(c.amt), style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(
                    tooltip: c.done ? 'برگرداندن به در انتظار' : (c.inc ? 'وصول شد' : 'پرداخت شد'),
                    icon: Icon(c.done ? Icons.undo : Icons.check_circle_outline, color: c.done ? null : Colors.green.shade700),
                    onPressed: () async {
                      c.done = !c.done;
                      await saveChq();
                      if (mounted) setState(() {});
                    },
                  ),
                ]),
                onLongPress: () async {
                  if (!await confirmDlg(context, 'این چک حذف شود؟')) return;
                  cheques.remove(c);
                  await saveChq();
                  if (mounted) setState(() {});
                },
              ),
            );
          }),
        Padding(padding: const EdgeInsets.all(8), child: Text('برای حذف یک چک، روی آن نگه دارید. تا ۳ روز مانده به سررسید، در صفحه\u200cی اصلی هشدار می\u200cبینید.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

// ---------------- Customers ----------------
Future<bool> custDialog(BuildContext context, [Customer? c]) async {
  final n = TextEditingController(text: c?.name ?? '');
  final ph = TextEditingController(text: c?.phone ?? '');
  final nt = TextEditingController(text: c?.note ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(c == null ? 'مشتری جدید' : 'ویرایش مشتری'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: const InputDecoration(labelText: 'نام')),
        TextField(controller: ph, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'تلفن')),
        TextField(controller: nt, decoration: const InputDecoration(labelText: 'یادداشت')),
      ]),
      actions: [
        if (c != null) TextButton(onPressed: () => Navigator.pop(context, 'del'), child: const Text('حذف', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, 'ok'), child: const Text('ذخیره')),
      ],
    ),
  );
  if (r == 'del' && c != null) {
    if (debtOf(c) > 0) {
      if (context.mounted) snack(context, 'این مشتری بدهی دارد؛ اول بدهی را تسویه کنید');
      return false;
    }
    customers.remove(c);
    await saveCust();
    return true;
  }
  if (r == 'ok' && n.text.trim().isNotEmpty) {
    final name = n.text.trim();
    if (c == null) {
      customers.add(Customer(id: '${DateTime.now().millisecondsSinceEpoch}', name: name, phone: en(ph.text).trim(), note: nt.text.trim()));
    } else {
      final old = c.name.trim();
      c.name = name;
      c.phone = en(ph.text).trim();
      c.note = nt.text.trim();
      if (old != name) {
        final dupOld = customers.any((x) => x != c && hn(x.name) == hn(old));
        for (final v in invoices) {
          if (v.cid == c.id || (v.cid.isEmpty && !dupOld && hn(v.customer) == hn(old))) {
            v.customer = name;
            v.cid = c.id;
          }
        }
        await saveInv();
      }
    }
    await saveCust();
    return true;
  }
  return false;
}

class CustomersPage extends StatefulWidget {
  final bool pick;
  const CustomersPage({super.key, this.pick = false});
  @override
  State<CustomersPage> createState() => _CustState();
}

class _CustState extends State<CustomersPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final k = norm(q);
    final l = customers.where((c) => k.isEmpty || norm(c.name).contains(k) || c.phone.contains(k)).toList()..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text(widget.pick ? 'انتخاب مشتری' : 'مشتریان')),
      floatingActionButton: FloatingActionButton(onPressed: () async { if (await custDialog(context)) setState(() {}); }, child: const Icon(Icons.person_add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(decoration: InputDecoration(hintText: 'جست‌وجوی نام یا تلفن', prefixIcon: const Icon(Icons.search), filled: true, fillColor: cFill, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), onChanged: (v) => setState(() => q = v)),
        ),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('مشتری‌ای ثبت نشده'))
              : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                  for (final c in l)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name[0])),
                        title: Text(c.name),
                        subtitle: Text('${c.phone.isEmpty ? '' : '${fa(c.phone)} • '}خرید: ${money(boughtOf(c))}'),
                        trailing: debtOf(c) > 0 ? Text(money(debtOf(c)), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)) : null,
                        onTap: () async {
                          if (widget.pick) {
                            Navigator.pop(context, c);
                          } else {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerPage(c)));
                            setState(() {});
                          }
                        },
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class CustomerPage extends StatefulWidget {
  final Customer c;
  const CustomerPage(this.c, {super.key});
  @override
  State<CustomerPage> createState() => _CustDetailState();
}

class _CustDetailState extends State<CustomerPage> {
  Future<void> receive() async {
    final c = widget.c;
    final t = TextEditingController(text: fa('${debtOf(c)}'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('دریافتی از ${c.name}'),
        content: TextField(controller: t, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ثبت')),
        ],
      ),
    );
    if (ok != true) return;
    var left = pInt(t.text);
    final l = invOf(c).where((v) => v.debt > 0).toList()..sort((a, b) => a.date.compareTo(b.date));
    for (final v in l) {
      if (left <= 0) break;
      final a = left > v.debt ? v.debt : left;
      v.paid += a;
      v.pays.add({'d': DateTime.now().toIso8601String(), 'a': a});
      left -= a;
    }
    await saveInv();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final l = invOf(c)..sort((a, b) => b.date.compareTo(a.date));
    final debt = debtOf(c);
    return Scaffold(
      appBar: AppBar(title: Text(c.name), actions: [
        if (debt > 0) IconButton(tooltip: 'ارسال یادآوری بدهی', icon: const Icon(Icons.send_outlined), onPressed: () => remindDebt(l.firstWhere((v) => v.debt > 0))),
        IconButton(
          icon: const Icon(Icons.edit),
          onPressed: () async {
            if (await custDialog(context, c)) {
              if (!mounted) return;
              if (!customers.contains(c)) {
                Navigator.pop(context);
              } else {
                setState(() {});
              }
            }
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (c.phone.isNotEmpty) Text('تلفن: ${fa(c.phone)}'),
              if (c.note.isNotEmpty) Text('یادداشت: ${c.note}'),
              const SizedBox(height: 6),
              Text('جمع خرید: ${money(boughtOf(c))} تومان', style: const TextStyle(fontSize: 16)),
              Text('مانده‌ی بدهی: ${money(debt)} تومان', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: debt > 0 ? Colors.red : Colors.green)),
            ]),
          ),
        ),
        if (debt > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: FilledButton.icon(onPressed: receive, icon: const Icon(Icons.payments), label: const Text('ثبت دریافتی از مشتری'))),
        const Padding(padding: EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text('فاکتورها', style: TextStyle(fontWeight: FontWeight.bold))),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('هنوز فاکتوری ندارد')),
        for (final v in l)
          Card(
            child: ListTile(
              title: Text('فاکتور ${fa('${v.no}')} — ${shamsi(v.date)}${v.voided ? ' (باطل)' : ''}'),
              subtitle: v.debt > 0 ? Text('مانده ${money(v.debt)}', style: TextStyle(color: Colors.orange.shade800)) : null,
              trailing: Text('${money(v.total)} تومان', style: TextStyle(fontWeight: FontWeight.bold, decoration: v.voided ? TextDecoration.lineThrough : null)),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(v)));
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
    );
  }
}

// ---------------- Excel / CSV ----------------
class ExcelPage extends StatefulWidget {
  const ExcelPage({super.key});
  @override
  State<ExcelPage> createState() => _ExcelState();
}

class _ExcelState extends State<ExcelPage> {
  Future<void> shareCsv(String name, List<List<String>> rows) async {
    final sb = StringBuffer('\uFEFF');
    for (final r in rows) {
      sb.writeln(r.map(csvCell).join(','));
    }
    final tmp = await getTemporaryDirectory();
    final f = File('${tmp.path}/$name');
    await f.writeAsString(sb.toString());
    await xShareFiles([XFile(f.path)]);
  }

  Future<void> exportBot() async {
    final list = items.where((p) => p.qty > 0 && p.sell > 0 && p.name.trim().isNotEmpty).toList();
    final ar = Archive();
    final out = <Map<String, dynamic>>[];
    for (final p in list) {
      String? ph;
      final f = p.photoFile;
      if (f != null && f.existsSync()) {
        final b = await f.readAsBytes();
        ph = p.photo;
        ar.addFile(ArchiveFile('photos/$ph', b.length, b));
      }
      out.add({'id': p.id, 'name': p.name, 'cat': p.cat, 'sell': p.sell, 'photo': ph});
    }
    final js = utf8.encode(jsonEncode(out));
    ar.addFile(ArchiveFile('catalog.json', js.length, js));
    final data = ZipEncoder().encode(ar);
    if (data == null) return;
    final tmp = await getTemporaryDirectory();
    final path = '${tmp.path}/catalog.zip';
    await File(path).writeAsBytes(data);
    if (mounted) snack(context, '${out.length} کالا، حجم ${(data.length / 1048576).toStringAsFixed(1)} مگابایت');
    await xShareFiles([XFile(path)], text: 'کاتالوگ ربات');
  }

  static const head = ['نام', 'کد', 'بارکد', 'دسته', 'قیمت خرید', 'درصد سود', 'قیمت فروش', 'موجودی'];

  Future<void> exportProducts() => shareCsv('asia-products.csv', [
        head,
        for (final p in items) [p.name, p.code, p.barcode.isEmpty ? '' : '="${p.barcode}"', p.cat, '${p.buy}', '${p.profit}', '${p.sell}', '${p.qty}'],
      ]);

  Future<void> exportTemplate() => shareCsv('asia-template.csv', [
        head,
        ['کابل شارژ نمونه', '1001', '="6260000000001"', 'کابل', '100000', '20', '120000', '10'],
      ]);

  Future<void> exportInvoices() => shareCsv('asia-invoices.csv', [
        ['شماره', 'تاریخ', 'مشتری', 'تلفن', 'پرداخت', 'جمع', 'تخفیف', 'مبلغ نهایی', 'مانده', 'وضعیت'],
        for (final v in invoices) ['${v.no}', en(shamsi(v.date)), v.customer, v.phone, v.pay == 'cash' ? 'نقد' : v.pay == 'card' ? 'کارت' : 'نسیه', '${v.sum}', '${v.discount}', '${v.total}', '${v.debt}', v.voided ? 'باطل' : 'عادی'],
      ]);

  Future<void> importProducts() async {
    final x = await openFile();
    if (x == null) return;
    var text = utf8.decode(await x.readAsBytes(), allowMalformed: true);
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    if (!mounted) return;
    if (text.contains('\uFFFD')) {
      snack(context, 'فایل UTF-8 نیست. در اکسل با Save As گزینه‌ی «CSV UTF-8» را انتخاب کنید.');
      return;
    }
    final first = text.split('\n').first;
    final d = [',', ';', '\t'].reduce((a, b) => first.split(a).length >= first.split(b).length ? a : b);
    final rows = parseCsv(text, d);
    if (!mounted) return;
    if (rows.length < 2) {
      snack(context, 'فایل خالی است یا خوانده نشد');
      return;
    }
    final hd = rows.first.map(hn).toList();
    int col(List<String> names) {
      for (final n in names) {
        final i = hd.indexOf(hn(n));
        if (i >= 0) return i;
      }
      return -1;
    }
    final cName = col(['نام', 'نام کالا', 'name', 'کالا', 'title']);
    final cCode = col(['کد', 'code']);
    final cBar = col(['بارکد', 'barcode']);
    final cCat = col(['دسته', 'دسته‌بندی', 'category']);
    final cBuy = col(['قیمت خرید', 'خرید', 'buy', 'cost']);
    final cProf = col(['درصد سود', 'سود', 'profit']);
    final cSell = col(['قیمت فروش', 'فروش', 'قیمت', 'price', 'sell']);
    final cQty = col(['موجودی', 'تعداد', 'qty', 'stock']);
    if (cName < 0) {
      snack(context, 'ستون «نام» پیدا نشد. ردیف اول فایل باید عنوان ستون‌ها باشد.');
      return;
    }
    String get(List<String> r, int c) => c >= 0 && c < r.length ? cleanCell(r[c]) : '';
    final data = <List<String>>[];
    var skip = 0;
    for (final r in rows.skip(1)) {
      if (get(r, cName).isEmpty) {
        skip++;
        continue;
      }
      data.add([get(r, cName), get(r, cCode), get(r, cBar), get(r, cCat), get(r, cBuy), get(r, cProf), get(r, cSell), get(r, cQty)]);
    }
    Product? find(List<String> m) {
      if (m[2].isNotEmpty) {
        final p = items.where((e) => e.barcode == m[2]).firstOrNull;
        if (p != null) return p;
      }
      if (m[1].isNotEmpty) {
        final p = items.where((e) => e.code == en(m[1])).firstOrNull;
        if (p != null) return p;
      }
      return items.where((e) => e.name == m[0]).firstOrNull;
    }
    final newCount = data.where((m) => find(m) == null).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ورود کالا از فایل'),
        content: Text('${fa('${data.length}')} ردیف خوانده شد:\n${fa('$newCount')} کالای جدید\n${fa('${data.length - newCount}')} کالای موجود که به‌روز می‌شود\n${fa('$skip')} ردیف بدون نام (نادیده گرفته می‌شود)\n\nپیشنهاد: اول از تنظیمات پشتیبان بگیرید.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('وارد کن')),
        ],
      ),
    );
    if (ok != true) return;
    var i = 0;
    for (final m in data) {
      var p = find(m);
      final isNew = p == null;
      p ??= Product(id: '${DateTime.now().microsecondsSinceEpoch}${i++}');
      final oldSell = p.sell, oldBuy = p.buy;
      p.name = m[0];
      if (cCode >= 0 && m[1].isNotEmpty) p.code = en(m[1]);
      if (cBar >= 0 && m[2].isNotEmpty) p.barcode = m[2];
      if (cCat >= 0 && m[3].isNotEmpty) p.cat = m[3];
      if (cBuy >= 0 && m[4].isNotEmpty) p.buy = pMoney(m[4]);
      if (cProf >= 0 && m[5].isNotEmpty) p.profit = pDbl(m[5]);
      if (cQty >= 0 && m[7].isNotEmpty) p.qty = pMoney(m[7]);
      if (cSell >= 0 && m[6].isNotEmpty) {
        p.sell = pMoney(m[6]);
      } else if (isNew && p.buy > 0) {
        p.sell = round100(p.buy * (1 + p.profit / 100));
      }
      if (isNew || p.sell != oldSell || p.buy != oldBuy) p.record();
      if (isNew) items.add(p);
    }
    await saveDb();
    if (mounted) snack(context, '${fa('$newCount')} کالای جدید و ${fa('${data.length - newCount}')} به‌روزرسانی انجام شد');
  }

  Widget tile(IconData i, String t, String sub, Future<void> Function() f) => Card(
        child: ListTile(leading: Icon(i, color: purple), title: Text(t), subtitle: Text(sub), onTap: () => guard(context, f)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('اکسل (CSV)')),
        body: ListView(padding: const EdgeInsets.all(8), children: [
          tile(Icons.file_upload, 'خروجی کالاها', 'فایل CSV از همه‌ی کالاها (قابل باز شدن در اکسل)', exportProducts),
          tile(Icons.campaign, 'خروجی برای ربات کانال', 'فقط کالاهای موجود (نام، دسته، قیمت فروش، عکس) بدون قیمت خرید و مشتری', exportBot),
          tile(Icons.receipt, 'خروجی فاکتورها', 'فهرست فاکتورها با جمع، تخفیف و مانده', exportInvoices),
          tile(Icons.description, 'فایل نمونه برای ورود', 'یک فایل با عنوان ستون‌ها و یک ردیف نمونه', exportTemplate),
          tile(Icons.file_download, 'ورود کالا از فایل', 'کالاهای فایل CSV را اضافه یا به‌روز می‌کند', importProducts),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'راهنما: ردیف اول فایل باید عنوان ستون‌ها باشد (نام، کد، بارکد، دسته، قیمت خرید، درصد سود، قیمت فروش، موجودی). فقط ستون «نام» الزامی است. کالایی که بارکد، کد یا نامش در برنامه باشد به‌روز می‌شود و در غیر این صورت اضافه می‌شود. فایل اکسل را با Save As به‌صورت «CSV UTF-8» ذخیره کنید. اگر بارکدها در اکسل به شکل 1.2E+12 درآمدند، ستون بارکد را قبل از وارد کردن اعداد روی حالت Text بگذارید.',
              style: TextStyle(height: 1.7, fontSize: 13),
            ),
          ),
        ]),
      );
}

// ---------------- Analysis ----------------
const _mn = ['فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'];
int _daysAgo(DateTime d) => DateTime.now().difference(d).inDays;

class MonthlyPage extends StatelessWidget {
  const MonthlyPage({super.key});
  @override
  Widget build(BuildContext context) {
    final now = Jalali.now();
    final keys = <List<int>>[];
    for (var i = 11; i >= 0; i--) {
      var m = now.month - i, y = now.year;
      while (m < 1) {
        m += 12;
        y--;
      }
      keys.add([y, m]);
    }
    final sales = <String, int>{}, prof = <String, int>{}, cnt = <String, int>{};
    for (final v in invoices) {
      if (v.voided) continue;
      final j = Jalali.fromDateTime(v.date);
      final k = '${j.year}-${j.month}';
      sales[k] = (sales[k] ?? 0) + v.total;
      prof[k] = (prof[k] ?? 0) + v.profit;
      cnt[k] = (cnt[k] ?? 0) + 1;
    }
    String kk(List<int> k) => '${k[0]}-${k[1]}';
    int pos(int? v) => (v ?? 0) < 0 ? 0 : (v ?? 0);
    var mx = 1;
    for (final k in keys) {
      if (pos(sales[kk(k)]) > mx) mx = pos(sales[kk(k)]);
    }
    Widget bar(int v, Color c) => Container(width: 9, height: 150.0 * v / mx, color: c);
    final rows = keys.reversed.where((k) => (cnt[kk(k)] ?? 0) > 0).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('فروش ماهانه')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                Container(width: 12, height: 12, color: purple),
                const SizedBox(width: 4),
                const Text('فروش', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 14),
                Container(width: 12, height: 12, color: Colors.green),
                const SizedBox(width: 4),
                const Text('سود', style: TextStyle(fontSize: 12)),
                const Spacer(),
                Text('بیشترین: ${money(mx == 1 ? 0 : mx)}', style: TextStyle(fontSize: 11, color: cSub)),
              ]),
              const SizedBox(height: 10),
              SizedBox(
                height: 150,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final k in keys)
                    Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [bar(pos(sales[kk(k)]), purple), const SizedBox(width: 1), bar(pos(prof[kk(k)]), Colors.green)])),
                ]),
              ),
              const Divider(height: 6),
              Row(children: [for (final k in keys) Expanded(child: Text(fa('${k[1]}'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)))]),
              Text('شماره‌ی ماه شمسی (۱۲ ماه اخیر)', style: TextStyle(fontSize: 10, color: cSub)),
            ]),
          ),
        ),
        if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('هنوز فروشی ثبت نشده'))),
        for (final k in rows)
          Card(
            child: ListTile(
              title: Text('${_mn[k[1] - 1]} ${fa('${k[0]}')}'),
              subtitle: Text('${fa('${cnt[kk(k)]}')} فاکتور • سود ${money(prof[kk(k)] ?? 0)}'),
              trailing: Text('${money(sales[kk(k)] ?? 0)} تومان', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        Padding(padding: EdgeInsets.all(8), child: Text('سود فقط برای کالاهایی حساب می‌شود که قیمت خرید دارند.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

class ProfitPage extends StatefulWidget {
  const ProfitPage({super.key});
  @override
  State<ProfitPage> createState() => _ProfitState();
}

class _ProfitState extends State<ProfitPage> {
  int period = 1;
  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final j = Jalali.fromDateTime(n);
    final from = period == 0 ? Jalali(j.year, j.month, 1).toDateTime() : (period == 1 ? n.subtract(const Duration(days: 90)) : null);
    final qty = <String, int>{}, rev = <String, int>{}, pr = <String, int>{}, nm = <String, String>{};
    for (final v in invoices) {
      if (v.voided || (from != null && v.date.isBefore(from))) continue;
      for (final l in v.lines) {
        final k = '${l['id']}';
        final q = netQ(l), pz = l['p'] as int, b = (l['b'] ?? 0) as int;
        nm[k] = '${l['name']}';
        qty[k] = (qty[k] ?? 0) + q;
        rev[k] = (rev[k] ?? 0) + q * pz;
        if (b > 0) pr[k] = (pr[k] ?? 0) + (pz - b) * q;
      }
    }
    final ks = qty.keys.toList()..sort((a, b) => (pr[b] ?? 0).compareTo(pr[a] ?? 0));
    final total = pr.values.fold<int>(0, (a, b) => a + b);
    const names = ['این ماه', '۳ ماه اخیر', 'همه'];
    return Scaffold(
      appBar: AppBar(title: const Text('سود هر کالا')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Wrap(spacing: 8, children: [for (var i = 0; i < 3; i++) ChoiceChip(label: Text(names[i]), selected: period == i, onSelected: (_) => setState(() => period = i))]),
        Card(child: ListTile(title: const Text('جمع سود کالاها'), trailing: Text('${money(total)} تومان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.green.shade700)))),
        if (ks.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('در این بازه فروشی نیست'))),
        for (final k in ks)
          Card(
            child: ListTile(
              title: Text(nm[k]!),
              subtitle: Text('فروش ${fa('${qty[k]}')} عدد • ${money(rev[k] ?? 0)}'),
              trailing: pr[k] == null
                  ? Text('بدون قیمت خرید', style: TextStyle(fontSize: 11, color: cSub))
                  : Text(money(pr[k]!), style: TextStyle(fontWeight: FontWeight.bold, color: pr[k]! < 0 ? Colors.red : Colors.green.shade700)),
            ),
          ),
        Padding(padding: EdgeInsets.all(8), child: Text('سود هر کالا بدون احتساب تخفیف فاکتور است.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

class DeadStockPage extends StatefulWidget {
  const DeadStockPage({super.key});
  @override
  State<DeadStockPage> createState() => _DeadState();
}

class _DeadState extends State<DeadStockPage> {
  int days = 60;
  @override
  Widget build(BuildContext context) {
    final last = <String, DateTime>{};
    for (final v in invoices) {
      if (v.voided) continue;
      for (final l in v.lines) {
        final k = '${l['id']}';
        final d = last[k];
        if (d == null || v.date.isAfter(d)) last[k] = v.date;
      }
    }
    final dead = <Product>[];
    for (final p in items) {
      if (p.qty <= 0) continue;
      final ref = last[p.id] ?? (p.hist.isNotEmpty ? (DateTime.tryParse('${p.hist.first['d']}') ?? p.updated) : p.updated);
      if (_daysAgo(ref) >= days) dead.add(p);
    }
    dead.sort((a, b) => (b.buy * b.qty).compareTo(a.buy * a.qty));
    final val = dead.fold<int>(0, (a, p) => a + p.buy * p.qty);
    return Scaffold(
      appBar: AppBar(title: const Text('کالاهای راکد')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Wrap(spacing: 8, children: [for (final d in const [30, 60, 90, 180]) ChoiceChip(label: Text('${fa('$d')} روز'), selected: days == d, onSelected: (_) => setState(() => days = d))]),
        Card(child: ListTile(title: Text('${fa('${dead.length}')} کالا بدون فروش در ${fa('$days')} روز اخیر'), subtitle: const Text('سرمایه‌ی خوابیده (به قیمت خرید)'), trailing: Text('${money(val)} تومان', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red)))),
        if (dead.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('کالای راکدی نیست'))),
        for (final p in dead)
          Card(
            child: ListTile(
              title: Text(p.name),
              subtitle: Text('موجودی ${fa('${p.qty}')} • ${last[p.id] == null ? 'تا حالا فروش نرفته' : 'آخرین فروش ${fa('${_daysAgo(last[p.id]!)}')} روز پیش'}'),
              trailing: Text(money(p.buy * p.qty), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        Padding(padding: EdgeInsets.all(8), child: Text('کالایی که هنوز فروخته نشده، از تاریخ ثبتش حساب می‌شود.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}

// ---------------- App lock ----------------
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool locked = st.pin != null;
  DateTime? left;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) left = DateTime.now();
    if (s == AppLifecycleState.resumed && st.pin != null && left != null && DateTime.now().difference(left!).inSeconds > 60) {
      setState(() => locked = true);
    }
  }
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        if (locked && st.pin != null) Positioned.fill(child: Overlay(initialEntries: [OverlayEntry(builder: (_) => PinPage(onOk: () => setState(() => locked = false)))])),
      ]);
}

class PinPage extends StatefulWidget {
  final VoidCallback onOk;
  const PinPage({super.key, required this.onOk});
  @override
  State<PinPage> createState() => _PinState();
}

class _PinState extends State<PinPage> {
  final c = TextEditingController();
  bool bad = false, show = false;
  void submit() {
    if (hashPin(en(c.text)) == st.pin) {
      widget.onOk();
    } else {
      setState(() {
        bad = true;
        c.clear();
      });
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/logo.png', height: 90),
                const SizedBox(height: 14),
                const Text('رمز برنامه را وارد کنید', style: TextStyle(fontSize: 18)),
                const SizedBox(height: 14),
                TextField(
                  controller: c,
                  autofocus: true,
                  obscureText: !show,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => submit(),
                  onChanged: (_) {
                    if (bad) setState(() => bad = false);
                  },
                  decoration: InputDecoration(border: const OutlineInputBorder(), suffixIcon: IconButton(icon: Icon(show ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => show = !show))),
                ),
                SizedBox(height: 28, child: bad ? const Center(child: Text('رمز اشتباه است', style: TextStyle(color: Colors.red))) : null),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: submit, child: const Padding(padding: EdgeInsets.all(8), child: Text('ورود', style: TextStyle(fontSize: 18))))),
              ]),
            ),
          ),
        ),
      );
}
