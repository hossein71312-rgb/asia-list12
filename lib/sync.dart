import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'main.dart';
import 'sync_core.dart';
import 'sync_net.dart';

SyncEngine? syncEng;
SyncServer? syncServer;
final rootMessenger = GlobalKey<ScaffoldMessengerState>();
final syncLog = ValueNotifier<List<String>>(<String>[]);

void _log(String m) {
  final n = DateTime.now();
  final t = '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
  final l = [...syncLog.value, '$t  $m'];
  syncLog.value = l.length > 30 ? l.sublist(l.length - 30) : l;
}

void _toast(String m) => rootMessenger.currentState?.showSnackBar(SnackBar(content: Text(m)));

// ---------- bridge between the app data and the sync engine ----------
SyncData _syncRead() => SyncData(
      products: items.map((e) => e.toJson()).toList(),
      customers: customers.map((e) => e.toJson()).toList(),
      expenses: expenses.map((e) => e.toJson()).toList(),
      suppliers: suppliers.map((e) => e.toJson()).toList(),
      cheques: cheques.map((e) => e.toJson()).toList(),
      invoices: invoices.map((e) => e.toJson()).toList(),
    );

void _copyProd(Product a, Product b) {
  a.name = b.name;
  a.code = b.code;
  a.barcode = b.barcode;
  a.cat = b.cat;
  a.buy = b.buy;
  a.sell = b.sell;
  a.sell2 = b.sell2;
  a.qty = b.qty;
  a.profit = b.profit;
  a.photo = b.photo;
  a.updated = b.updated;
  a.hist = b.hist;
}

Future<void> _syncWrite(SyncData d) async {
  final old = <String, Product>{for (final p in items) p.id: p};
  final np = <Product>[];
  for (final j in d.products) {
    final x = Product.fromJson(j);
    final o = old[x.id];
    if (o == null) {
      np.add(x);
    } else {
      _copyProd(o, x);
      np.add(o);
    }
  }
  items = np;
  customers = d.customers.map(Customer.fromJson).toList();
  expenses = d.expenses.map(Expense.fromJson).toList();
  suppliers = d.suppliers.map(Supplier.fromJson).toList();
  cheques = d.cheques.map(Cheque.fromJson).toList();
  invoices = d.invoices.map(Invoice.fromJson).toList();
  var mx = 0;
  for (final v in invoices) {
    if (v.no > mx) mx = v.no;
  }
  if (st.nextNo <= mx) st.nextNo = mx + 1;
  await tx(() async {
    await saveDb();
    await saveInv();
    await saveCust();
    await saveExp();
    await saveSup();
    await saveChq();
    await saveSt();
  });
  WidgetsBinding.instance.addPostFrameCallback((_) => rebuildAll());
}

Future<void> _syncSave(SyncState s) => wData('sync.json', jsonEncode(s.toJson()));

Future<void> syncInit() async {
  SyncState? s;
  final f = fData('sync.json');
  if (await f.exists()) {
    try {
      s = SyncState.fromJson(jsonDecode(await f.readAsString()));
    } catch (_) {}
  }
  final fresh = s == null;
  final cur = s ?? SyncState.create(Platform.isWindows ? 'ویندوز' : 'گوشی', items.length * 31 + invoices.length);
  final e = SyncEngine(cur, _syncRead, _syncWrite, _syncSave);
  syncEng = e;
  if (fresh) {
    syncNote(cur, _syncRead(), DateTime.now().toUtc().toIso8601String(), stamp: false);
    await _syncSave(cur);
  } else {
    await e.note();
    await _syncSave(cur); // اگر کد قدیمی با کد ۱۶ رقمی عوض شده، ماندگار شود
  }
}

/// Called after every data file write; records stock changes and edits.
void syncHook() {
  final e = syncEng;
  if (e == null) return;
  e.note().catchError((Object x) {
    logErr(x);
  });
  _autoSoon();
}

