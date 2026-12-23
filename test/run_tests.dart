// تست‌های خودکار برنامه‌ی آسیا — منطق فاکتور، موجودی و همگام‌سازی.
// اجرا: dart run test/run_tests.dart   (گیت‌هاب این را قبل از ساخت APK اجرا می‌کند)
import 'dart:io';

import '../lib/forecast.dart';
import '../lib/journal.dart';
import '../lib/secure.dart';
import '../lib/logic.dart';
import '../lib/sync_core.dart';
import '../lib/voice.dart';

int _pass = 0;
final List<String> _fail = [];

void check(String name, Object? got, Object? want) {
  if ('$got' == '$want') {
    _pass++;
  } else {
    _fail.add('✗ $name\n    انتظار: $want\n    نتیجه:  $got');
  }
}

Product P(String id, int qty, {String name = 'کالا'}) => Product(id: id, name: name, sell: 1000, buy: 600, qty: qty);

Invoice sale(DateTime d, {int no = 1001, int q = 3, int price = 1000, int discount = 0, int? paid, String pid = 'p1'}) {
  final v = Invoice(no: no, date: d, lines: [
    {'id': pid, 'name': 'کالا', 'q': q, 'p': price, 'b': 600}
  ], discount: discount);
  v.paid = paid ?? v.total;
  return v;
}

// یک «دستگاه» برای تست همگام‌سازی (گوشی یا ویندوز)
class Dev {
  final SyncState s;
  SyncData data;
  late final SyncEngine e;
  Dev(String id, this.data) : s = SyncState(self: id, name: id, code: '123456') {
    e = SyncEngine(s, () => data, (d) async => data = d, (x) async {});
  }
  Map<String, dynamic> get prod1 => data.products.firstWhere((p) => p['id'] == 'p1');
  int qty([String id = 'p1']) => data.products.firstWhere((p) => p['id'] == id)['qty'] as int;
  bool has(String id) => data.products.any((p) => p['id'] == id);
  Future<void> pull(Dev from) async => e.mergeIn(await from.e.package());
}

Future<void> tick() => Future.delayed(const Duration(milliseconds: 4));

// دو دستگاه با کالای p1 و موجودی ۱۰ که همگام شده‌اند
Future<List<Dev>> twoDevices() async {
  final a = Dev('A', SyncData(products: [P('p1', 10).toJson()]));
  final b = Dev('B', SyncData());
  await b.pull(a);
  await tick();
  await a.pull(b);
  await tick();
  return [a, b];
}

