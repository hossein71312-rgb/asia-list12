part of '../main.dart';

// ---------------- گارانتی، قیمت گروهی، کاتالوگ ----------------
class WarrantyPage extends StatefulWidget {
  const WarrantyPage({super.key});
  @override
  State<WarrantyPage> createState() => _WarrantyState();
}

class _WarrantyState extends State<WarrantyPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final key = en(q).trim().toLowerCase();
    final rows = <Widget>[];
    for (final v in invoices.reversed) {
      if (v.voided) continue;
      for (final l in v.lines) {
        final m = (l['w'] ?? 0) as int;
        if (m <= 0 || netQ(l) <= 0) continue;
        if (key.isNotEmpty && !'${v.no} ${v.customer} ${v.phone} ${l['name']}'.toLowerCase().contains(key)) continue;
        final end = DateTime(v.date.year, v.date.month + m, v.date.day);
        final ok = DateTime.now().isBefore(end.add(const Duration(days: 1)));
        rows.add(ListTile(
          leading: Icon(ok ? Icons.verified : Icons.cancel, color: ok ? Colors.green : Colors.red),
          title: Text('${l['name']}'),
          subtitle: Text('فاکتور ${fa('${v.no}')} • ${v.customer} ${fa(v.phone)}\nخرید ${shamsi(v.date)} • تا ${shamsi(end)}'),
          trailing: Text(ok ? 'دارد' : 'تمام شده'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(v))),
        ));
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('گارانتی')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: TextField(decoration: const InputDecoration(hintText: 'شماره فاکتور، مشتری، تلفن یا کالا'), onChanged: (v) => setState(() => q = v))),
        Expanded(child: rows.isEmpty ? const Center(child: Text('موردی نیست')) : ListView(children: rows)),
      ]),
    );
  }
}

class BulkPricePage extends StatefulWidget {
  final List<Product> list; // کالاهای انتخاب‌شده، یا همه
  const BulkPricePage(this.list, {super.key});
  @override
  State<BulkPricePage> createState() => _BulkState();
}

class _BulkState extends State<BulkPricePage> {
  static Map<String, List<int>>? undo; // تا وقتی برنامه باز است
  final c = TextEditingController();
  String? cat;

  double get pct => double.tryParse(en(c.text).replaceAll('٫', '.').trim()) ?? 0;
  int up(int v) => v == 0 ? 0 : ((v * (1 + pct / 100)) / 1000).round() * 1000;
  List<Product> get target => [for (final p in widget.list) if (cat == null || p.cat == cat) p];

  Future<void> save() async {
    await saveDb();
    if (mounted) setState(() {});
  }

  Future<void> apply() async {
    if (pct == 0 || pct <= -90) return snack(context, 'درصد درست وارد کنید (برای کاهش، عدد منفی)');
    final t = target;
    if (!await confirmDlg(context, 'قیمت فروش ${fa('${t.length}')} کالا ${fa(c.text)} درصد تغییر کند؟', 'اعمال')) return;
    undo = {for (final p in t) p.id: [p.sell, p.sell2]};
    for (final p in t) {
      p.sell = up(p.sell);
      p.sell2 = up(p.sell2);
      p.record();
    }
    c.clear();
    await save();
  }

  Future<void> revert() async {
    for (final p in items) {
      final old = undo?[p.id];
      if (old == null) continue;
      p.sell = old[0];
      p.sell2 = old[1];
      p.record();
    }
    undo = null;
    await save();
  }

  @override
  Widget build(BuildContext context) {
    final t = target;
    return Scaffold(
      appBar: AppBar(title: const Text('تغییر گروهی قیمت')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            DropdownButtonFormField<String?>(
              value: cat,
              decoration: const InputDecoration(labelText: 'دسته'),
              items: [const DropdownMenuItem<String?>(value: null, child: Text('همه')), for (final x in {for (final p in widget.list) p.cat}) if (x.isNotEmpty) DropdownMenuItem<String?>(value: x, child: Text(x))],
              onChanged: (v) => setState(() => cat = v),
            ),
            const SizedBox(height: 8),
            TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), decoration: const InputDecoration(labelText: 'درصد تغییر (گرد به هزار تومان)'), onChanged: (_) => setState(() {})),
            Row(children: [
              Expanded(child: FilledButton(onPressed: t.isEmpty ? null : apply, child: Text('اعمال روی ${fa('${t.length}')} کالا'))),
              if (undo != null) TextButton(onPressed: revert, child: const Text('برگشت آخرین تغییر')),
            ]),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: t.length,
            itemBuilder: (_, i) => ListTile(dense: true, title: Text(t[i].name), trailing: Text(pct == 0 ? money(t[i].sell) : '${money(t[i].sell)} ← ${money(up(t[i].sell))}')),
          ),
        ),
      ]),
    );
  }
}