// ---------- automatic sync (phone side) ----------
Timer? _autoTimer;
Timer? _debounce;
bool _netBusy = false;
bool _autoFailed = false;

/// The stored link looks like `host|code` (auto sync on) or `host|code|0` (auto sync off).
bool _autoOn() {
  final p = (syncEng?.s.lastIp ?? '').split('|');
  return !(p.length > 2 && p[2] == '0');
}

String _mkIp(String host, String code, bool auto) => auto ? '$host|$code' : '$host|$code|0';

void _autoSoon() {
  if (!Platform.isAndroid || _netBusy || !_autoOn()) return;
  _debounce?.cancel();
  _debounce = Timer(const Duration(seconds: 20), syncAutoRun);
}

void syncAutoStart() {
  if (!Platform.isAndroid) return;
  _autoTimer?.cancel();
  _autoTimer = Timer.periodic(const Duration(minutes: 2), (_) => syncAutoRun());
  Timer(const Duration(seconds: 8), syncAutoRun);
}

Future<void> syncAutoRun() async {
  if (_netBusy) return;
  final e = syncEng;
  if (e == null || !_autoOn()) return;
  final p = e.s.lastIp.split('|');
  if (p.length < 2 || p[0].trim().isEmpty || p[1].trim().isEmpty) return;
  try {
    await syncOverNet(p[0], p[1]);
    if (_autoFailed) _log('اتصال به رایانه دوباره برقرار شد');
    _autoFailed = false;
  } catch (_) {
    if (!_autoFailed) _log('همگام‌سازی خودکار: رایانه در دسترس نیست');
    _autoFailed = true;
  }
}

// ---------- photos ----------
String get _photoPath => '${docDir.path}/photos';

List<String> _havePhotos() {
  try {
    return Directory(_photoPath).listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toList();
  } catch (_) {
    return <String>[];
  }
}

List<String> _missingPhotos() {
  final out = <String>[];
  for (final p in items) {
    final n = p.photo;
    if (n != null && n.isNotEmpty && !File('$_photoPath/$n').existsSync()) out.add(n);
  }
  return out;
}

Future<List<int>?> _readPhoto(String n) async {
  final f = File('$_photoPath/$n');
  return await f.exists() ? await f.readAsBytes() : null;
}

Future<void> _writePhoto(String n, List<int> b) async {
  await File('$_photoPath/$n').writeAsBytes(b, flush: true);
}

// ---------- LAN ----------
Future<void> syncServerStart() async {
  if (!Platform.isWindows) return;
  if (syncServer?.running ?? false) return;
  syncServer ??= SyncServer(
    getCode: () => syncEng?.s.code ?? '',
    onPackage: (pkg) async {
      final e = syncEng!;
      final r = await e.mergeIn(pkg);
      _log('دریافت از ${pkg['name']}: ${r.summary}');
      return e.package();
    },
    havePhotos: _havePhotos,
    missingPhotos: _missingPhotos,
    readPhoto: _readPhoto,
    writePhoto: _writePhoto,
    log: _log,
  );
  try {
    await syncServer!.start(8765);
    _log('آماده‌ی دریافت از گوشی (پورت 8765)');
  } catch (e) {
    _log('روشن شدن دریافت ناموفق بود: $e');
  }
}

Future<String> syncOverNet(String hostPort, String code) async {
  if (_netBusy) throw Exception('همگام‌سازی در حال انجام است؛ چند لحظه صبر کنید');
  _netBusy = true;
  try {
    return await _syncOverNet(hostPort, code);
  } finally {
    _netBusy = false;
  }
}

