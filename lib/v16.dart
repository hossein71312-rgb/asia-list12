// v1.6: purchase invoice, suggested sell prices, customer catalog (PDF), notifications page.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart' show getTemporaryDirectory;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart' show XFile;
import 'main.dart';
import 'notify.dart';
import 'sync.dart';

// ---------------------------------------------------------------- purchase invoice
class _PLine {
  final Product p;
  final int qty, buy;
  final bool upd;
  _PLine(this.p, this.qty, this.buy, this.upd);
  int get total => qty * buy;
  int get newSell => round100(buy * (1 + p.profit / 100));
}

class PurchasePage extends StatefulWidget {
  final Supplier? supplier;
  const PurchasePage({super.key, this.supplier});
  @override
  State<PurchasePage> createState() => _PurchaseState();
}

class _PurchaseState extends State<PurchasePage> {
  final lines = <_PLine>[];
  Supplier? sup;
  final paidC = TextEditingController();
  final noteC = TextEditingController();

  @override
  void initState() {
    super.initState();
    sup = widget.supplier;
  }

  @override
  void dispose() {
    paidC.dispose();
    noteC.dispose();
    super.dispose();
  }

  int get total => lines.fold<int>(0, (a, l) => a + l.total);

  Future<void> addProduct(Product p) async {
    final qC = TextEditingController(text: '1');
    final bC = TextEditingController(text: p.buy == 0 ? '' : '${p.buy}');
    var upd = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d2, set) => AlertDialog(
          title: Text(p.name),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('موجودی فعلی: ${fa('${p.qty}')} • قیمت خرید قبلی: ${money(p.buy)}'),
            TextField(controller: qC, keyboardType: TextInputType.number, autofocus: true, decoration: const InputDecoration(labelText: 'تعداد')),
            TextField(controller: bC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'قیمت خرید هر عدد (تومان)')),
            CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: upd, onChanged: (v) => set(() => upd = v ?? true), title: const Text('قیمت فروش با درصد سود به‌روز شود')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d2, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(d2, true), child: const Text('افزودن')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final q = pInt(qC.text), b = pInt(bC.text);
    if (q <= 0 || b <= 0) {
      snack(context, 'تعداد و قیمت خرید را وارد کنید');
      return;
    }
    setState(() => lines.add(_PLine(p, q, b, upd)));
  }

  Future<void> scan() async {
    final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (c == null || !mounted) return;
    final p = items.where((e) => e.barcode == c || (e.code.isNotEmpty && e.code == en(c))).firstOrNull;
    if (p == null) {
      snack(context, 'این کالا ثبت نشده؛ اول از صفحه‌ی اصلی ثبتش کنید');
      return;
    }
    await addProduct(p);
  }

  Future<void> pick() async {
    final p = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const PickPage()));
    if (p != null && mounted) await addProduct(p);
  }

  Future<void> chooseSup() async {
    final r = await showDialog<Object>(
      context: context,
      builder: (d) => SimpleDialog(title: const Text('تأمین\u200cکننده'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(d, 0), child: const Text('بدون تأمین\u200cکننده (خرید نقدی)')),
        for (final s in suppliers) SimpleDialogOption(onPressed: () => Navigator.pop(d, s), child: Text(s.name)),
      ]),
    );
    if (r == null || !mounted) return;
    setState(() => sup = r is Supplier ? r : null);
  }

  Future<void> save() async {
    if (lines.isEmpty) return;
    final t = total;
    final paid = pInt(paidC.text);
    for (final l in lines) {
      final p = l.p;
      p.qty += l.qty;
      var changed = false;
      if (l.buy != p.buy) {
        p.buy = l.buy;
        changed = true;
      }
      if (l.upd && l.newSell != p.sell) {
        p.sell = l.newSell;
        changed = true;
      }
      if (changed) p.record();
    }
    final s = sup;
    if (s != null) {
      final note = noteC.text.trim();
      final now = DateTime.now().toIso8601String();
      s.led.add({'d': now, 'a': t, 'n': note.isEmpty ? 'فاکتور خرید' : 'فاکتور خرید $note'});
      if (paid > 0) s.led.add({'d': now, 'a': -paid, 'n': 'پرداخت هنگام خرید'});
    }
    await tx(() async {
      await saveDb();
      await saveSup();
    });
    if (!mounted) return;
    snack(context, 'فاکتور خرید ثبت شد؛ موجودی و قیمت‌ها به‌روز شد');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final paid = pInt(paidC.text);
    return Scaffold(
      appBar: AppBar(title: const Text('فاکتور خرید')),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن بارکد'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.tonalIcon(onPressed: pick, icon: const Icon(Icons.search), label: const Text('انتخاب از لیست'))),
        ]),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.local_shipping_outlined),
            title: Text(sup == null ? 'بدون تأمین\u200cکننده (خرید نقدی)' : sup!.name),
            trailing: const Text('تغییر'),
            onTap: chooseSup,
          ),
        ),
        if (lines.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('کالاهای خریداری\u200cشده را با اسکن یا انتخاب اضافه کنید'))),
        for (var i = 0; i < lines.length; i++)
          Card(
            child: ListTile(
              dense: true,
              title: Text(lines[i].p.name),
              subtitle: Text('${fa('${lines[i].qty}')} × ${money(lines[i].buy)}${lines[i].upd ? ' • فروش جدید: ${money(lines[i].newSell)}' : ''}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(money(lines[i].total), style: const TextStyle(fontWeight: FontWeight.bold)),
                IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => lines.removeAt(i))),
              ]),
            ),
          ),
        if (lines.isNotEmpty) ...[
          Card(child: ListTile(title: const Text('جمع فاکتور'), trailing: Text('${money(total)} تومان', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))),
          TextField(controller: noteC, decoration: const InputDecoration(labelText: 'شماره یا توضیح فاکتور (اختیاری)')),
          if (sup != null) ...[
            TextField(controller: paidC, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'مبلغ پرداخت\u200cشده همین حالا (تومان)')),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(total - paid > 0 ? 'به بدهی من به ${sup!.name} اضافه می\u200cشود: ${money(total - paid)} تومان' : 'بدهی جدیدی ثبت نمی\u200cشود', style: TextStyle(color: cSub)),
            ),
          ],
          const SizedBox(height: 6),
          FilledButton(onPressed: save, child: const Padding(padding: EdgeInsets.all(10), child: Text('ثبت فاکتور خرید', style: TextStyle(fontSize: 17)))),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- suggested prices
