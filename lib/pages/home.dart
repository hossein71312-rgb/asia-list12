part of '../main.dart';

// ---------------- Home ----------------
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String q = '';
  final searchC = TextEditingController();
  final searchF = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Poster.start();
      remindBackup();
    });
  }
  final sel = <String>{};

  String sort = 'name';
  String? catF;
  bool lowOnly = false, oldOnly = false;
  bool showVals = false; // ارزش موجودی (خرید/فروش) پیش‌فرض مخفی است

  List<Product> get shown {
    final k = norm(q);
    final now = DateTime.now();
    final l = items.where((p) => (k.isEmpty || norm(p.name).contains(k) || p.code.contains(k) || p.barcode == k) && (catF == null || p.cat == catF) && (!lowOnly || p.low) && (!oldOnly || now.difference(p.updated).inDays > 30)).toList();
    switch (sort) {
      case 'pa':
        l.sort((a, b) => a.sell.compareTo(b.sell));
      case 'pd':
        l.sort((a, b) => b.sell.compareTo(a.sell));
      case 'qa':
        l.sort((a, b) => a.qty.compareTo(b.qty));
      case 'old':
        l.sort((a, b) => a.updated.compareTo(b.updated));
      default:
        l.sort((a, b) => a.name.compareTo(b.name));
    }
    return l;
  }

  Future<void> go(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    if (!mounted) return;
    setState(() => showVals = false);
  }

  Future<void> scan() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (code == null || !mounted) return;
    final p = items.where((e) => e.barcode == code || (e.code.isNotEmpty && e.code == en(code))).firstOrNull;
    if (p == null) {
      snack(context, 'کالای جدید است؛ اطلاعاتش را وارد کنید');
      await go(EditPage(barcode: code));
    } else {
      showQuick(p);
    }
  }

  void showQuick(Product p) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (p.photoFile != null && p.photoFile!.existsSync()) Image.file(p.photoFile!, height: 160),
          const SizedBox(height: 8),
          Text(p.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text('${money(p.sell)} تومان', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
          Text('موجودی: ${fa('${p.qty}')}', style: TextStyle(color: p.low ? Colors.red : cText)),
          Text('آخرین تغییر قیمت: ${shamsi(p.updated)}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
          FilledButton(onPressed: () { Navigator.pop(context); go(EditPage(product: p)); }, child: const Text('ویرایش')),
        ],
      ),
    );
  }

  Future<void> bulkMenu() async {
    if (sel.isNotEmpty) {
      bulk(items.where((p) => sel.contains(p.id)).toList());
      return;
    }
    final c = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.select_all), title: const Text('همه‌ی کالاها'), onTap: () => Navigator.pop(context, 'all')),
          ListTile(leading: const Icon(Icons.checklist), title: const Text('انتخاب کالا از لیست'), onTap: () => Navigator.pop(context, 'pick')),
        ]),
      ),
    );
    if (!mounted) return;
    if (c == 'all') {
      bulk(List.of(items));
    } else if (c == 'pick') {
      final ids = await Navigator.push<Set<String>>(context, MaterialPageRoute(builder: (_) => const MultiPickPage()));
      if (ids != null && ids.isNotEmpty) bulk(items.where((p) => ids.contains(p.id)).toList());
    }
  }

  void bulk(List<Product> targets) {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('تغییر قیمت ${fa('${targets.length}')} کالا'),
        content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'درصد افزایش (برای کاهش، منفی بنویسید)', suffixText: '٪')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final pct = double.tryParse(en(c.text).replaceAll('٫', '.')) ?? 0;
              if (pct != 0) {
                for (final p in targets) {
                  if (p.buy > 0) {
                    p.buy = (p.buy * (1 + pct / 100)).round();
                    p.sell = round100(p.buy * (1 + p.profit / 100));
                  } else {
                    p.sell = round100(p.sell * (1 + pct / 100));
                  }
                  if (p.sell2 > 0) p.sell2 = round100(p.sell2 * (1 + pct / 100));
                  p.record();
                }
                await saveDb();
              }
              if (mounted) { Navigator.pop(context); setState(() => sel.clear()); }
            },
            child: const Text('اعمال'),
          ),
        ],
      ),
    );
  }

  Future<void> shareMenu() async {
    final targets = sel.isEmpty ? shown : items.where((p) => sel.contains(p.id)).toList();
    final c = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.text_snippet), title: const Text('ارسال به‌صورت متن'), onTap: () => Navigator.pop(context, 't')),
          ListTile(leading: const Icon(Icons.picture_as_pdf), title: const Text('لیست قیمت مرتب (تصویر / PDF)'), onTap: () => Navigator.pop(context, 'p')),
          ListTile(leading: const Icon(Icons.label_outline), title: const Text('چاپ برچسب قیمت قفسه (A4)'), onTap: () => Navigator.pop(context, 'l')),
        ]),
      ),
    );
    if (!mounted) return;
    if (c == 't') {
      shareText();
    } else if (c == 'p' && targets.isNotEmpty) {
      go(PriceListPage(targets));
    } else if (c == 'l' && targets.isNotEmpty) {
      go(LabelsPage(targets));
    }
  }

  Future<void> voiceSearch() async {
    final t = await listenOnce(context);
    if (t == null || !mounted) return;
    final n = parseVoice(t).name;
    searchC.text = n;
    setState(() => q = n);
  }

  Widget backupBanner() {
    final lb = st.lastBackup == null ? null : DateTime.tryParse(st.lastBackup!);
    final old = lb == null || DateTime.now().difference(lb).inDays >= 3;
    if (!old || (items.isEmpty && invoices.isEmpty)) return const SizedBox.shrink();
    return Card(
      color: cWarn,
      child: ListTile(dense: true, leading: const Icon(Icons.warning_amber, color: Colors.orange), title: Text(lb == null ? 'هنوز پشتیبان نگرفته‌اید' : 'آخرین پشتیبان ${shamsi(lb)} بود'), trailing: const Text('گرفتن و ارسال'), onTap: () async { await backupNow(context); if (mounted) setState(() {}); }),
    );
  }

  void shareText() {
    final targets = sel.isEmpty ? shown : items.where((p) => sel.contains(p.id)).toList();
    final t = StringBuffer('لیست قیمت ${st.shop} — ${shamsi(DateTime.now())}\n\n');
    for (final p in targets) {
      t.writeln('${p.name}: ${money(p.sell)} تومان');
    }
    xShareText(t.toString());
  }

  Color ageColor(Product p) {
    final d = DateTime.now().difference(p.updated).inDays;
    return d > 30 ? Colors.red : (d > 14 ? Colors.orange : Colors.green);
  }

  Widget chequeBanner() {
    final a = chqAlerts();
    if (a.isEmpty) return const SizedBox.shrink();
    final lateN = a.where((c) => chqDays(c) < 0).length;
    return Card(
      color: cWarn,
      child: ListTile(dense: true, leading: const Icon(Icons.event_busy, color: Colors.orange), title: Text('${fa('${a.length}')} چک تا ۳ روز دیگر سررسید دارد${lateN > 0 ? ' (${fa('$lateN')} مورد گذشته)' : ''}'), trailing: const Text('دیدن'), onTap: () => go(const ChequesPage())),
    );
  }

  Future<void> addDemo() async {
    final base = DateTime.now().millisecondsSinceEpoch;
    final demo = [
      ('برنج ایرانی ۱ کیلو', 'خواربار', 95000, 20),
      ('روغن مایع ۱ لیتری', 'خواربار', 72000, 12),
      ('شیر ۱ لیتری', 'لبنیات', 38000, 24),
      ('ماست ۹۰۰ گرم', 'لبنیات', 45000, 2),
      ('شامپو ۴۰۰ میلی‌لیتر', 'بهداشتی', 88000, 8),
      ('مایع ظرفشویی', 'شوینده', 54000, 15),
    ];
    for (var i = 0; i < demo.length; i++) {
      final e = demo[i];
      items.add(Product(id: 'demo${base}_$i', name: e.$1, cat: e.$2, buy: e.$3, sell: round100(e.$3 * 1.2), sell2: i == 0 ? round100(e.$3 * 1.1) : 0, qty: e.$4, profit: 20));
    }
    await saveDb();
    if (mounted) setState(() {});
  }

  Future<void> clearDemo() async {
    if (!await confirmDlg(context, 'همه‌ی کالاهای نمونه پاک شود؟ (کالاهای واقعی شما دست نمی‌خورد)', 'پاک کن')) return;
    items.removeWhere((p) => p.id.startsWith('demo'));
    await saveDb();
    if (mounted) setState(() {});
  }

  Widget startCard() {
    if (items.isEmpty && invoices.isEmpty) {
      return Card(
        color: cTint,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('به برنامه‌ی آسیا خوش آمدید 👋', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('۱) از منوی ☰ بخش «تنظیمات» نام و تلفن فروشگاه را بنویسید.\n۲) با «کالای جدید» یا «اسکن بارکد» کالاهایتان را ثبت کنید.\n۳) از «فروش جدید» یا «فروش سریع» اولین فاکتور را بزنید.', style: TextStyle(height: 1.7)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.tonalIcon(onPressed: addDemo, icon: const Icon(Icons.science_outlined), label: const Text('امتحان با کالاهای نمونه')),
              TextButton.icon(onPressed: () => go(const HelpPage()), icon: const Icon(Icons.help_outline), label: const Text('راهنما')),
            ]),
          ]),
        ),
      );
    }
    if (items.any((p) => p.id.startsWith('demo'))) {
      return Card(color: cWarn, child: ListTile(dense: true, leading: const Icon(Icons.science_outlined), title: const Text('کالاهای نمونه در لیست هست'), trailing: const Text('پاک کردن'), onTap: clearDemo));
    }
    return const SizedBox.shrink();
  }

  Widget dHead(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: purple)),
      );

  Widget dItem(IconData i, String t, Widget page, {int badge = 0}) => ListTile(
        leading: Icon(i),
        title: Text(t),
        trailing: badge > 0 ? Badge(label: Text(fa('$badge'))) : null,
        onTap: () {
          Navigator.pop(context);
          go(page);
        },
      );

  Widget buildDrawer() {
    final chq = chqAlerts().length;
    return Drawer(
      child: SafeArea(
        child: ListView(padding: EdgeInsets.zero, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              logoImg(44),
              const SizedBox(width: 12),
              Expanded(child: Text(st.shop, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            ]),
          ),
          const Divider(),
          dHead('فروش و مشتری'),
          dItem(Icons.people, 'مشتریان', const CustomersPage()),
          dItem(Icons.account_balance_wallet, 'بدهکاران', const DebtPage()),
          dItem(Icons.request_quote_outlined, 'چک\u200cها', const ChequesPage(), badge: chq),
          dHead('انبار و خرید'),
          dItem(Icons.shopping_cart_checkout, 'فاکتور خرید', const PurchasePage()),
          dItem(Icons.local_shipping_outlined, 'تأمین\u200cکننده\u200cها', const SuppliersPage()),
          dItem(Icons.price_change_outlined, 'پیشنهاد قیمت', const PriceAdvicePage()),
          dHead('گزارش\u200cها'),
          dItem(Icons.bar_chart, 'گزارش فروش و سود', const ReportPage()),
          dItem(Icons.payments_outlined, 'هزینه\u200cها', const ExpensesPage()),
          dItem(Icons.restore_from_trash_outlined, 'حذف\u200cشده\u200cها (بازیابی)', const TrashPage(), badge: trash.length),
          dItem(Icons.table_chart, 'اکسل', const ExcelPage()),
          dHead('ابزار'),
          dItem(Icons.smart_toy_outlined, 'دستیار', const AssistantPage()),
          dItem(Icons.menu_book_outlined, 'کاتالوگ', const CatalogPage()),
          dItem(Icons.notifications_active_outlined, 'اعلان\u200cها', const NotifyPage()),
          dItem(Icons.sync, 'همگام‌سازی', const SyncPage()),
          dItem(Icons.settings, 'تنظیمات', const SettingsPage()),
          dItem(Icons.help_outline, 'راهنما', const HelpPage()),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  Widget stat(String t, String v, Color c) => Expanded(
        child: Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(v, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: c)),
          const SizedBox(height: 2),
          Text(t, style: TextStyle(fontSize: 11, color: cSub, fontWeight: FontWeight.w600)),
        ]))),
      );

  Widget nav(IconData i, String t, VoidCallback f) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: cFill,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: cLine)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: f,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 48, height: 30, decoration: BoxDecoration(color: cBrandSoft, borderRadius: BorderRadius.circular(99)), child: Icon(i, size: 20, color: darkUi ? purple : brand)),
                  const SizedBox(height: 4),
                  Text(t, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cText)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  void dispose() {
    searchC.dispose();
    searchF.dispose();
    super.dispose();
  }

  /// روی گوشی روزی یک‌بار، وقتی برنامه باز می‌شود، پشتیبان بیرون از برنامه پیشنهاد می‌شود.
  Future<void> remindBackup() async {
    if (!Platform.isAndroid || items.isEmpty) return;
    final last = DateTime.tryParse(st.lastBackup ?? '');
    if (last != null && DateTime.now().difference(last).inHours < 24) return;
    if (await confirmDlg(context, 'امروز پشتیبان نگرفته‌اید. فایل را در تلگرام یا جای امن دیگری نگه دارید.', 'گرفتن پشتیبان') && mounted) {
      await guard(context, () => shareBackup(context));
    }
  }

  bool get cardView => st.cardView ?? Platform.isWindows;

  /// عکس کالا در صفحه‌ی کامل؛ با دو انگشت یا چرخ ماوس بزرگ می‌شود.
  void showPhoto(Product p) {
    final f = p.photoFile;
    if (f == null || !f.existsSync()) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(p.name, overflow: TextOverflow.ellipsis)),
          body: InteractiveViewer(minScale: 1, maxScale: 6, child: SizedBox.expand(child: Image.file(f, fit: BoxFit.contain))),
        ),
      ),
    );
  }

  /// نمایش کارتی محصولات. تعداد ستون‌ها با عرض پنجره تغییر می‌کند.
  Widget productGrid(List<Product> list, Widget head) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: head),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 230, mainAxisExtent: 150 + 130 * scale, crossAxisSpacing: 8, mainAxisSpacing: 8),
          delegate: SliverChildBuilderDelegate((_, i) => productCard(list[i]), childCount: list.length),
        ),
      ),
    ]);
  }

  Widget productCard(Product p) {
    final f = p.photoFile;
    final isSel = sel.contains(p.id);
    final nm = p.name.trim();
    final days = DateTime.now().difference(p.updated).inDays;
    void toggle() => setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id));
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: isSel ? cBrandSoft : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: isSel ? (darkUi ? purple : brand) : cLine, width: isSel ? 1.5 : 1)),
      child: InkWell(
        onTap: () => sel.isNotEmpty ? toggle() : showQuick(p),
        onLongPress: toggle,
        onSecondaryTap: toggle, // کلیک راست: انتخاب
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: (f != null && f.existsSync())
                ? GestureDetector(onTap: () => sel.isNotEmpty ? toggle() : showPhoto(p), child: Image.file(f, fit: BoxFit.contain, cacheWidth: 400))
                : Container(alignment: Alignment.center, color: cBrandSoft, child: Text(nm.isEmpty ? '؟' : nm.substring(0, 1), style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: darkUi ? purple : brand))),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Tooltip(message: p.name, child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: cText))),
              const SizedBox(height: 4),
              Text('${money(p.sell)} تومان', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: darkUi ? purple : cBrandDeep)),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.circle, size: 8, color: ageColor(p)),
                const SizedBox(width: 6),
                Expanded(child: Text(days == 0 ? 'امروز' : '${fa('$days')} روز پیش', maxLines: 1, style: TextStyle(fontSize: 11, color: cSub))),
                Text('موجودی: ${fa('${p.qty}')}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.low ? const Color(0xFFE11D48) : cSub)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _homeBody(context);
    if (!Platform.isWindows) return b;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => searchF.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.f2): () => go(const QuickSalePage()),
        const SingleActivator(LogicalKeyboardKey.f3): () => go(const SalePage()),
        const SingleActivator(LogicalKeyboardKey.f4): () => go(const StockInPage()),
        const SingleActivator(LogicalKeyboardKey.f5): () => go(const InvoicesPage()),
      },
      child: b,
    );
  }

  Widget _homeBody(BuildContext context) {
    final list = shown;
    final stockVal = items.fold<int>(0, (a, p) => a + p.buy * p.qty);
    final sellVal = items.fold<int>(0, (a, p) => a + p.sell * p.qty);
    final lowCount = items.where((p) => p.low).length;
    final cats = items.map((p) => p.cat).where((c) => c.isNotEmpty).toSet().toList()..sort();
    const sorts = {'name': 'نام', 'pa': 'ارزان‌ترین', 'pd': 'گران‌ترین', 'qa': 'کم‌موجودترین', 'old': 'قدیمی‌ترین قیمت'};
    Widget header() => Column(children: [
          backupBanner(),
          chequeBanner(),
          startCard(),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              stat('تعداد کالا', fa('${items.length}'), purple),
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => showVals = !showVals),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(showVals ? money(stockVal) : '••••', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: darkUi ? purple : brand)),
                        const SizedBox(height: 2),
                        Text('ارزش موجودی (خرید)', style: TextStyle(fontSize: 11, color: cSub, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Text(showVals ? money(sellVal) : '••••', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFFD97706))),
                        const SizedBox(height: 2),
                        Text('ارزش موجودی (فروش)', style: TextStyle(fontSize: 11, color: cSub, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              ),
              stat('کم‌موجود', fa('$lowCount'), lowCount > 0 ? Colors.red : Colors.green),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Column(children: [
              Row(children: [
                nav(Icons.flash_on, 'فروش سریع', () => go(const QuickSalePage())),
                nav(Icons.point_of_sale, 'فروش جدید', () => go(const SalePage())),
                nav(Icons.move_to_inbox, 'ورود کالا', () => go(const StockInPage())),
                nav(Icons.receipt_long, 'فاکتورها', () => go(const InvoicesPage())),
              ]),
            ]),
          ),
          if (list.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24), child: Column(children: [const Icon(Icons.inventory_2_outlined, size: 52, color: cSlate400), const SizedBox(height: 10), const Text('کالایی پیدا نشد. با دکمه‌ی پایین کالا اضافه کنید.', textAlign: TextAlign.center, style: TextStyle(color: cSlate400))])),
        ]);
    return Scaffold(
      drawer: buildDrawer(),
      appBar: AppBar(
        toolbarHeight: 62,
        flexibleSpace: Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [barColor, Color.lerp(barColor, Colors.black, 0.15) ?? barColor]))),
        titleSpacing: 4,
        title: sel.isNotEmpty
            ? Text('${fa('${sel.length}')} انتخاب')
            : Row(children: [
                Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(12)), child: Text(st.shop.trim().isEmpty ? 'آ' : st.shop.trim().substring(0, 1), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white))),
                const SizedBox(width: 8),
                Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(st.shop, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                  Text('قیمت و انبار', style: TextStyle(fontSize: 11, color: Colors.white.withAlpha(204), fontWeight: FontWeight.w500)),
                ])),
              ]),
        leading: sel.isEmpty
            ? Builder(builder: (c) => IconButton(tooltip: 'منو', icon: Badge(isLabelVisible: chqAlerts().isNotEmpty, child: const Icon(Icons.menu)), onPressed: () => Scaffold.of(c).openDrawer()))
            : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(sel.clear)),
        actions: [
          IconButton(tooltip: 'تغییر درصدی قیمت', icon: const Icon(Icons.trending_up), onPressed: bulkMenu),
          IconButton(tooltip: 'ارسال لیست', icon: const Icon(Icons.share), onPressed: shareMenu),
          IconButton(tooltip: 'راهنما', icon: const Icon(Icons.help_outline), onPressed: () => go(const HelpPage())),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: TextField(
            controller: searchC,
            focusNode: searchF,
            autofocus: Platform.isWindows,
            onSubmitted: (v) {
              final t = en(v).trim();
              if (t.isEmpty) return;
              final m = items.where((p) => p.barcode == t || p.code == t).toList();
              if (m.length == 1) {
                searchC.clear();
                setState(() => q = '');
                showQuick(m.first);
              }
              searchF.requestFocus();
            },
            decoration: InputDecoration(hintText: Platform.isWindows ? 'جست‌وجوی نام یا کد (Ctrl+F) • بارکدخوان: اسکن کنید' : 'جست‌وجوی نام یا کد کالا', prefixIcon: const Icon(Icons.search), suffixIcon: Platform.isWindows ? null : IconButton(tooltip: 'جست‌وجو با صدا', icon: const Icon(Icons.mic), onPressed: voiceSearch), filled: true, fillColor: cFill, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            ActionChip(
              avatar: Icon(cardView ? Icons.view_list : Icons.grid_view, size: 18),
              label: Text(cardView ? 'نمایش لیستی' : 'نمایش کارتی'),
              onPressed: () async {
                setState(() => st.cardView = !cardView);
                await saveSt();
              },
            ),
            const SizedBox(width: 6),
            ActionChip(label: const Text('ارسال خودکار'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosterPage()))),
            const SizedBox(width: 6),
            ActionChip(label: const Text('گارانتی'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WarrantyPage()))),
            const SizedBox(width: 6),
            ActionChip(
              label: const Text('قیمت گروهی'),
              onPressed: () async {
                final chosen = sel.isEmpty ? items : [for (final p in items) if (sel.contains(p.id)) p];
                await Navigator.push(context, MaterialPageRoute(builder: (_) => BulkPricePage(chosen)));
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              onSelected: (v) => setState(() => sort = v),
              itemBuilder: (_) => [for (final e in sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
              child: Chip(avatar: const Icon(Icons.sort, size: 18), label: Text('مرتب‌سازی: ${sorts[sort]}')),
            ),
            const SizedBox(width: 6),
            FilterChip(label: const Text('کم‌موجود'), selected: lowOnly, onSelected: (v) => setState(() => lowOnly = v)),
            const SizedBox(width: 6),
            FilterChip(label: const Text('قیمت قدیمی'), selected: oldOnly, onSelected: (v) => setState(() => oldOnly = v)),
            for (final c in cats) Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: ChoiceChip(label: Text(c), selected: catF == c, onSelected: (v) => setState(() => catF = v ? c : null))),
          ]),
        ),
        Expanded(
          child: cardView ? productGrid(list, header()) : ListView.builder(
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: list.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) return header();
              final p = list[i - 1];
              final days = DateTime.now().difference(p.updated).inDays;
              final f = p.photoFile;
              final isSel = sel.contains(p.id);
              final nm = p.name.trim();
              return Card(
                color: isSel ? cBrandSoft : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: isSel ? (darkUi ? purple : brand) : cLine, width: isSel ? 1.5 : 1)),
                child: InkWell(
                  onTap: () => sel.isNotEmpty ? setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id)) : showQuick(p),
                  onLongPress: () => setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id)),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(children: [
                      SizedBox(
                        width: 52,
                        height: 52,
                        child: (f != null && f.existsSync())
                            ? GestureDetector(onTap: () => sel.isNotEmpty ? setState(() => sel.contains(p.id) ? sel.remove(p.id) : sel.add(p.id)) : showPhoto(p), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(f, fit: BoxFit.cover, cacheWidth: 160)))
                            : Container(alignment: Alignment.center, decoration: BoxDecoration(color: cBrandSoft, borderRadius: BorderRadius.circular(12)), child: Text(nm.isEmpty ? '؟' : nm.substring(0, 1), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: darkUi ? purple : brand))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: cText)),
                          const SizedBox(height: 4),
                          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 4, children: [
                            Icon(Icons.circle, size: 8, color: ageColor(p)),
                            Text(days == 0 ? 'امروز' : '${fa('$days')} روز پیش', style: TextStyle(fontSize: 12, color: cSub)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: p.low ? (darkUi ? const Color(0xFF4C1D24) : const Color(0xFFFFE4E6)) : (darkUi ? const Color(0xFF334155) : cSlate100), borderRadius: BorderRadius.circular(6)),
                              child: Text('موجودی: ${fa('${p.qty}')}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.low ? const Color(0xFFE11D48) : cSub)),
                            ),
                            if (p.cat.isNotEmpty) Text(p.cat, style: TextStyle(fontSize: 12, color: cSub)),
                          ]),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(money(p.sell), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: darkUi ? purple : cBrandDeep)),
                        const Text('تومان', style: TextStyle(fontSize: 11, color: cSlate400)),
                      ]),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: cFill, border: Border(top: BorderSide(color: darkUi ? const Color(0xFF334155) : cSlate200))),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(children: [
              Expanded(flex: 3, child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('اسکن بارکد', style: TextStyle(fontSize: 15)))),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: cAmber, foregroundColor: cSlate900, padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: () => go(const EditPage()), icon: const Icon(Icons.add), label: const Text('کالای جدید'))),
            ]),
          ),
        ),
      ),
    );
  }
}
