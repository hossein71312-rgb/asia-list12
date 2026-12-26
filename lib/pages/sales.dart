part of '../main.dart';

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
        lines.add({'id': l['id'], 'name': l['name'], 'q': l['q'], 'p': l['p'], 'b': l['b'] ?? 0, 'w': l['w'] ?? 0});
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
      lines.add({'id': p.id, 'name': p.name, 'q': 1, 'p': priceOf(p), 'b': p.buy, 'w': p.warranty});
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

  void addQty(Product p, int n) {
    int total() => lines.fold<int>(0, (a, l) => a + (l['q'] as int));
    for (var k = 0; k < n; k++) {
      final before = total();
      add(p);
      if (total() == before) break;
    }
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
    await tx(() async {
      await saveCust();
      await saveDb();
      await saveSt();
      await saveInv();
    });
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
            if (!Platform.isWindows) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: 'افزودن با صدا', onPressed: () => voiceSale(context, addQty), icon: const Icon(Icons.mic)),
            ],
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
      color: head ? Color.alphaBlend(brand.withAlpha(34), Colors.white) : null,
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
    await tx(() async {
      await saveDb();
      await saveInv();
    });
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
    await tx(() async {
      await saveDb();
      await saveInv();
    });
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
