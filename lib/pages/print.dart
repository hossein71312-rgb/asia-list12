part of '../main.dart';

// ---------------- Price list (image / PDF) ----------------
class PriceListPage extends StatefulWidget {
  final List<Product> list;
  const PriceListPage(this.list, {super.key});
  @override
  State<PriceListPage> createState() => _PLState();
}

class _PLState extends State<PriceListPage> {
  static const per = 28;
  late final sorted = [...widget.list]..sort((a, b) => a.name.compareTo(b.name));
  late final chunks = [for (var i = 0; i < sorted.length; i += per) sorted.sublist(i, i + per > sorted.length ? sorted.length : i + per)];
  late final keys = List.generate(chunks.length, (_) => GlobalKey());

  Future<void> savePdf() async {
    final b = await pdfOfKeys(keys);
    await Printing.layoutPdf(onLayout: (_) async => b, name: 'price-list');
  }

  Future<void> sharePdf() async {
    final b = await pdfOfKeys(keys);
    await xSharePdf(bytes: b, filename: 'price-list.pdf');
  }

  Future<void> shareImg() async {
    final tmp = await getTemporaryDirectory();
    final files = <XFile>[];
    for (var i = 0; i < keys.length; i++) {
      final png = await pngOf(await capture(keys[i]));
      final f = File('${tmp.path}/price-list-${i + 1}.png');
      await f.writeAsBytes(png);
      files.add(XFile(f.path));
    }
    await xShareFiles(files);
  }

  Widget chunk(int i) => Material(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (i == 0) ...[
              Row(children: [
                if (st.logo != null) ...[logoImg(56), const SizedBox(width: 10)],
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(st.shop, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: brand)),
                  Text('لیست قیمت — ${shamsi(DateTime.now())}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ])),
              ]),
              Divider(height: 18, thickness: 2, color: brand),
            ],
            for (var k = 0; k < chunks[i].length; k++)
              Container(
                color: k.isEven ? Color.alphaBlend(brand.withAlpha(14), Colors.white) : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                child: Row(children: [
                  Expanded(child: Text(chunks[i][k].name, style: const TextStyle(fontSize: 13, color: Colors.black87))),
                  Text('${money(chunks[i][k].sell)} تومان', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87)),
                ]),
              ),
            if (i == chunks.length - 1 && st.phone.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('تلفن: ${fa(st.phone)}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('لیست قیمت'), actions: [
          TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoCatalogPage(sorted))), icon: const Icon(Icons.photo_library, color: Colors.white), label: const Text('کاتالوگ عکس‌دار', style: TextStyle(color: Colors.white))),
        ]),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < chunks.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: RepaintBoundary(key: keys[i], child: chunk(i))),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => guard(context, savePdf), icon: const Icon(Icons.picture_as_pdf), label: const Text('ذخیره PDF'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, sharePdf), icon: const Icon(Icons.share), label: const Text('PDF'))),
              const SizedBox(width: 6),
              Expanded(child: FilledButton.tonalIcon(onPressed: () => guard(context, shareImg), icon: const Icon(Icons.image), label: const Text('عکس'))),
            ]),
          ),
        ),
      );
}


// ---------------- Shelf labels ----------------
class LabelsPage extends StatefulWidget {
  final List<Product> list;
  const LabelsPage(this.list, {super.key});
  @override
  State<LabelsPage> createState() => _LabelsState();
}

class _LabelsState extends State<LabelsPage> {
  static const cols = 3, rows = 8;
  late final sorted = [...widget.list]..sort((a, b) => a.name.compareTo(b.name));
  late final pages = [for (var i = 0; i < sorted.length; i += cols * rows) sorted.sublist(i, i + cols * rows > sorted.length ? sorted.length : i + cols * rows)];
  late final keys = List.generate(pages.length, (_) => GlobalKey());
  bool wholesale = false;
  bool showCode = true;

  int priceOf(Product p) => (wholesale && p.sell2 > 0) ? p.sell2 : p.sell;

