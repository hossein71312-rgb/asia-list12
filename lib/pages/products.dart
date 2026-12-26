part of '../main.dart';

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
  late final noteC = TextEditingController(text: widget.product?.note ?? '');
  late final warC = TextEditingController(text: (widget.product?.warranty ?? 0) == 0 ? '' : fa('${widget.product!.warranty}'));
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
    p..name = name..code = en(codeC.text).trim()..barcode = barC.text.trim()..buy = buy..sell = sell..sell2 = pInt(sell2C.text)..qty = pInt(qtyC.text)..cat = catC.text.trim()..profit = pDbl(profC.text)..photo = photo..note = noteC.text.trim()..warranty = pInt(warC.text);
    if (changed) p.record();
    if (isNew) items.add(p);
    await saveDb();
    if (mounted) Navigator.pop(context);
  }

  Future<void> del() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(title: const Text('حذف کالا؟'), content: const Text('کالا به «حذف‌شده‌ها» می‌رود و تا ۳۰ روز قابل بازیابی است.'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('خیر')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
      ]),
    );
    if (ok == true) {
      final pp = widget.product;
      if (pp != null) await trashAdd('p', pp.toJson());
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
        TextField(controller: noteC, maxLines: 2, decoration: InputDecoration(labelText: 'ویژگی (در کاتالوگ می‌آید)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 10),
        TextField(controller: warC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'گارانتی (ماه)', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 10),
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
        title: TextField(autofocus: true, style: const TextStyle(color: Colors.white), cursorColor: Colors.white, decoration: const InputDecoration(hintText: 'جست‌وجوی کالا', hintStyle: TextStyle(color: Colors.white70), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none), onChanged: (v) => setState(() => q = v)),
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
        title: TextField(style: const TextStyle(color: Colors.white), cursorColor: Colors.white, decoration: const InputDecoration(hintText: 'جست‌وجو', hintStyle: TextStyle(color: Colors.white70), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none), onChanged: (v) => setState(() => q = v)),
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