/// کاتالوگ PDF: کد، محصول، ویژگی، قیمت و عکس؛ هر دسته جدا و هر صفحه ۶ کالا.
class PhotoCatalogPage extends StatefulWidget {
  final List<Product> list;
  const PhotoCatalogPage(this.list, {super.key});
  @override
  State<PhotoCatalogPage> createState() => _PhotoCatalogState();
}

class _PhotoCatalogState extends State<PhotoCatalogPage> {
  static const purple6 = Color(0xFF6B2FA0);
  final key = GlobalKey();
  int page = 0;
  bool busy = false;
  late final pages = () {
    final by = <String, List<Product>>{};
    for (final p in widget.list) {
      (by[p.cat] ??= []).add(p);
    }
    return [
      for (final e in by.entries)
        for (var i = 0; i < e.value.length; i += 6) (e.key, e.value.skip(i).take(6).toList())
    ];
  }();

  ImageProvider img(File f) => ResizeImage(FileImage(f), width: 300);

  Widget cell(String s, {bool head = false}) => Padding(
        padding: const EdgeInsets.all(4),
        child: Text(s, textAlign: TextAlign.center, style: TextStyle(fontSize: head ? 12 : 13, fontWeight: FontWeight.bold, color: Colors.black)),
      );

  Widget sheet(int n) {
    final (cat, list) = pages[n];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        width: 420,
        height: 594, // نسبت A4
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: purple6, width: 2)),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Column(children: [
            Text.rich(TextSpan(text: 'لیست قیمت محصولات ', children: [TextSpan(text: st.shop, style: const TextStyle(color: purple6))]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black)),
            Text('${cat.isEmpty ? 'سایر' : cat} — ${shamsi(DateTime.now())}', style: const TextStyle(fontSize: 11, color: Colors.black)),
            const SizedBox(height: 4),
            Table(
              border: TableBorder.all(color: Colors.black, width: .7),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FlexColumnWidth(.8), 1: FlexColumnWidth(1.3), 2: FlexColumnWidth(1.2), 3: FlexColumnWidth(1), 4: FixedColumnWidth(78)},
              children: [
                TableRow(children: [for (final h in ['کد', 'محصول', 'ویژگی', 'قیمت', 'عکس']) cell(h, head: true)]),
                for (final p in list)
                  TableRow(children: [
                    cell(fa(p.code)),
                    cell(p.name),
                    cell([if (p.note.isNotEmpty) p.note, if (p.warranty > 0) '${fa('${p.warranty}')} ماه گارانتی'].join('\n')),
                    cell(money(p.sell)),
                    SizedBox(height: 77, child: p.photoFile?.existsSync() == true ? Padding(padding: const EdgeInsets.all(3), child: Image(image: img(p.photoFile!), fit: BoxFit.contain)) : null),
                  ]),
              ],
            ),
            const Spacer(),
            Text('${st.phone.isEmpty ? '' : 'تلفن: ${fa(st.phone)}   •   '}${fa('${n + 1}')}', style: const TextStyle(fontSize: 10, color: Colors.black)),
          ]),
        ),
      ),
    );
  }

  Future<void> share() async {
    setState(() => busy = true);
    final back = page;
    try {
      final doc = pw.Document();
      for (var n = 0; n < pages.length; n++) {
        for (final p in pages[n].$2) {
          if (p.photoFile?.existsSync() == true) await precacheImage(img(p.photoFile!), context);
        }
        if (!mounted) return;
        setState(() => page = n);
        final png = await pngOf(await capture(key));
        doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain)));
      }
      await xSharePdf(bytes: await doc.save(), filename: 'price-catalog.pdf');
    } finally {
      if (mounted) {
        setState(() {
          page = back;
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('کاتالوگ — صفحه ${fa('${page + 1}')} از ${fa('${pages.length}')}')),
        body: pages.isEmpty
            ? const Center(child: Text('کالایی نیست'))
            : Center(child: FittedBox(child: RepaintBoundary(key: key, child: sheet(page)))),
        bottomNavigationBar: SafeArea(
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            IconButton(onPressed: busy || page == 0 ? null : () => setState(() => page--), icon: const Icon(Icons.arrow_back)),
            FilledButton.icon(onPressed: busy || pages.isEmpty ? null : () => guard(context, share), icon: const Icon(Icons.share), label: Text(busy ? 'در حال ساخت…' : 'ساخت و اشتراک PDF')),
            IconButton(onPressed: busy || page >= pages.length - 1 ? null : () => setState(() => page++), icon: const Icon(Icons.arrow_forward)),
          ]),
        ),
      );
}