Future<void> main() async {
  // ---------- ابزارهای کمکی ----------
  check('اعداد فارسی', fa('1234'), '۱۲۳۴');
  check('اعداد انگلیسی', en('۱۲۳٤٥'), '12345');
  check('جداکننده‌ی هزار', money(1234567), '۱,۲۳۴,۵۶۷');
  check('مبلغ منفی', money(-1500), '-۱,۵۰۰');
  check('خواندن عدد از متن', pInt('۱,۲۰۰ تومان'), 1200);

  // ---------- فاکتور ----------
  items = [P('p1', 7)]; // ۱۰ تا بوده، ۳ تا فروخته شده
  var v = sale(DateTime(2026, 1, 1), discount: 200, paid: 0);
  check('جمع فاکتور', v.sum, 3000);
  check('مبلغ نهایی با تخفیف', v.total, 2800);
  check('بدهی وقتی چیزی پرداخت نشده', v.debt, 2800);
  check('سود فاکتور', v.profit, 1000);
  v.paid = 2800;
  check('بدهی وقتی کامل پرداخت شده', v.debt, 0);
  v.voided = true;
  check('فاکتور ابطال‌شده بدهی ندارد', v.debt, 0);

  // برگشت جزئی: نقدی
  items = [P('p1', 7)];
  v = sale(DateTime(2026, 1, 2));
  v.applyReturn({0: 1});
  check('برگشت ۱ از ۳ → موجودی ۸', items.first.qty, 8);
  check('برگشت → جمع جدید', v.total, 2000);
  check('برگشت → مبلغ پرداختی (۱۰۰۰ برگشت داده شد)', v.paid, 2000);
  check('برگشت → بدهی صفر', v.debt, 0);
  check('برگشت → یک ردیف در تاریخچه', v.rets.length, 1);
  check('برگشت → تعداد خالص خط', netQ(v.lines.first), 2);

  // برگشت با تخفیف
  items = [P('p1', 7)];
  v = sale(DateTime(2026, 1, 3), discount: 300);
  check('برگشت با تخفیف → مبلغ بازپرداخت', v.refundFor({0: 1}), 900);
  v.applyReturn({0: 1});
  check('برگشت با تخفیف → تخفیف جدید', v.discount, 200);
  check('برگشت با تخفیف → بدهی صفر', v.debt, 0);

  // برگشت از فاکتور نسیه: از بدهی کم می‌شود، نه از صندوق
  items = [P('p1', 7)];
  v = sale(DateTime(2026, 1, 4), paid: 0);
  v.applyReturn({0: 1});
  check('نسیه → بدهی ۲۰۰۰ می‌شود', v.debt, 2000);
  check('نسیه → پرداختی منفی نمی‌شود', v.paid, 0);

  // برگشت همه
  items = [P('p1', 7)];
  v = sale(DateTime(2026, 1, 5));
  v.applyReturn({0: 3});
  check('برگشت کامل → موجودی ۱۰', items.first.qty, 10);
  check('برگشت کامل → جمع صفر', v.total, 0);
  check('برگشت کامل → بدهی صفر', v.debt, 0);

  // دو بار برگشت پشت سر هم
  items = [P('p1', 7)];
  v = sale(DateTime(2026, 1, 6));
  v.applyReturn({0: 1});
  v.applyReturn({0: 1});
  check('دو برگشت → موجودی ۹', items.first.qty, 9);
  check('دو برگشت → تعداد خالص ۱', netQ(v.lines.first), 1);

  // ذخیره و بازخوانی
  final back = Invoice.fromJson(v.toJson());
  check('بازخوانی فاکتور → جمع', back.total, v.total);
  check('بازخوانی فاکتور → سابقه‌ی برگشت', back.rets.length, 2);
  final old = Invoice.fromJson({'no': 5, 'date': DateTime(2025).toIso8601String(), 'lines': [{'id': 'x', 'name': 'k', 'q': 2, 'p': 500}]});
  check('فاکتور قدیمی بدون «پرداخت» → پرداخت‌شده حساب می‌شود', old.debt, 0);

  // کالا
  final pr = Product.fromJson(P('p9', 4, name: 'کابل').toJson());
  check('ذخیره و بازخوانی کالا', '${pr.name}/${pr.qty}/${pr.sell}', 'کابل/4/1000');
  st = Settings(low: 3);
  check('کالای کم‌موجودی (۳ یا کمتر)', P('a', 3).low, true);
  check('کالای کافی', P('a', 4).low, false);

  // ---------- همگام‌سازی ----------
  // فروش روی هر دو دستگاه → موجودی با هم جمع می‌شود
  var d = await twoDevices();
  var a = d[0], b = d[1];
  check('شروع: موجودی روی B', b.qty(), 10);
  a.prod1['qty'] = 7; // A سه تا فروخت
  await tick();
  b.prod1['qty'] = 8; // B دو تا فروخت
  await tick();
  await a.pull(b);
  await tick();
  await b.pull(a);
  check('فروش روی هر دو → موجودی A', a.qty(), 5);
  check('فروش روی هر دو → موجودی B', b.qty(), 5);

  // ورود کالا و فروش همزمان
  d = await twoDevices();
  a = d[0];
  b = d[1];
  a.prod1['qty'] = 20; // A ده تا خرید
  b.prod1['qty'] = 9; // B یکی فروخت
  await tick();
  await a.pull(b);
  await b.pull(a);
  check('خرید روی A و فروش روی B → ۱۹', a.qty(), 19);
  check('همان عدد روی B', b.qty(), 19);

  // آخرین ویرایش برنده می‌شود
  d = await twoDevices();
  a = d[0];
  b = d[1];
  a.prod1['name'] = 'نام A';
  await a.e.note();
  await tick();
  b.prod1['name'] = 'نام B';
  await b.e.note();
  await tick();
  await a.pull(b);
  await b.pull(a);
  check('دو ویرایش → آخرین برنده (A)', a.prod1['name'], 'نام B');
  check('دو ویرایش → آخرین برنده (B)', b.prod1['name'], 'نام B');

  // همگام‌سازی دو بار پشت سر هم، چیزی را تغییر نمی‌دهد
  d = await twoDevices();
  a = d[0];
  b = d[1];
  a.prod1['qty'] = 6;
  await tick();
  await b.pull(a);
  await b.pull(a);
  await b.pull(a);
  check('تکرار همگام‌سازی → موجودی ثابت', b.qty(), 6);
  check('تکرار همگام‌سازی → کالای تکراری نمی‌سازد', b.data.products.length, 1);

  // کالای حذف‌شده برنمی‌گردد
  d = await twoDevices();
  a = d[0];
  b = d[1];
  a.data.products.clear(); // A حذف کرد
  await a.e.note();
  await tick();
  await b.pull(a);
  check('حذف روی A → روی B هم حذف شد', b.has('p1'), false);
  await a.pull(b);
  await b.pull(a);
  check('کالای حذف‌شده زنده نمی‌شود (A)', a.has('p1'), false);
  check('کالای حذف‌شده زنده نمی‌شود (B)', b.has('p1'), false);

  // بازیابی: کالای حذف‌شده با موجودی قبلی برگردد (نه دو برابر)
  d = await twoDevices();
  a = d[0];
  b = d[1];
  final saved = Map<String, dynamic>.from(a.prod1); // مثل سطل بازیافت
  a.data.products.clear();
  await a.e.note();
  await tick();
  await b.pull(a);
  await tick();
  a.data.products.add(saved); // بازیابی
  await a.e.note();
  await tick();
  await b.pull(a);
  await a.pull(b);
  check('بازیابی → کالا روی B برگشت', b.has('p1'), true);
  check('بازیابی → کالا روی A هست', a.has('p1'), true);
  check('بازیابی → موجودی دو برابر نشد (A)', a.qty(), 10);
  check('بازیابی → موجودی دو برابر نشد (B)', b.qty(), 10);

  // فاکتور
  d = await twoDevices();
  a = d[0];
  b = d[1];
  final t1 = DateTime(2026, 3, 1, 10).toIso8601String();
  final t2 = DateTime(2026, 3, 1, 11).toIso8601String();
  a.data.invoices.add(sale(DateTime.parse(t1), no: 1001).toJson());
  b.data.invoices.add(sale(DateTime.parse(t2), no: 1001).toJson()); // همان شماره، فاکتور دیگر
  await tick();
  await a.pull(b);
  await b.pull(a);
  check('دو فاکتور هم‌شماره → هر دو می‌مانند', a.data.invoices.length, 2);
  final nos = a.data.invoices.map((x) => x['no']).toSet();
  check('شماره‌ها یکتا می‌شوند', nos.length, 2);
  check('هر دو دستگاه فاکتورها را یکسان دارند', b.data.invoices.length, 2);
  await b.pull(a);
  check('همگام‌سازی دوباره فاکتور تکراری نمی‌سازد', b.data.invoices.length, 2);

  // پرداخت روی یک دستگاه، ابطال روی دستگاه دیگر
  d = await twoDevices();
  a = d[0];
  b = d[1];
  final inv = sale(DateTime(2026, 4, 1), paid: 0).toJson();
  a.data.invoices.add(Map<String, dynamic>.from(inv));
  await tick();
  await b.pull(a);
  final onA = a.data.invoices.first;
  onA['pays'] = [
    {'d': DateTime(2026, 4, 2).toIso8601String(), 'a': 1000}
  ];
  onA['paid'] = 1000;
  await tick();
  await b.pull(a);
  check('پرداخت روی A → روی B دیده می‌شود', b.data.invoices.first['paid'], 1000);


  // ---------- پیش‌بینی موجودی ----------
  final now = DateTime(2026, 6, 30);
  items = [P('f1', 5), P('f2', 100), P('f3', 0), P('f4', 4)];
  final invs = [
    sale(DateTime(2026, 6, 20), no: 1, q: 30, pid: 'f1'), // ۳۰ تا در ۳۰ روز → روزی ۱ تا
    sale(DateTime(2026, 6, 25), no: 2, q: 3, pid: 'f2'),
    sale(DateTime(2026, 6, 26), no: 3, q: 6, pid: 'f3'),
    sale(DateTime(2026, 1, 1), no: 4, q: 50, pid: 'f4'), // خیلی قدیمی
  ];
  var fc = forecastStock(items, invs, now);
  check('پیش‌بینی: فقط کالاهای رو به اتمام', fc.map((x) => x.p.id).toList(), ['f3', 'f1']);
  check('پیش‌بینی: روز باقی‌مانده f1', fc.last.daysLeft!.round(), 5);
  check('پیش‌بینی: خرید پیشنهادی f1 (۳۰ روز − موجودی ۵)', fc.last.suggest, 25);
  check('پیش‌بینی: کالای تمام‌شده اول لیست', fc.first.daysLeft!.round(), 0);
  check('پیش‌بینی: فروش قدیمی حساب نمی‌شود', fc.any((x) => x.p.id == 'f4'), false);
  invs[0].voided = true;
  check('پیش‌بینی: فاکتور ابطال‌شده حساب نمی‌شود', forecastStock(items, invs, now).any((x) => x.p.id == 'f1'), false);
  invs[0].voided = false;
  items = [P('f1', 5)];
  invs[0].applyReturn({0: 20});
  check('پیش‌بینی: برگشتی از فروش کم می‌شود', soldInWindow(invs, now, 30)['f1'], 10);


  // ---------- دستور صوتی ----------
  String vp(String s) {
    final v = parseVoice(s);
    return '${v.qty}|${v.name}';
  }

  check('صدا: دو تا کابل شارژ', vp('دو تا کابل شارژ'), '2|کابل شارژ');
  check('صدا: رقم فارسی', vp('۳ عدد باتری'), '3|باتری');
  check('صدا: بیست و پنج', vp('بیست و پنج تا کابل'), '25|کابل');
  check('صدا: بدون عدد → یکی', vp('کابل شارژ'), '1|کابل شارژ');
  check('صدا: عدد آخر جمله', vp('کابل شارژ پنج تا'), '5|کابل شارژ');
  check('صدا: صد تا', vp('صد تا سیم'), '100|سیم');
  check('صدا: «ی» عربی', vp('دو تا كابل'), '2|کابل');
  check('صدا: خالی', vp(''), '1|');
  final vl = [P('v1', 5, name: 'کابل شارژ تایپ سی'), P('v2', 5, name: 'کابل شارژ'), P('v3', 5, name: 'باتری قلمی'), P('v4', 5, name: 'هدفون')];
  check('تطبیق: نام دقیق اول', matchProducts('کابل شارژ', vl).map((p) => p.id).toList(), ['v2', 'v1']);
  check('تطبیق: بخشی از نام', matchProducts('باتری', vl).map((p) => p.id).toList(), ['v3']);
  check('تطبیق: پیدا نشد', matchProducts('ماوس', vl).length, 0);

  // ---------- رمز و ذخیره‌ی یک‌جا ----------
  final ph = await makePinHash('1234');
  check('رمز درست', await checkPinHash('1234', ph), true);
  check('رمز غلط', await checkPinHash('1235', ph), false);
  final box = await sealFile('abc', [1, 2, 3]);
  check('پشتیبان رمزدار باز می‌شود', await openSealedFile('abc', box), [1, 2, 3]);
  var rejected = false;
  try {
    await openSealedFile('abd', box);
  } catch (_) {
    rejected = true;
  }
  check('رمز غلط پشتیبان رد می‌شود', rejected, true);
  final tmp = await Directory.systemTemp.createTemp('asia');
  await File('${tmp.path}/old.json').writeAsString('x');
  await commitFiles(tmp.path, {'a.json': [49], 'b.json': [50]}, ['old.json']);
  check('ذخیره‌ی یک‌جا', '${File('${tmp.path}/a.json').readAsStringSync()}${File('${tmp.path}/b.json').readAsStringSync()}', '12');
  check('حذف در همان تراکنش', File('${tmp.path}/old.json').existsSync(), false);
  await tmp.delete(recursive: true);

  // ---------- نتیجه ----------
  stdout.writeln('تست‌های موفق: $_pass');
  if (_fail.isNotEmpty) {
    stdout.writeln('تست‌های ناموفق: ${_fail.length}');
    for (final f in _fail) {
      stdout.writeln(f);
    }
    exit(1);
  }
  stdout.writeln('همه‌ی تست‌ها درست بود ✓');
}
