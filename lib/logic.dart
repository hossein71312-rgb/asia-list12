// کتاب‌خانه‌ی منطق (بدون Flutter): مدل‌ها، داده‌های در حافظه و توابع کمکی.
// چون به Flutter وابسته نیست، تست‌های خودکار (test/run_tests.dart) مستقیم روی آن اجرا می‌شوند.
import 'dart:io';

const _fd = '۰۱۲۳۴۵۶۷۸۹', _ad = '٠١٢٣٤٥٦٧٨٩';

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

class Product {
  String id, name, code, barcode, cat;
  String note = ''; // ویژگی
  int warranty = 0; // ماه
  int buy, sell, sell2, qty;
  double profit;
  String? photo;
  DateTime updated;
  List<Map<String, dynamic>> hist;
  Product({required this.id, this.name = '', this.code = '', this.barcode = '', this.cat = '', this.buy = 0, this.sell = 0, this.sell2 = 0, this.qty = 0, this.profit = 20, this.photo, DateTime? updated, List<Map<String, dynamic>>? hist})
      : updated = updated ?? DateTime.now(),
        hist = hist ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'code': code, 'barcode': barcode, 'cat': cat, 'buy': buy, 'sell': sell, 'sell2': sell2, 'qty': qty, 'profit': profit, 'photo': photo, 'updated': updated.toIso8601String(), 'hist': hist, 'note': note, 'wm': warranty};
  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'], name: j['name'] ?? '', code: j['code'] ?? '', barcode: j['barcode'] ?? '', cat: j['cat'] ?? '',
        buy: j['buy'] ?? 0, sell: j['sell'] ?? 0, sell2: j['sell2'] ?? 0, qty: j['qty'] ?? 0, profit: (j['profit'] ?? 20).toDouble(), photo: j['photo'],
        updated: DateTime.tryParse(j['updated'] ?? ''), hist: List<Map<String, dynamic>>.from((j['hist'] ?? []).map((e) => Map<String, dynamic>.from(e))))
        ..note = j['note'] ?? ''
        ..warranty = j['wm'] ?? 0;
  void record() {
    updated = DateTime.now();
    hist.add({'d': updated.toIso8601String(), 's': sell, 'b': buy});
  }
  File? get photoFile => photo == null ? null : File('${docDir.path}/photos/$photo');
  bool get low => qty <= st.low;
}

class Settings {
  String shop, phone, address, footer;
  String? logo, lastBackup, pin, pinLock;
  int pinFails = 0, fontFamily = 0, textColor = 0;
  bool? cardView; // null یعنی پیش‌فرض: ویندوز کارتی، گوشی لیستی
  int low, nextNo, themeColor, themeMode, themeLook, themeDensity, textSize;
  Settings({this.shop = 'فروشگاه من', this.phone = '', this.address = '', this.footer = 'با تشکر از خرید شما', this.logo, this.lastBackup, this.pin, this.low = 3, this.nextNo = 1001, this.themeColor = 0, this.themeMode = 0, this.themeLook = 0, this.themeDensity = 1, this.textSize = 1});
  Map<String, dynamic> toJson() => {'shop': shop, 'phone': phone, 'address': address, 'footer': footer, 'logo': logo, 'lastBackup': lastBackup, 'pin': pin, 'pinLock': pinLock, 'pinFails': pinFails, 'ff': fontFamily, 'fc': textColor, 'cards': cardView, 'low': low, 'nextNo': nextNo, 'tc': themeColor, 'tm': themeMode, 'tl': themeLook, 'td': themeDensity, 'tz': textSize};
  factory Settings.fromJson(Map<String, dynamic> j) => Settings(shop: j['shop'] ?? '', phone: j['phone'] ?? '', address: j['address'] ?? '', footer: j['footer'] ?? '', logo: j['logo'], lastBackup: j['lastBackup'], pin: j['pin'], low: j['low'] ?? 3, nextNo: j['nextNo'] ?? 1001, themeColor: j['tc'] ?? 0, themeMode: j['tm'] ?? 0, themeLook: j['tl'] ?? 0, themeDensity: j['td'] ?? 1, textSize: j['tz'] ?? 1)
    ..pinLock = j['pinLock']
    ..pinFails = j['pinFails'] ?? 0
    ..fontFamily = j['ff'] ?? 0
    ..textColor = j['fc'] ?? 0
    ..cardView = j['cards'];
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

Product? prod(String id) => items.where((e) => e.id == id).firstOrNull;
String hn(String s) => norm(s).replaceAll('\u200c', ' ').replaceAll(RegExp(r'\s+'), ' ');
int pMoney(String s) {
  final d = double.tryParse(en(s).replaceAll(RegExp(r'[,،\s]'), ''));
  return d == null ? 0 : d.round();
}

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
