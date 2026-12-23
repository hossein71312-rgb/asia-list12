part of '../main.dart';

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
        Card(child: ListTile(leading: Icon(Icons.query_stats, color: purple), title: const Text('پیش‌بینی موجودی (چه چیزی تمام می‌شود؟)'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForecastPage())))),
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
