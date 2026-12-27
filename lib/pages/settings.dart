part of '../main.dart';

// ---------------- Settings ----------------
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  late final shopC = TextEditingController(text: st.shop);
  late final phoneC = TextEditingController(text: st.phone);
  late final addrC = TextEditingController(text: st.address);
  late final footC = TextEditingController(text: st.footer);
  late final lowC = TextEditingController(text: fa('${st.low}'));
  late final noC = TextEditingController(text: fa('${st.nextNo}'));
  String? logo;
  @override
  void initState() {
    super.initState();
    logo = st.logo;
  }

  Future<void> setPin() async {
    final a = TextEditingController(), b = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('رمز جدید (حداقل ۴ کاراکتر)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'رمز')),
          TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'تکرار رمز')),
          const Text('بهتر است رمز از حروف انگلیسی و عدد باشد. اگر رمز را فراموش کنید، فقط با پاک کردن برنامه و بازگردانی یک پشتیبانِ قدیمی (بدون رمز) می‌توانید وارد شوید. پس پشتیبان بگیرید.', style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ذخیره')),
        ],
      ),
    );
    if (ok != true) return;
    final p = en(a.text);
    if (p.length < 4 || p != en(b.text)) {
      if (mounted) snack(context, 'رمز باید حداقل ۴ کاراکتر و در هر دو کادر یکسان باشد');
      return;
    }
    st.pin = await makePinHash(p);
    st.pinFails = 0;
    st.pinLock = null;
    await saveSt();
    if (mounted) setState(() {});
  }

  Future<void> clearPin() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('رمز فعلی را وارد کنید'),
        content: TextField(controller: c, obscureText: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('خاموش کردن')),
        ],
      ),
    );
    if (ok == true) {
      await upgradeOldPin(en(c.text));
      final err = await verifyPin(en(c.text));
      if (err == null) {
        st.pin = null;
        await saveSt();
      } else if (mounted) {
        snack(context, err);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> backup() async {
    await shareBackup(context);
    if (mounted) setState(() {});
  }

  Future<void> sendLog() async {
    final f = File('${docDir.path}/errors.log');
    if (!await f.exists() || await f.length() == 0) {
      if (mounted) snack(context, 'تا حالا خطایی ثبت نشده است');
      return;
    }
    final tmp = await getTemporaryDirectory();
    final out = File('${tmp.path}/asia-errors.txt');
    await out.writeAsString('asia_prices $appVer | ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n\n${await f.readAsString()}');
    await xShareFiles([XFile(out.path)], text: 'گزارش خطای حسابداری آسیا');
  }

  Future<void> restore() async {
    final x = await openFile();
    if (x == null) return;
    try {
      List<int> raw = await x.readAsBytes();
      if (isSealedFile(raw)) {
        if (!mounted) return;
        final pw = await askPassword(context, 'رمز فایل پشتیبان');
        if (pw == null) return;
        raw = await openSealedFile(pw, raw);
      }
      final ar = ZipDecoder().decodeBytes(raw);
      if (!ar.files.any((f) => f.name == 'products.json' || f.name == 'invoices.json')) {
        if (mounted) snack(context, 'این فایل، پشتیبان این برنامه نیست');
        return;
      }
      // اول همه چیز بررسی می‌شود؛ تا فایل سالم نباشد به داده‌ی فعلی دست نمی‌زنیم
      final data = <String, List<int>>{};
      final photos = <String, List<int>>{};
      for (final f in ar.files) {
        if (!f.isFile) continue;
        if (dataFiles.contains(f.name)) {
          var bytes = f.content as List<int>;
          final j = jsonDecode(utf8.decode(bytes));
          if (f.name == 'sync.json' && j is Map) {
            // هویت تازه برای این دستگاه؛ سابقه‌ی موجودی دستگاه قبلی حفظ می‌شود
            j['self'] = 'r${randomCode(12)}';
            j['code'] = randomCode();
            j['lastIp'] = '';
            bytes = utf8.encode(jsonEncode(j));
          }
          data[f.name] = bytes;
        } else if (RegExp(r'^photos/[A-Za-z0-9_\-][A-Za-z0-9_.\-]*$').hasMatch(f.name)) {
          photos[f.name] = f.content as List<int>;
        }
      }
      if (!mounted) return;
      if (!await confirmDlg(context, 'اطلاعات فعلی برنامه با اطلاعات فایل پشتیبان جایگزین می‌شود.', 'بازگردانی')) return;
      for (final e in photos.entries) {
        await File('${docDir.path}/${e.key}').writeAsBytes(e.value, flush: true);
      }
      await commitFiles(docDir.path, data, [for (final n in dataFiles) if (!data.containsKey(n)) n]);
      await loadDb();
      if (mounted) {
        snack(context, 'بازگردانی انجام شد');
        Navigator.pop(context);
      }
    } catch (e, s) {
      logErr(e, s);
      if (mounted) snack(context, 'خواندن پشتیبان ناموفق بود (رمز اشتباه یا فایل خراب). داده‌ی فعلی دست نخورد.');
    }
  }

  Future<void> save() async {
    st.shop = shopC.text.trim();
    st.phone = en(phoneC.text).trim();
    st.address = addrC.text.trim();
    st.footer = footC.text.trim();
    st.low = pInt(lowC.text);
    st.nextNo = pInt(noC.text) == 0 ? st.nextNo : pInt(noC.text);
    st.logo = logo;
    await saveSt();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const bd = OutlineInputBorder();
    final f = logo == null ? null : File('${docDir.path}/photos/$logo');
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات فروشگاه')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const ThemeCard(),
        Card(child: ListTile(leading: const Icon(Icons.help_outline), title: const Text('راهنمای برنامه'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpPage())))),
        Card(child: ListTile(leading: const Icon(Icons.bug_report_outlined), title: const Text('ارسال گزارش خطا'), subtitle: const Text('اگر برنامه مشکل داشت، این فایل را برای پشتیبانی بفرستید'), onTap: sendLog)),
        Card(child: ListTile(leading: const Icon(Icons.lock_outline), title: const Text('قفل برنامه با رمز'), subtitle: Text(st.pin == null ? 'خاموش' : 'روشن'), trailing: Switch(value: st.pin != null, onChanged: (v) => v ? setPin() : clearPin()))),
        Center(
          child: Container(
            width: 110, height: 110,
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(8)),
            child: (f != null && f.existsSync()) ? Image.file(f, fit: BoxFit.contain) : const Icon(Icons.storefront, size: 50, color: Colors.grey),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(onPressed: () async { final n = await pickPhoto(ImageSource.gallery); if (n != null) setState(() => logo = n); }, icon: const Icon(Icons.image), label: const Text('انتخاب لوگو')),
          if (logo != null) TextButton(onPressed: () => setState(() => logo = null), child: const Text('حذف لوگو')),
        ]),
        const SizedBox(height: 8),
        TextField(controller: shopC, decoration: InputDecoration(labelText: 'نام فروشگاه', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: phoneC, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: 'تلفن', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: addrC, maxLines: 2, decoration: InputDecoration(labelText: 'آدرس', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        TextField(controller: footC, decoration: InputDecoration(labelText: 'متن پایین فاکتور', border: bd, filled: true, fillColor: cFill)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: lowC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'هشدار کم‌موجودی (تعداد)', border: bd, filled: true, fillColor: cFill))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: noC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'شماره‌ی فاکتور بعدی', border: bd, filled: true, fillColor: cFill))),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: const Padding(padding: EdgeInsets.all(10), child: Text('ذخیره', style: TextStyle(fontSize: 18)))),
        const Divider(height: 32),
        const Text('پشتیبان‌گیری', style: TextStyle(fontWeight: FontWeight.bold)),
        Text(st.lastBackup == null ? 'هنوز پشتیبان نگرفته‌اید' : 'آخرین پشتیبان: ${shamsi(DateTime.parse(st.lastBackup!))}'),
        if (autoBackupDir.isNotEmpty) Text('پشتیبان خودکار روزانه (۷ نسخه‌ی آخر): $autoBackupDir', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.tonalIcon(onPressed: backup, icon: const Icon(Icons.upload_file), label: const Text('گرفتن پشتیبان'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.tonalIcon(onPressed: restore, icon: const Icon(Icons.restore), label: const Text('بازگردانی'))),
        ]),
      ]),
    );
  }
}
