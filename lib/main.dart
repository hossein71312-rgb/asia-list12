import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart' show Sha256;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'logic.dart';
export 'logic.dart';
import 'journal.dart';
import 'secure.dart';
import 'notify.dart';
import 'sync.dart';
import 'trash.dart';
import 'v19.dart';
import 'voice.dart';
import 'voice_ui.dart';
import 'assistant.dart';
import 'v16.dart';

part 'pages/home.dart';
part 'pages/products.dart';
part 'pages/sales.dart';
part 'pages/settings.dart';
part 'pages/stock_report.dart';
part 'pages/print.dart';
part 'pages/money.dart';
part 'pages/customers.dart';
part 'pages/excel_analysis.dart';
part 'pages/lock.dart';
part 'pages/extras.dart';
part 'pages/poster.dart';

class Pal {
  final String name;
  final Color color;
  const Pal(this.name, this.color);
}

const pals = [
  Pal('سبزآبی', Color(0xFF0D9488)),
  Pal('آبی', Color(0xFF1565C0)),
  Pal('سبز', Color(0xFF2E7D32)),
  Pal('فیروزه\u200cای', Color(0xFF00796B)),
  Pal('نارنجی', Color(0xFFD84315)),
  Pal('قرمز', Color(0xFFC62828)),
  Pal('صورتی', Color(0xFFC2185B)),
  Pal('سرمه\u200cای', Color(0xFF283593)),
  Pal('قهوه\u200cای', Color(0xFF5D4037)),
  Pal('خاکستری', Color(0xFF455A64)),
  Pal('بنفش', Color(0xFF7B2FA0)),
];
const themeLooks = ['ملایم', 'پررنگ', 'گویا', 'خنثی'];
Color brand = pals[0].color;
Color purple = pals[0].color;
Color barColor = pals[0].color;
bool darkUi = false;
Color get cFill => darkUi ? const Color(0xFF1E293B) : Colors.white;
// پالت طراحی جدید (هم‌سبک slate/teal/amber)
const cSlate50 = Color(0xFFF8FAFC), cSlate100 = Color(0xFFF1F5F9), cSlate200 = Color(0xFFE2E8F0), cSlate400 = Color(0xFF94A3B8), cSlate500 = Color(0xFF64748B), cSlate800 = Color(0xFF1E293B), cSlate900 = Color(0xFF0F172A);
const cAmber = Color(0xFFFBBF24);
Color get cLine => darkUi ? const Color(0xFF334155) : cSlate100;
Color get cBrandSoft => darkUi ? Color.alphaBlend(brand.withAlpha(60), cSlate800) : Color.alphaBlend(brand.withAlpha(26), Colors.white);
Color get cBrandDeep => Color.lerp(brand, Colors.black, 0.18) ?? brand;
/// null یعنی فونت خود گوشی.
const fontChoices = <(String, String?)>[('پیش‌فرض گوشی', null), ('وزیرمتن', 'Vazirmatn'), ('نسخ', 'NotoNaskh'), ('مرکزی', 'Markazi'), ('لاله‌زار', 'Lalezar')];

/// هر رنگ یک نسخه برای حالت روشن و یکی برای تیره دارد تا نوشته هیچ‌وقت هم‌رنگ زمینه نشود.
const textColors = <(String, Color, Color)>[
  ('پیش‌فرض', cSlate800, Colors.white),
  ('مشکی / سفید', Colors.black, Colors.white),
  ('سرمه‌ای', Color(0xFF1A237E), Color(0xFFC5CAE9)),
  ('سبز', Color(0xFF1B5E20), Color(0xFFC8E6C9)),
  ('قهوه‌ای', Color(0xFF4E342E), Color(0xFFD7CCC8)),
  ('بنفش', Color(0xFF4A148C), Color(0xFFE1BEE7)),
];

String? get appFont => fontChoices[st.fontFamily.clamp(0, fontChoices.length - 1)].$2;
Color get cText {
  final c = textColors[st.textColor.clamp(0, textColors.length - 1)];
  return darkUi ? c.$3 : c.$2;
}
Color get cSub => darkUi ? Colors.white70 : cSlate500;
Color get cTint => cBrandSoft;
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
    barColor = Color.alphaBlend(brand.withAlpha(120), cSlate900);
  } else {
    purple = brand;
    barColor = brand;
  }
}