class PriceAdvicePage extends StatefulWidget {
  const PriceAdvicePage({super.key});
  @override
  State<PriceAdvicePage> createState() => _AdviceState();
}

class _AdviceState extends State<PriceAdvicePage> {
  final sel = <String>{};
  bool onlyLow = true;

  int sug(Product p) => round100(p.buy * (1 + p.profit / 100));

  List<Product> get list {
    final l = items.where((p) => p.buy > 0 && sug(p) != p.sell && (!onlyLow || p.sell < sug(p))).toList();
    l.sort((a, b) => (a.sell - sug(a)).compareTo(b.sell - sug(b)));
    return l;
  }

  Future<void> apply(List<Product> l) async {
    final t = l.where((p) => sel.contains(p.id)).toList();
    if (t.isEmpty) {
      snack(context, 'کالایی انتخاب نشده');
      return;
    }
    if (!await confirmDlg(context, 'قیمت فروش ${fa('${t.length}')} کالا به قیمت پیشنهادی تغییر کند؟', 'تغییر')) return;
    for (final p in t) {
      p.sell = sug(p);
      p.record();
    }
    await saveDb();
    if (!mounted) return;
    setState(sel.clear);
    snack(context, 'قیمت‌ها تغییر کرد');
  }

  @override
  Widget build(BuildContext context) {
    final l = list;
    return Scaffold(
      appBar: AppBar(title: const Text('پیشنهاد قیمت فروش')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Text('قیمت پیشنهادی = قیمت خرید + درصد سود همان کالا. کالاهایی که فروششان کمتر از پیشنهاد است اول می‌آیند.', style: TextStyle(fontSize: 12, color: cSub)),
        ),
        SwitchListTile(dense: true, value: onlyLow, onChanged: (v) => setState(() { onlyLow = v; sel.clear(); }), title: const Text('فقط کالاهای زیر قیمت پیشنهادی')),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('همه‌ی قیمت‌ها با درصد سود هماهنگ است'))
              : ListView(children: [
                  for (final p in l)
                    CheckboxListTile(
                      dense: true,
                      value: sel.contains(p.id),
                      onChanged: (v) => setState(() { if (v == true) { sel.add(p.id); } else { sel.remove(p.id); } }),
                      title: Text(p.name),
                      subtitle: Text('خرید ${money(p.buy)} • فروش ${money(p.sell)} ← پیشنهاد ${money(sug(p))}${p.sell < p.buy ? ' ⚠️ زیر قیمت خرید' : ''}', style: TextStyle(color: p.sell < p.buy ? Colors.red : null)),
                    ),
                ]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => setState(() { sel..clear()..addAll(l.map((p) => p.id)); }), child: const Text('انتخاب همه'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => apply(l), child: Text('اعمال (${fa('${sel.length}')})'))),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- customer catalog (PDF / images)
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogState();
}

class _CatalogState extends State<CatalogPage> {
  static const perPage = 6;
  String? cat;
  bool onlyStock = true, onlyPhoto = false;
  final key = GlobalKey();
  int cur = 0;
  bool busy = false;
  List<List<Product>> pages = [];

