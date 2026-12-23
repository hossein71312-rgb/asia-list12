part of '../main.dart';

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
    final sent = await botSentIds();
    for (final p in list) {
      String? ph;
      final f = p.photoFile;
      if (f != null && f.existsSync()) {
        final b = await f.readAsBytes();
        ph = p.photo;
        ar.addFile(ArchiveFile('photos/$ph', b.length, b));
      }
      out.add({'id': p.id, 'name': p.name, 'cat': p.cat, 'sell': p.sell, 'photo': ph, 'new': sent != null && !sent.contains(p.id)});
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
    await botMarkSent(list.map((p) => p.id));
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