ThemeData buildTheme() {
  const variants = [DynamicSchemeVariant.tonalSpot, DynamicSchemeVariant.vibrant, DynamicSchemeVariant.expressive, DynamicSchemeVariant.neutral];
  var look = st.themeLook;
  if (look < 0 || look >= variants.length) look = 0;
  final bg = darkUi ? cSlate900 : cSlate50;
  final surf = darkUi ? cSlate800 : Colors.white;
  final line = darkUi ? const Color(0xFF334155) : cSlate200;
  final prim = darkUi ? purple : brand;
  final dens = st.themeDensity == 0 ? VisualDensity.compact : (st.themeDensity == 2 ? VisualDensity.comfortable : VisualDensity.standard);
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: darkUi ? Brightness.dark : Brightness.light, dynamicSchemeVariant: variants[look])
      .copyWith(primary: prim, onPrimary: Colors.white, surface: surf, secondaryContainer: cBrandSoft, onSecondaryContainer: darkUi ? Colors.white : cBrandDeep, onSurface: cText);
  final r12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const btnText = TextStyle(fontWeight: FontWeight.w800, fontSize: 14);
  OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  final base = ThemeData(
    fontFamily: appFont,
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: dens,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: barColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: surf,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: cLine)),
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), selectedTileColor: cBrandSoft),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: darkUi ? const Color(0xFF162032) : cSlate50,
      labelStyle: TextStyle(color: cSub, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: darkUi ? Colors.white38 : cSlate400),
      border: ob(line),
      enabledBorder: ob(line),
      focusedBorder: ob(prim, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: r12, textStyle: btnText, elevation: 0)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(shape: r12, textStyle: btnText, elevation: 0)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: r12, textStyle: btnText, side: BorderSide(color: line))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: r12, textStyle: btnText)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: cAmber, foregroundColor: cSlate900, shape: CircleBorder(), elevation: 6),
    chipTheme: ChipThemeData(
      shape: StadiumBorder(side: BorderSide(color: line)),
      side: BorderSide(color: line),
      backgroundColor: surf,
      selectedColor: cBrandSoft,
      labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cText),
    ),
    dialogTheme: DialogThemeData(backgroundColor: surf, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cText)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surf, surfaceTintColor: Colors.transparent, showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: cSlate800, shape: r12),
    drawerTheme: DrawerThemeData(backgroundColor: surf, surfaceTintColor: Colors.transparent),
    popupMenuTheme: PopupMenuThemeData(color: surf, surfaceTintColor: Colors.transparent, shape: r12),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: surf, surfaceTintColor: Colors.transparent, indicatorColor: cBrandSoft, elevation: 0),
    dividerTheme: DividerThemeData(color: cLine, space: 1),
  );
  return base.copyWith(textTheme: base.textTheme.apply(bodyColor: cText, displayColor: cText));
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
const appVer = '1.9.1';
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

File _f(String n) => File('${docDir.path}/$n');
Map<String, List<int>>? _tx;

/// همه‌ی ذخیره‌های داخل f یک‌جا ثبت می‌شوند.
Future<void> tx(Future<void> Function() f) async {
  if (_tx != null) return f();
  final batch = _tx = <String, List<int>>{};
  try {
    await f();
  } finally {
    _tx = null;
  }
  await commitFiles(docDir.path, batch);
  syncHook();
}

Future<void> _w(String n, String data) async {
  final batch = _tx;
  if (batch != null && n != 'sync.json') {
    batch[n] = utf8.encode(data);
    return;
  }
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
  await recoverCommit(docDir.path);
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
  await loadTrash();
  await syncInit();
}
/// بعد از ۵ رمز اشتباه، ورود برای مدتی (هر بار طولانی‌تر) بسته می‌شود.
Future<String?> verifyPin(String pin) async {
  final until = DateTime.tryParse(st.pinLock ?? '');
  if (until != null && DateTime.now().isBefore(until)) {
    return 'به خاطر تلاش زیاد، ${fa('${until.difference(DateTime.now()).inSeconds + 1}')} ثانیه صبر کنید';
  }
  if (st.pin != null && await checkPinHash(pin, st.pin!)) {
    st.pinFails = 0;
    st.pinLock = null;
    await saveSt();
    return null;
  }
  st.pinFails++;
  if (st.pinFails >= 5) {
    final sec = 30 * (1 << (st.pinFails - 5).clamp(0, 7));
    st.pinLock = DateTime.now().add(Duration(seconds: sec)).toIso8601String();
  }
  await saveSt();
  return 'رمز اشتباه است';
}

Future<bool> checkLegacyPin(String pin, String stored) async {
  final h = await Sha256().hash(utf8.encode('asia-v1:$pin'));
  return h.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join() == stored;
}

/// رمزهای ساخته‌شده با نسخه‌ی قبل: اگر درست وارد شود به قالب جدید تبدیل می‌شود.
Future<void> upgradeOldPin(String pin) async {
  final old = st.pin;
  if (old == null || old.startsWith('v2')) return;
  if (await checkLegacyPin(pin, old)) st.pin = await makePinHash(pin);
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
  syncAutoStart();
  autoBackup();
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
                child: Directionality(textDirection: TextDirection.rtl, child: LockGate(child: w!)),
              );
            },
            home: const Home(),
          );
        },
      );
}