  List<Product> get filtered {
    final l = items.where((p) => p.sell > 0 && p.name.trim().isNotEmpty && (cat == null || p.cat == cat) && (!onlyStock || p.qty > 0) && (!onlyPhoto || (p.photoFile?.existsSync() ?? false))).toList();
    l.sort((a, b) => a.cat == b.cat ? a.name.compareTo(b.name) : a.cat.compareTo(b.cat));
    return l;
  }

  ImageProvider img(File f) => ResizeImage(FileImage(f), width: 400);

  /// صفحه‌ها یکی‌یکی ساخته می‌شوند تا با هر تعداد کالا حافظه پر نشود.
  Future<void> eachPage(Future<void> Function(int i, ui.Image shot) f) async {
    if (busy) return;
    final back = cur;
    setState(() => busy = true);
    try {
      for (var i = 0; i < pages.length; i++) {
        for (final p in pages[i]) {
          final file = p.photoFile;
          if (file != null && file.existsSync()) await precacheImage(img(file), context);
        }
        if (!mounted) throw Exception('ساخت کاتالوگ متوقف شد');
        setState(() => cur = i);
        await f(i, await capture(key));
      }
    } finally {
      if (mounted) {
        setState(() {
          cur = back;
          busy = false;
        });
      }
    }
  }