  Future<Uint8List> makePdf() async {
    final doc = pw.Document();
    for (final k in keys) {
      await WidgetsBinding.instance.endOfFrame;
      final ctx = k.currentContext;
      if (ctx == null) throw Exception('صفحه کامل آماده نیست؛ دوباره امتحان کنید');
      final b = ctx.findRenderObject() as RenderRepaintBoundary;
      final png = await pngOf(await b.toImage(pixelRatio: 4));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), width: PdfPageFormat.a4.width, height: PdfPageFormat.a4.height, fit: pw.BoxFit.fill)));
    }
    return doc.save();
  }

  Widget cell(Product? p) => Container(
        margin: const EdgeInsets.all(1.5),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(border: Border.all(color: p == null ? Colors.transparent : const Color(0xFFBBBBBB), width: 0.7), borderRadius: BorderRadius.circular(3)),
        child: p == null
            ? null
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.black87, fontWeight: FontWeight.w600))),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(money(priceOf(p)), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black)))),
                  Text(showCode && p.code.isNotEmpty ? fa(p.code) : 'تومان', style: const TextStyle(fontSize: 8, color: Colors.black54)),
                ]),
              ]),
      );

  Widget page(int i) => AspectRatio(
        aspectRatio: 210 / 297,
        child: Material(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              for (var r = 0; r < rows; r++)
                Expanded(
                  child: Row(children: [
                    for (var c = 0; c < cols; c++) Expanded(child: cell(r * cols + c < pages[i].length ? pages[i][r * cols + c] : null)),
                  ]),
                ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('برچسب قیمت قفسه')),
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(children: [
                Text('${fa('${sorted.length}')} برچسب در ${fa('${pages.length}')} صفحه\u200cی A4 (۳×۸). برای کاغذ برچسب\u200cخور استاندارد یا کاغذ معمولی و برش.'),
                if (items.any((p) => p.sell2 > 0)) SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('قیمت عمده'), value: wholesale, onChanged: (v) => setState(() => wholesale = v)),
                SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('نمایش کد کالا'), value: showCode, onChanged: (v) => setState(() => showCode = v)),
              ]),
            ),
          ),
          for (var i = 0; i < pages.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: RepaintBoundary(key: keys[i], child: page(i))),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => guard(context, () async {
                    final b = await makePdf();
                    await Printing.layoutPdf(onLayout: (_) async => b, name: 'labels');
                  }),
                  icon: const Icon(Icons.print),
                  label: const Text('چاپ / ذخیره PDF'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => guard(context, () async {
                    final b = await makePdf();
                    await xSharePdf(bytes: b, filename: 'labels.pdf');
                  }),
                  icon: const Icon(Icons.share),
                  label: const Text('ارسال'),
                ),
              ),
            ]),
          ),
        ),
      );
}

// ---------------- Theme settings card ----------------
class ThemeCard extends StatefulWidget {
  const ThemeCard({super.key});
  @override
  State<ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<ThemeCard> {
  Future<void> change(void Function() f) async {
    f();
    await setTheme();
    if (mounted) setState(() {});
  }

  Widget seg(String title, List<String> labels, int value, void Function(int) onPick) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (var i = 0; i < labels.length; i++) ButtonSegment<int>(value: i, label: Text(labels[i]))],
            selected: {value},
            onSelectionChanged: (sel) => change(() => onPick(sel.first)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.palette_outlined, color: purple),
            const SizedBox(width: 8),
            const Text('ظاهر برنامه', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 10),
          const Text('رنگ اصلی', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < pals.length; i++)
              GestureDetector(
                onTap: () => change(() => st.themeColor = i),
                child: Tooltip(
                  message: pals[i].name,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: pals[i].color,
                    child: st.themeColor == i ? const Icon(Icons.check, color: Colors.white) : null,
                  ),
                ),
              ),
          ]),
          seg('حالت', const ['روشن', 'تیره', 'طبق گوشی'], st.themeMode, (v) => st.themeMode = v),
          seg('طرح رنگی', themeLooks, st.themeLook, (v) => st.themeLook = v),
          seg('اندازه\u200cی نوشته', const ['کوچک', 'عادی', 'بزرگ'], st.textSize, (v) => st.textSize = v),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: st.fontFamily.clamp(0, fontChoices.length - 1),
            decoration: const InputDecoration(labelText: 'فونت'),
            items: [for (var i = 0; i < fontChoices.length; i++) DropdownMenuItem(value: i, child: Text(fontChoices[i].$1, style: TextStyle(fontFamily: fontChoices[i].$2)))],
            onChanged: (v) => change(() => st.fontFamily = v ?? 0),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: st.textColor.clamp(0, textColors.length - 1),
            decoration: const InputDecoration(labelText: 'رنگ نوشته'),
            items: [for (var i = 0; i < textColors.length; i++) DropdownMenuItem(value: i, child: Text(textColors[i].$1, style: TextStyle(color: darkUi ? textColors[i].$3 : textColors[i].$2)))],
            onChanged: (v) => change(() => st.textColor = v ?? 0),
          ),
          seg('فشردگی صفحه\u200cها', const ['فشرده', 'عادی', 'راحت'], st.themeDensity, (v) => st.themeDensity = v),
        ]),
      ),
    );
  }
}

