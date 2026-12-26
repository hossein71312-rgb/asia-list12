part of '../main.dart';

// ---------------- v1.5: expenses, quick sale, suppliers, cheques ----------------
String autoBackupDir = '';

/// Windows: one silent data backup per day in Documents/Asia Backup (last 7 kept).
Future<void> autoBackup() async {
  if (!Platform.isWindows) return;
  try {
    if (items.isEmpty && invoices.isEmpty) return;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/Asia Backup');
    await dir.create(recursive: true);
    autoBackupDir = dir.path;
    final j = Jalali.now();
    final name = 'auto-${j.year}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}.zip';
    final f = File('${dir.path}/$name');
    if (await f.exists()) return;
    final ar = Archive();
    for (final n in dataFiles) {
      final x = _f(n);
      if (await x.exists()) {
        final b = await x.readAsBytes();
        ar.addFile(ArchiveFile(n, b.length, b));
      }
    }
    final data = ZipEncoder().encode(ar);
    if (data == null) return;
    await f.writeAsBytes(data);
    final all = dir.listSync().whereType<File>().where((x) {
      final n = x.uri.pathSegments.last;
      return n.startsWith('auto-') && n.endsWith('.zip');
    }).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    while (all.length > 7) {
      await all.removeAt(0).delete();
    }
  } catch (e, s) {
    logErr(e, s);
  }
}

Future<String?> askPassword(BuildContext context, String title, {String hint = ''}) async {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, obscureText: true, decoration: InputDecoration(helperText: hint, helperMaxLines: 3)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('ادامه')),
      ],
    ),
  );
}

Future<void> shareBackup(BuildContext context) async {
  final pw = await askPassword(context, 'رمز فایل پشتیبان', hint: 'اختیاری. خالی یعنی بدون رمز. اگر رمز را فراموش کنید فایل باز نمی‌شود.');
  if (pw == null) return;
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
  final zip = ZipEncoder().encode(ar);
  if (zip == null) throw Exception('ساخت پشتیبان ناموفق بود');
  final data = pw.isEmpty ? zip : await sealFile(pw, zip);
  final tmp = await getTemporaryDirectory();
  final j = Jalali.now();
  final path = '${tmp.path}/asia-backup-${j.year}-${j.month}-${j.day}.${pw.isEmpty ? 'zip' : 'asiabak'}';
  await File(path).writeAsBytes(data);
  st.lastBackup = DateTime.now().toIso8601String();
  await saveSt();
  await xShareFiles([XFile(path)], text: 'پشتیبان لیست قیمت');
}

const dataFiles = ['sync.json', 'products.json', 'settings.json', 'invoices.json', 'customers.json', 'expenses.json', 'suppliers.json', 'cheques.json', 'trash.json', 'events.json'];
const expCats = ['اجاره', 'حقوق', 'قبض', 'حمل\u200cونقل', 'تعمیرات', 'سایر'];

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
                    await trashAdd('e', e.toJson());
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
      lines.add({'id': p.id, 'name': p.name, 'q': 1, 'p': p.sell, 'b': p.buy, 'w': p.warranty});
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
    await tx(() async {
      await saveDb();
      await saveSt();
      await saveInv();
    });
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
            await trashAdd('s', s.toJson());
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
                  await trashAdd('q', c.toJson());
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