Future<String> _syncOverNet(String hostPort, String code) async {
  final e = syncEng!;
  final pkg = await e.package();
  final r = await SyncClient.run(
    hostPort: hostPort,
    code: code,
    pkg: pkg,
    myPhotos: _havePhotos(),
    apply: (remote) async => (await e.mergeIn(remote)).summary,
    missingPhotos: _missingPhotos,
    readPhoto: _readPhoto,
    writePhoto: _writePhoto,
  );
  e.s.lastIp = _mkIp(hostPort, code, _autoOn());
  await _syncSave(e.s);
  return '${r.summary}\nعکس دریافتی: ${fa('${r.photosIn}')} | عکس ارسالی: ${fa('${r.photosOut}')}';
}

// ---------- file ----------
Future<String> syncExportFile() async {
  final e = syncEng!;
  final pkg = await e.package();
  final ar = Archive();
  final data = utf8.encode(jsonEncode(pkg));
  ar.addFile(ArchiveFile('sync.json', data.length, data));
  for (final p in items) {
    final n = p.photo;
    if (n == null || n.isEmpty) continue;
    final f = File('$_photoPath/$n');
    if (await f.exists()) {
      final b = await f.readAsBytes();
      ar.addFile(ArchiveFile('photos/$n', b.length, b));
    }
  }
  final z = ZipEncoder().encode(ar);
  if (z == null) throw Exception('ساخت فایل ناموفق بود');
  final name = 'asia-sync-${DateTime.now().toIso8601String().substring(0, 10)}-${DateTime.now().millisecondsSinceEpoch % 100000}.zip';
  if (Platform.isWindows) {
    final loc = await getSaveLocation(suggestedName: name, acceptedTypeGroups: [XTypeGroup(label: 'zip', extensions: ['zip'])]);
    if (loc == null) return 'لغو شد';
    await File(loc.path).writeAsBytes(z);
    return 'فایل همگام‌سازی ذخیره شد. آن را به دستگاه دیگر ببرید و «دریافت فایل» را بزنید.';
  }
  final tmp = await getTemporaryDirectory();
  final path = '${tmp.path}/$name';
  await File(path).writeAsBytes(z);
  await Share.shareXFiles([XFile(path)], text: 'فایل همگام‌سازی حسابداری آسیا');
  return 'فایل برای ارسال آماده شد.';
}

final _safeName = RegExp(r'^[A-Za-z0-9_.\-]+$');

Future<String> syncImportFile() async {
  final x = await openFile();
  if (x == null) return 'لغو شد';
  final ar = ZipDecoder().decodeBytes(await x.readAsBytes());
  ArchiveFile? sj;
  for (final f in ar.files) {
    if (f.name == 'sync.json') sj = f;
  }
  if (sj == null) throw Exception('این فایل، بسته‌ی همگام‌سازی نیست');
  var photos = 0;
  for (final f in ar.files) {
    if (!f.isFile || !f.name.startsWith('photos/')) continue;
    final n = f.name.substring(7);
    if (!_safeName.hasMatch(n)) continue;
    final t = File('$_photoPath/$n');
    if (!await t.exists()) {
      await t.writeAsBytes(f.content as List<int>);
      photos++;
    }
  }
  final pkg = Map<String, dynamic>.from(jsonDecode(utf8.decode(sj.content as List<int>)) as Map);
  final st = await syncEng!.mergeIn(pkg);
  return '${st.summary}\nعکس جدید: ${fa('$photos')}';
}