  Future<Uint8List> buildPdf() async {
    final doc = pw.Document();
    await eachPage((i, shot) async {
      final png = await pngOf(shot);
      const w = 420.0;
      final h = w * shot.height / shot.width;
      doc.addPage(pw.Page(pageFormat: PdfPageFormat(w, h), margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), width: w, height: h, fit: pw.BoxFit.fill)));
      shot.dispose();
    });
    return doc.save();
  }

  Future<void> sharePdf() async => xSharePdf(bytes: await buildPdf(), filename: 'catalog.pdf');

  Future<void> savePdf() async {
    final b = await buildPdf();
    await Printing.layoutPdf(onLayout: (_) async => b, name: 'catalog');
  }

  Future<void> shareImgs() async {
    final tmp = await getTemporaryDirectory();
    final files = <XFile>[];
    await eachPage((i, shot) async {
      final f = File('${tmp.path}/catalog-${i + 1}.png');
      await f.writeAsBytes(await pngOf(shot));
      files.add(XFile(f.path));
      shot.dispose();
    });
    await xShareFiles(files);
  }

  Widget cell(Product? p) {
    if (p == null) return const Expanded(child: SizedBox());
    final f = p.photoFile;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.all(4),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFDDD0E6)), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: (f != null && f.existsSync())
                ? Image(image: img(f), fit: BoxFit.cover)
                : Container(color: cBrandSoft, child: Icon(Icons.inventory_2_outlined, size: 40, color: brand)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 6, 0),
            child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
            child: Text('${money(p.sell)} تومان', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: brand)),
          ),
        ]),
      ),
    );
  }

  Widget page(List<Product> c, int i, int count) => RepaintBoundary(
        key: key,
        child: AspectRatio(
          aspectRatio: 0.7,
          child: Material(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (i == 0) ...[
                  Row(children: [
                    if (st.logo != null) ...[logoImg(44), const SizedBox(width: 8)],
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(st.shop, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: brand)),
                      Text('کاتالوگ محصولات — ${shamsi(DateTime.now())}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    ])),
                  ]),
                  Divider(height: 14, thickness: 2, color: brand),
                ],
                for (var r = 0; r < 3; r++)
                  Expanded(child: Row(children: [for (var k = 0; k < 2; k++) cell(r * 2 + k < c.length ? c[r * 2 + k] : null)])),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${st.phone.isEmpty ? '' : 'تلفن: ${fa(st.phone)} • '}${fa('${i + 1}')} / ${fa('$count')}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: Colors.black54)),
                ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final all = filtered;
    pages = [for (var i = 0; i < all.length; i += perPage) all.sublist(i, i + perPage > all.length ? all.length : i + perPage)];
    if (cur >= pages.length) cur = pages.isEmpty ? 0 : pages.length - 1;
    final cats = (items.map((p) => p.cat).where((c) => c.trim().isNotEmpty).toSet().toList())..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('کاتالوگ مشتری')),
      body: AbsorbPointer(
        absorbing: busy,
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (cats.isNotEmpty)
            Wrap(spacing: 6, children: [
              ChoiceChip(label: const Text('همه'), selected: cat == null, onSelected: (_) => setState(() => cat = null)),
              for (final c in cats) ChoiceChip(label: Text(c), selected: cat == c, onSelected: (_) => setState(() => cat = c)),
            ]),
          SwitchListTile(dense: true, value: onlyStock, onChanged: (v) => setState(() => onlyStock = v), title: const Text('فقط کالاهای موجود')),
          SwitchListTile(dense: true, value: onlyPhoto, onChanged: (v) => setState(() => onlyPhoto = v), title: const Text('فقط کالاهای دارای عکس')),
          if (pages.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('کالایی با این فیلتر نیست'))),
          if (pages.isNotEmpty) ...[
            if (busy) LinearProgressIndicator(value: (cur + 1) / pages.length),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(tooltip: 'صفحه‌ی قبل', icon: const Icon(Icons.arrow_back), onPressed: cur > 0 ? () => setState(() => cur--) : null),
              Text('صفحه ${fa('${cur + 1}')} از ${fa('${pages.length}')} • ${fa('${all.length}')} کالا'),
              IconButton(tooltip: 'صفحه‌ی بعد', icon: const Icon(Icons.arrow_forward), onPressed: cur < pages.length - 1 ? () => setState(() => cur++) : null),
            ]),
            page(pages[cur], cur, pages.length),
            const SizedBox(height: 8),
          ],
          if (pages.isNotEmpty)
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => guard(context, () => sharePdf()), icon: const Icon(Icons.share), label: const Text('ارسال PDF'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, () => savePdf()), icon: const Icon(Icons.picture_as_pdf), label: const Text('ذخیره / چاپ'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, () => shareImgs()), icon: const Icon(Icons.image), label: const Text('عکس'))),
            ]),
          const SizedBox(height: 24),
        ]),
      ),
      ),
    );
  }
}

// ---------------------------------------------------------------- notifications page
class NotifyPage extends StatelessWidget {
  const NotifyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pend = cheques.where((c) => !c.done).length;
    return Scaffold(
      appBar: AppBar(title: const Text('اعلان\u200cها')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(
          notifyOn
              ? 'برنامه این اعلان\u200cها را روی گوشی نشان می\u200cدهد:\n• یک روز قبل از سررسید هر چک و صبح روز سررسید (ساعت ۹)\n• یادآوری هفتگی بدهی مشتریان (شنبه\u200cها، ساعت ۹)\n\nبرای دقیق\u200cتر رسیدن اعلان\u200cها، برنامه را در تنظیمات گوشی از «بهینه\u200cسازی باتری» خارج کنید.'
              : 'در این نسخه اعلان روی گوشی فعال نیست (هشدار سررسید فقط داخل برنامه نمایش داده می\u200cشود).',
        ),
        const SizedBox(height: 8),
        Text('چک\u200cهای در انتظار: ${fa('$pend')}', style: TextStyle(color: cSub)),
        const SizedBox(height: 12),
        if (notifyOn) ...[
          FilledButton.icon(
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('اجازه\u200cی اعلان'),
            onPressed: () async {
              final ok = await notifyAllow();
              if (context.mounted) snack(context, ok ? 'اجازه داده شد' : 'اجازه داده نشد؛ از تنظیمات گوشی برای برنامه اعلان را روشن کنید');
            },
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(icon: const Icon(Icons.notifications_none), label: const Text('اعلان آزمایشی'), onPressed: notifyTest),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.refresh),
            label: const Text('به\u200cروزرسانی زمان\u200cبندی'),
            onPressed: () async {
              await notifyRefresh();
              if (context.mounted) snack(context, 'زمان\u200cبندی اعلان\u200cها به\u200cروز شد');
            },
          ),
        ],
      ]),
    );
  }
}