// ---------------- Help ----------------
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  static const items2 = [
    ['شروع سریع', 'ابتدا از «تنظیمات» نام فروشگاه، تلفن، آدرس و لوگوی خودتان را وارد کنید؛ همه‌ی فاکتورها و لیست قیمت‌ها با همین اطلاعات ساخته می‌شوند. بعد کالاهایتان را ثبت کنید.'],
    ['ثبت کالا', 'دکمه‌ی + (یا اسکن بارکدِ کالای جدید) صفحه‌ی ثبت را باز می‌کند. نام، کد، بارکد، قیمت خرید، درصد سود و موجودی را بنویسید. قیمت فروش خودکار از قیمت خرید و درصد سود حساب می‌شود، ولی می‌توانید دستی تغییرش دهید. عکس کالا را هم با دوربین یا از گالری اضافه کنید.'],
    ['اسکن بارکد', 'دکمه‌ی بزرگ دوربین، بارکد را می‌خواند. اگر کالا ثبت شده باشد قیمت و موجودی‌اش را بزرگ نشان می‌دهد و اگر نه، صفحه‌ی ثبت کالای جدید باز می‌شود. برای جای کم‌نور از دکمه‌ی فلش بالای صفحه‌ی اسکن استفاده کنید. اگر بارکد خراب بود، «تایپ دستی کد» را بزنید.'],
    ['رنگ‌های لیست', 'نقطه‌ی کنار هر کالا نشان می‌دهد قیمتش چند وقت پیش عوض شده: سبز تازه، نارنجی بعد از ۱۴ روز و قرمز بعد از ۳۰ روز. موجودی قرمز یعنی کمتر از حد هشدار (در تنظیمات قابل تغییر است).'],
    ['تغییر قیمت گروهی', 'از منوی ☰ ← ابزار ← قیمت گروهی: برای همه‌ی کالاها یا فقط کالاهای انتخاب‌شده درصد افزایش یا کاهش می‌زند. برای انتخاب چند کالا، انگشت را روی آن‌ها نگه دارید.'],
    ['فروش و فاکتور', 'از «فروش جدید» کالاها را با اسکن یا از لیست اضافه کنید، تعداد را تنظیم کنید و در صورت نیاز قیمت یا تخفیف را عوض کنید. نحوه‌ی پرداخت (نقد، کارت، نسیه) را انتخاب و «ثبت فاکتور» را بزنید؛ موجودی کالاها خودکار کم می‌شود. فاکتور را می‌توانید PDF کنید یا برای مشتری بفرستید.'],
    ['نسیه و بدهکاران', 'در فروش نسیه، نام مشتری لازم است و می‌توانید پیش‌پرداخت بگیرید. در صفحه‌ی «بدهکاران» با لمس هر مورد، پرداخت‌های بعدی را ثبت کنید.'],
    ['ابطال فاکتور', 'داخل فاکتور، دکمه‌ی فلش برگشت: کالاها به موجودی برمی‌گردند و فاکتور از گزارش و بدهی‌ها حذف می‌شود.'],
    ['ورود کالا', 'وقتی جنس جدید می‌خرید، از «ورود کالا» آن را اسکن کنید، تعداد و قیمت خرید جدید را بزنید تا موجودی زیاد و در صورت تمایل قیمت فروش به‌روز شود.'],
    ['حذف\u200cشده\u200cها', 'اگر کالا، مشتری، هزینه، تأمین\u200cکننده یا چکی را اشتباه حذف کردید: ☰ ← حذف\u200cشده\u200cها ← دکمه\u200cی بازیابی. موارد حذف\u200cشده ۳۰ روز نگه داشته می\u200cشوند. بعد از بازیابی، با همگام\u200cسازی روی دستگاه دیگر هم برمی\u200cگردد.'],
    ['گزارش', 'فروش، سود تقریبی، مانده‌ی نسیه و پرفروش‌ترین کالاها برای امروز، ۷ روز اخیر، این ماه و کل. از همین صفحه نمودار فروش ماهانه، سود هر کالا و کالاهای راکد را هم می‌بینید. سود فقط برای کالاهایی حساب می‌شود که قیمت خرید دارند.'],
    ['لیست قیمت برای مشتری', 'دکمه‌ی اشتراک بالای صفحه‌ی اصلی: ارسال به‌صورت متن، یا «لیست قیمت مرتب» با لوگو و تاریخ که به‌صورت PDF یا عکس ذخیره و ارسال می‌شود.'],
    ['مشتریان', 'از «مشتریان» نام و تلفن هر مشتری را نگه دارید. مشتری‌هایی که در فروش اسمشان را می‌نویسید خودکار اضافه می‌شوند. داخل هر مشتری، تاریخچه‌ی خرید و مانده‌ی بدهی دیده می‌شود و با «ثبت دریافتی» پول گرفته‌شده از قدیمی‌ترین بدهی کم می‌شود.'],
    ['اکسل (ورود و خروج)', 'در صفحه‌ی «اکسل» می‌توانید کالاها و فاکتورها را به‌صورت فایل CSV (قابل باز شدن در اکسل) بگیرید. برای وارد کردن کالاها، اول «فایل نمونه» را بگیرید، در اکسل پر کنید، به‌صورت CSV ذخیره کنید (ترجیحاً CSV UTF-8) و با «ورود کالا از فایل» انتخابش کنید. کالاهایی که بارکد، کد یا نامشان تکراری باشد به‌روز می‌شوند.'],
    ['جست‌وجو، مرتب‌سازی و دسته‌بندی', 'زیر کادر جست‌وجو می‌توانید لیست را مرتب کنید (ارزان‌ترین، گران‌ترین، کم‌موجودترین، قدیمی‌ترین قیمت) و فقط کالاهای کم‌موجود، قیمت‌قدیمی یا یک دسته را ببینید. دسته‌ی هر کالا را هنگام ثبت یا ویرایش می‌نویسید.'],
    ['قفل برنامه', 'از تنظیمات می‌توانید رمز (حروف و عدد، با هر طول دلخواه، حداقل ۴ کاراکتر) بگذارید. برنامه بعد از ورود و همچنین وقتی بیش از یک دقیقه بیرون از آن بوده‌اید، رمز می‌خواهد. رمز را فراموش نکنید؛ بدون آن فقط با پاک کردن برنامه و بازگردانی پشتیبانِ بدون رمز وارد می‌شوید.'],
    ['پشتیبان‌گیری (مهم)', 'همه‌ی اطلاعات فقط روی همین گوشی ذخیره است و جای دیگری ارسال نمی‌شود؛ پس اگر گوشی گم یا خراب شود یا برنامه پاک شود، اطلاعات از بین می‌رود. مرتب از «تنظیمات ← گرفتن پشتیبان» یک فایل بگیرید و در تلگرام، Google Drive یا کامپیوتر نگه دارید. برای انتقال به گوشی جدید از «بازگردانی» استفاده کنید.'],
    ['همگام‌سازی خودکار', 'در نسخه‌ی شخصی گوشی (با گزینه‌ی همگام‌سازی وای‌فای)، بعد از اولین همگام‌سازی دستی، گوشی خودش هر ۲ دقیقه و ۲۰ ثانیه بعد از هر تغییر با ویندوز همگام می‌شود؛ به شرط اینکه برنامه‌ی ویندوز باز باشد و هر دو روی یک وای‌فای باشند. از صفحه‌ی همگام‌سازی می‌توانید آن را خاموش کنید.'],
    ['ویندوز: میان‌برها و بارکدخوان', 'در صفحه‌ی اصلی ویندوز: Ctrl+F جست‌وجو، F2 فروش سریع، F3 فروش جدید، F4 ورود کالا، F5 فاکتورها. کادر جست‌وجو همیشه آماده است؛ بارکد را با بارکدخوان اسکن کنید و اگر کالا پیدا شود، کارت آن باز می‌شود. ویندوز هر روز یک پشتیبان خودکار (۷ نسخه‌ی آخر) در پوشه‌ی Documents/Asia Backup می‌گذارد.'],
    ['برگشت جزئی کالا', 'داخل فاکتور، دکمه\u200cی برگشت کالا (بالای صفحه) را بزنید و تعداد برگشتیِ هر قلم را مشخص کنید. موجودی به\u200cروز می\u200cشود و مبلغ فاکتور کم می\u200cشود. اگر فاکتور بدهی داشته باشد اول از بدهی کم می\u200cشود و بقیه را باید به مشتری پس بدهید.'],
    ['انبارگردانی', 'در «ورود کالا» دکمه\u200cی «انبارگردانی» را بزنید؛ کالاها را اسکن کنید و تعداد واقعیِ روی قفسه را بنویسید. برنامه کسری و اضافه را نشان می\u200cدهد و با «اعمال شمارش» موجودی همان کالاها اصلاح می\u200cشود. کالاهایی که نشمرده\u200cاید تغییری نمی\u200cکنند.'],
    ['هشدار ضرر', 'اگر قیمت یا تخفیف فاکتور از قیمت خرید کمتر شود، ردیف قرمز می\u200cشود و قبل از ثبت فاکتور تأیید می\u200cخواهد.'],
    ['بستن صندوق', 'گزارش\u200cها ← بستن صندوق روزانه: فروش نقد و کارت و نسیه، دریافت از بدهکاران و برگشتی\u200cهای هر روز را یک\u200cجا می\u200cبینید؛ با دکمه\u200cی اشتراک\u200cگذاری خلاصه را می\u200cفرستید.'],
    ['لیست خرید', 'گزارش\u200cها ← لیست خرید: کالاهای کم\u200cموجود با تعداد پیشنهادی نمایش داده می\u200cشود؛ ویرایش کنید و برای تأمین\u200cکننده بفرستید.'],
    ['فاکتور خرید', 'از «فاکتور خرید» کالاهای خریداری‌شده را اسکن یا انتخاب کنید و تعداد و قیمت خرید را بزنید. با ثبت، موجودی و قیمت خرید (و در صورت تیک‌خوردن، قیمت فروش) به‌روز می‌شود و اگر تأمین‌کننده انتخاب کرده باشید، مانده‌ی بدهی به او هم ثبت می‌شود.'],
    ['پیشنهاد قیمت', 'کالاهایی را نشان می‌دهد که قیمت فروششان کمتر از «قیمت خرید + درصد سود» است. چند کالا را تیک بزنید و با «اعمال» قیمت پیشنهادی را بگذارید.'],
    ['کاتالوگ', 'از «کاتالوگ» یک PDF یا عکس با عکس و قیمت کالاهای موجود بسازید و برای مشتری بفرستید. با انتخاب دسته می‌توانید کاتالوگ جداگانه بسازید.'],
    ['اعلان\u200cها', 'سررسید چک‌ها (یک روز قبل و روز سررسید) و یادآوری هفتگی بدهی مشتریان روی گوشی اعلان می‌شود. در «اعلان‌ها» اجازه‌ی اعلان را بدهید و با «اعلان آزمایشی» امتحان کنید.'],
    ['یادآوری بدهی', 'در «بدهکاران» یا صفحه\u200cی مشتری، دکمه\u200cی ارسال یک پیام آماده با مبلغ مانده می\u200cسازد که با تلگرام، واتساپ یا پیامک می\u200cفرستید.'],
    ['قیمت عمده', 'در صفحه\u200cی ثبت یا ویرایش کالا، «قیمت عمده» را (اختیاری) بنویسید. در فروش، کلید «فروش عمده» قیمت همه\u200cی کالاهایی را که قیمت عمده دارند عوض می\u200cکند؛ قیمت هر ردیف را هم می\u200cتوانید دستی تغییر دهید.'],
    ['ویرایش فاکتور', 'داخل فاکتور، دکمه\u200cی ویرایش را بزنید؛ اقلام، مشتری، تخفیف و نوع پرداخت را عوض کنید و «ذخیره تغییرات» را بزنید. شماره و تاریخ فاکتور همان می\u200cماند و موجودی خودکار اصلاح می\u200cشود. فاکتورِ دارای برگشت کالا را نمی\u200cتوان ویرایش کرد.'],
    ['برچسب قیمت قفسه', 'در صفحه\u200cی اصلی چند کالا را انتخاب کنید (یا بدون انتخاب، همه\u200cی لیست)، دکمه\u200cی ارسال را بزنید و «چاپ برچسب قیمت قفسه» را انتخاب کنید. برچسب\u200cها روی صفحه\u200cهای A4 (۳×۸) ساخته می\u200cشوند.'],
    ['ظاهر برنامه', 'تنظیمات ← ظاهر برنامه: رنگ اصلی، حالت روشن یا تیره، طرح رنگی، اندازه\u200cی نوشته و فشردگی صفحه\u200cها را عوض کنید. انتخاب شما ذخیره می\u200cشود.'],
    ['هزینه\u200cها و سود خالص', 'از «هزینه\u200cها» اجاره، حقوق، قبض و غیره را ثبت کنید. در «گزارش» و صفحه\u200cی هزینه\u200cها، سود خالص (سود فروش منهای هزینه\u200cها) برای همان بازه دیده می\u200cشود.'],
    ['فروش سریع', 'برای فروش نقد یا کارتِ پشت\u200cسرهم: «اسکن پشت\u200cسرهم» را بزنید و کالاها را یکی\u200cیکی اسکن کنید (بعد از هر اسکن دوباره دوربین باز می\u200cشود؛ برای بستن، دکمه\u200cی برگشت). برای تعداد بیشتر از دکمه\u200cی + استفاده کنید. با «ثبت نقد» یا «ثبت کارت» فاکتور فوری ثبت می\u200cشود. برای نسیه، تخفیف یا مشتری از «فروش جدید» استفاده کنید.'],
    ['تأمین\u200cکننده\u200cها', 'نام و تلفن عمده\u200cفروش\u200cها را ثبت کنید. داخل هر کدام «خرید نسیه» (بدهکار شدن به او) و «ثبت پرداخت» را بزنید تا مانده\u200cی حسابتان با او همیشه معلوم باشد.'],
    ['چک\u200cها', 'چک دریافتی یا پرداختی را با مبلغ و تاریخ سررسید (مثلاً ۱۴۰۵/۰۹/۱۵) ثبت کنید. تا ۳ روز مانده به سررسید و بعد از آن، در صفحه\u200cی اصلی هشدار می\u200cبینید. بعد از وصول یا پرداخت، دکمه\u200cی تیک را بزنید.'],
    ['کالاهای نمونه', 'در برنامه\u200cی خالی می\u200cتوانید «امتحان با کالاهای نمونه» را بزنید تا برنامه را بدون ثبت کالای واقعی امتحان کنید. بعد با «پاک کردن» در صفحه\u200cی اصلی فقط کالاهای نمونه حذف می\u200cشوند.'],
    ['منوی کناری', 'دکمه\u200cی ☰ بالای صفحه\u200cی اصلی همه\u200cی بخش\u200cها را به\u200cصورت دسته\u200cبندی\u200cشده نشان می\u200cدهد: مشتریان، بدهکاران، چک\u200cها، فاکتور خرید، تأمین\u200cکننده\u200cها، گزارش\u200cها، هزینه\u200cها، اکسل، کاتالوگ، ارسال خودکار، گارانتی، قیمت گروهی، اعلان\u200cها و تنظیمات. روی دکمه\u200cی ☰ وقتی چکی نزدیک سررسید باشد، نقطه\u200cی هشدار می\u200cآید. چهار دکمه\u200cی پرکاربرد (فروش سریع، فروش جدید، ورود کالا، فاکتورها) همیشه در صفحه\u200cی اصلی هستند.'],
    ['اینترنت و حریم خصوصی', 'اطلاعات برنامه روی همین دستگاه ذخیره می‌شود. فقط این‌ها چیزی بیرون می‌فرستند: دستیار (سؤال شما و اطلاعات لازم فروشگاه، شاید شامل نام و شماره‌ی مشتری، به سرویس هوش مصنوعی‌ای که خودتان تنظیم کرده‌اید)، ارسال خودکار (عکس، نام، ویژگی و قیمت کالا به تلگرام یا روبیکا)، جست‌وجو و گفت‌وگوی صوتی (صدا شاید توسط سرویس تشخیص گفتار گوشی پردازش شود)، همگام‌سازی وای‌فای (بین دستگاه‌های خودتان) و پشتیبانی که خودتان ارسال می‌کنید.'],
    ['گزارش خطا', 'اگر برنامه خطا داد یا درست کار نکرد، از «تنظیمات ← ارسال گزارش خطا» فایل را برای پشتیبانی بفرستید.'],
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('راهنمای برنامه')),
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Center(child: Padding(padding: const EdgeInsets.all(12), child: Image.asset('assets/logo.png', height: 90))),
          Center(child: Text('نسخه‌ی ${fa(appVer).replaceAll('.', '٫')}', style: TextStyle(color: cSub))),
          const SizedBox(height: 8),
          for (final e in items2) Card(child: ExpansionTile(title: Text(e[0], style: const TextStyle(fontWeight: FontWeight.bold)), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), expandedCrossAxisAlignment: CrossAxisAlignment.start, children: [Text(e[1], style: const TextStyle(height: 1.7))])),
        ]),
      );
}