// ---------- Windows helpers ----------
Future<String?> winPickPhoto() async {
  final x = await openFile(acceptedTypeGroups: [XTypeGroup(label: 'عکس', extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'])]);
  if (x == null) return null;
  final bytes = await x.readAsBytes();
  var out = bytes;
  try {
    final im = img.decodeImage(bytes);
    if (im != null) {
      final r = im.width > 900 ? img.copyResize(im, width: 900) : im;
      out = Uint8List.fromList(img.encodeJpg(r, quality: 70));
    }
  } catch (_) {}
  final name = '${DateTime.now().millisecondsSinceEpoch}.jpg';
  await File('$_photoPath/$name').writeAsBytes(out);
  return name;
}

Future<void> xShareFiles(List<XFile> files, {String? text}) async {
  if (!Platform.isWindows) {
    await Share.shareXFiles(files, text: text);
    return;
  }
  for (final f in files) {
    final loc = await getSaveLocation(suggestedName: f.name);
    if (loc == null) return;
    await File(loc.path).writeAsBytes(await f.readAsBytes());
  }
  _toast('فایل ذخیره شد');
}

Future<void> xShareText(String t) async {
  if (!Platform.isWindows) {
    await Share.share(t);
    return;
  }
  await Clipboard.setData(ClipboardData(text: t));
  _toast('متن کپی شد؛ هر جا خواستید Paste کنید');
}

Future<void> xSharePdf({required Uint8List bytes, required String filename}) async {
  if (!Platform.isWindows) {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return;
  }
  final loc = await getSaveLocation(suggestedName: filename);
  if (loc == null) return;
  await File(loc.path).writeAsBytes(bytes);
  _toast('فایل ذخیره شد');
}

// ---------- screen ----------
class SyncPage extends StatefulWidget {
  const SyncPage({super.key});
  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  late final TextEditingController hostC;
  late final TextEditingController codeC;
  bool busy = false;
  String result = '';
  List<String> ips = [];

  @override
  void initState() {
    super.initState();
    final parts = (syncEng?.s.lastIp ?? '').split('|');
    hostC = TextEditingController(text: parts.isNotEmpty ? parts[0] : '');
    codeC = TextEditingController(text: parts.length > 1 ? parts[1] : '');
    syncLog.addListener(_refresh);
    loadIps();
  }

  @override
  void dispose() {
    syncLog.removeListener(_refresh);
    hostC.dispose();
    codeC.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> loadIps() async {
    try {
      final l = await NetworkInterface.list(type: InternetAddressType.IPv4);
      final o = <String>[];
      for (final i in l) {
        for (final a in i.addresses) {
          if (!a.isLoopback && !a.address.startsWith('169.254.')) o.add(a.address);
        }
      }
      int rank(String a) {
        if (a.startsWith('192.168.')) return 0;
        if (a.startsWith('10.')) return 1;
        final q = a.split('.');
        if (a.startsWith('172.') && q.length > 1) {
          final n = int.tryParse(q[1]) ?? 0;
          if (n >= 16 && n <= 31) return 2;
        }
        return 3;
      }
      o.sort((x, y) => rank(x).compareTo(rank(y)));
      if (mounted) setState(() => ips = o);
    } catch (_) {}
  }

  Future<void> run(Future<String> Function() f) async {
    setState(() {
      busy = true;
      result = '';
    });
    try {
      final r = await f();
      if (mounted) setState(() => result = r);
    } catch (e, s) {
      logErr(e, s);
      if (mounted) setState(() => result = 'خطا: ${'$e'.replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String lastText(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    return '${shamsi(d)}  ${fa(d.hour.toString().padLeft(2, '0'))}:${fa(d.minute.toString().padLeft(2, '0'))}';
  }

  Widget card(List<Widget> c) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: c)));

  @override
  Widget build(BuildContext context) {
    final e = syncEng;
    const bold = TextStyle(fontWeight: FontWeight.bold, fontSize: 15);
    const ltr = TextDirection.ltr;
    final running = syncServer?.running ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('همگام‌سازی گوشی و ویندوز')),
      body: e == null
          ? const Center(child: Text('آماده نیست'))
          : ListView(padding: const EdgeInsets.all(12), children: [
              card([
                Text('این دستگاه: ${e.s.name}', style: bold),
                if (e.s.last.isNotEmpty) Text('آخرین همگام‌سازی: ${lastText(e.s.last)}'),
                const SizedBox(height: 6),
                const Text('فروش و ورود کالا به‌صورت «تغییر» ادغام می‌شود، نه عدد نهایی؛ پس اگر روی هر دو دستگاه فروش بزنید موجودی درست جمع می‌شود. بار اول: برنامه‌ی ویندوز را خالی نگه دارید (کالایی ثبت نکنید) و از روی گوشی همگام کنید.', style: TextStyle(height: 1.6)),
              ]),
              if (Platform.isWindows)
                card([
                  const Text('دریافت از گوشی (وای‌فای)', style: bold),
                  Text('وضعیت: ${running ? 'روشن' : 'خاموش'}'),
                  const SizedBox(height: 4),
                  if (ips.isNotEmpty) const Text('این آدرس و کد را در گوشی وارد کنید:'),
                  for (final i in ips) SelectableText('$i:8765', textDirection: ltr, style: bold),
                  SelectableText('کد: ${e.s.code}', textDirection: ltr, style: bold),
                  const SizedBox(height: 6),
                  FilledButton.tonal(
                    onPressed: () async {
                      if (running) {
                        await syncServer?.stop();
                        _log('دریافت خاموش شد');
                      } else {
                        await syncServerStart();
                      }
                      if (mounted) setState(() {});
                    },
                    child: Text(running ? 'خاموش کردن' : 'روشن کردن'),
                  ),
                  const Text('اگر ویندوز پرسید، اجازه‌ی دسترسی در «شبکه‌ی خصوصی» را بدهید. گوشی (نسخه‌ی شخصی) خودش هر چند دقیقه همگام می‌کند؛ این برنامه باید باز باشد.', style: TextStyle(fontSize: 12)),
                ])
              else
                card([
                  const Text('همگام‌سازی با رایانه (وای‌فای)', style: bold),
                  const Text('هر دو روی یک وای‌فای باشند و برنامه‌ی ویندوز باز باشد.'),
                  const SizedBox(height: 6),
                  TextField(controller: hostC, textDirection: ltr, decoration: const InputDecoration(labelText: 'آدرس رایانه (مثل 192.168.1.20:8765)', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  TextField(controller: codeC, textDirection: ltr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'کد', border: OutlineInputBorder())),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('همگام‌سازی خودکار'),
                    subtitle: const Text('هر ۲ دقیقه و ۲۰ ثانیه بعد از هر تغییر، وقتی برنامه‌ی ویندوز در دسترس است'),
                    value: _autoOn(),
                    onChanged: (v) async {
                      e.s.lastIp = _mkIp(en(hostC.text), en(codeC.text).trim(), v);
                      await _syncSave(e.s);
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: busy ? null : () => run(() => syncOverNet(en(hostC.text), en(codeC.text).trim())),
                    icon: const Icon(Icons.sync),
                    label: const Text('همگام‌سازی کن'),
                  ),
                  const Text('این بخش فقط در نسخه‌ی شخصی (ساخته‌شده با گزینه‌ی همگام‌سازی وای‌فای) کار می‌کند.', style: TextStyle(fontSize: 12)),
                ]),
              card([
                const Text('همگام‌سازی با فایل', style: bold),
                const Text('بدون شبکه: روی یک دستگاه فایل بسازید، با تلگرام/روبیکا/فلش به دستگاه دیگر ببرید و آنجا «دریافت» کنید. بعد از آن برعکسش را هم انجام دهید.'),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: FilledButton.tonalIcon(onPressed: busy ? null : () => run(syncExportFile), icon: const Icon(Icons.upload_file), label: const Text('ساخت فایل'))),
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton.tonalIcon(onPressed: busy ? null : () => run(syncImportFile), icon: const Icon(Icons.download), label: const Text('دریافت فایل'))),
                ]),
              ]),
              if (busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
              if (result.isNotEmpty) card([SelectableText(result, style: const TextStyle(height: 1.6))]),
              if (syncLog.value.isNotEmpty) card([const Text('گزارش', style: bold), for (final l in syncLog.value.reversed.take(8)) Text(l, style: TextStyle(fontSize: 12, color: cSub))]),
            ]),
    );
  }
}
