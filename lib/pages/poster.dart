part of '../main.dart';

// ---------------- ارسال خودکار به تلگرام و روبیکا ----------------
// تنظیمات (و توکن‌ها) در poster.json می‌ماند و وارد پشتیبان و همگام‌سازی نمی‌شود.
class Poster {
  static Map<String, dynamic> cfg = {};
  static final status = ValueNotifier<String>('');
  static Timer? _timer;
  static bool _busy = false, _warned = false;
  static DateTime? _lastTry;

  static File get _file => File('${docDir.path}/poster.json');
  static String s(String k) => '${cfg[k] ?? ''}';
  static int n(String k, int d) => (cfg[k] ?? d) as int;
  static bool get on => cfg['on'] == true;

  static Future<void> load() async {
    try {
      if (await _file.exists()) cfg = Map<String, dynamic>.from(jsonDecode(await _file.readAsString()) as Map);
    } catch (e, st) {
      logErr(e, st);
    }
  }

  static Future<void> save() => _file.writeAsString(jsonEncode(cfg), flush: true);

  /// فقط تا وقتی برنامه باز است کار می‌کند.
  static Future<void> start() async {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => tick());
    await load();
    await tick();
  }

  static Future<void> tick() async {
    if (!on || _busy) return;
    final now = DateTime.now();
    final from = n('from', 9), to = n('to', 22);
    if (now.hour < from || now.hour >= to) return;
    final last = DateTime.tryParse(s('last'));
    if (last != null && now.difference(last).inMinutes < n('every', 120)) return;
    if (_lastTry != null && now.difference(_lastTry!).inMinutes < 5) return;
    _lastTry = now;
    await sendNext();
  }

  static Future<void> sendNext() async {
    if (_busy) return;
    _busy = true;
    try {
      final all = items.where((p) => p.qty > 0 && p.photoFile?.existsSync() == true && (s('cat').isEmpty || p.cat == s('cat'))).toList();
      if (all.isEmpty) {
        status.value = 'کالای موجود و عکس‌داری برای ارسال نیست';
        return;
      }
      final sent = List<String>.from(cfg['sent'] ?? []);
      var p = all.where((x) => !sent.contains(x.id)).firstOrNull;
      if (p == null) {
        sent.clear(); // دور تازه
        p = all.first;
      }
      final text = [p.name, p.note, if (p.warranty > 0) '${fa('${p.warranty}')} ماه گارانتی', 'قیمت: ${money(p.sell)} تومان', s('footer')].where((x) => x.isNotEmpty).join('\n');
      final errors = <String>[];
      var ok = 0;
      for (final (name, token, chat, send) in [('تلگرام', s('tgToken'), s('tgChat'), _telegram), ('روبیکا', s('rbToken'), s('rbChat'), _rubika)]) {
        if (token.isEmpty || chat.isEmpty) continue;
        try {
          await send(token, chat, p.photoFile!, text);
          ok++;
        } catch (e) {
          // متن خطا ممکن است آدرس حاوی توکن باشد
          errors.add('$name: ${'$e'.replaceAll(token, '***')}');
        }
      }
      if (ok > 0) {
        // اگر یکی از دو کانال موفق شد، کالا تکرار نمی‌شود
        cfg['sent'] = [...sent, p.id];
        cfg['last'] = DateTime.now().toIso8601String();
        _warned = false;
        await save();
      } else if (errors.isNotEmpty && !_warned) {
        _warned = true;
        await notifyOffline();
      }
      status.value = errors.isNotEmpty ? errors.join('\n') : (ok > 0 ? 'ارسال شد: ${p.name}' : 'توکن و شناسه‌ی کانال وارد نشده');
    } catch (e, st) {
      logErr(e, st);
      status.value = 'ارسال ناموفق بود';
    } finally {
      _busy = false;
    }
  }

  static HttpClient _client([String proxy = '']) {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    if (proxy.isNotEmpty) c.findProxy = (_) => 'PROXY $proxy';
    return c;
  }

  static Future<Map> _post(HttpClient c, Uri url, String type, List<int> body) async {
    final rq = await c.postUrl(url);
    rq.headers.set('content-type', type);
    rq.contentLength = body.length;
    rq.add(body);
    final rs = await rq.close().timeout(const Duration(seconds: 90));
    final t = await utf8.decodeStream(rs);
    if (rs.statusCode != 200) throw Exception('خطای ${rs.statusCode} $t');
    final m = jsonDecode(t) as Map;
    if (m['ok'] == false || (m['status'] != null && m['status'] != 'OK')) throw Exception(t);
    return m;
  }

  static Future<Map> _upload(HttpClient c, Uri url, String field, File f, [Map<String, String> fields = const {}]) async {
    const b = '----asiaPoster7d93';
    final body = BytesBuilder();
    void w(String x) => body.add(utf8.encode(x));
    fields.forEach((k, v) => w('--$b\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n'));
    w('--$b\r\nContent-Disposition: form-data; name="$field"; filename="p.jpg"\r\nContent-Type: image/jpeg\r\n\r\n');
    body.add(await f.readAsBytes());
    w('\r\n--$b--\r\n');
    return _post(c, url, 'multipart/form-data; boundary=$b', body.takeBytes());
  }

  static Future<void> _telegram(String token, String chat, File photo, String text) async {
    final c = _client(s('proxy'));
    try {
      await _upload(c, Uri.parse('https://api.telegram.org/bot$token/sendPhoto'), 'photo', photo, {'chat_id': chat, 'caption': text});
    } finally {
      c.close(force: true);
    }
  }

  static Future<Map> rubikaCall(HttpClient c, String token, String method, Map body) =>
      _post(c, Uri.parse('https://botapi.rubika.ir/v3/$token/$method'), 'application/json', utf8.encode(jsonEncode(body)));

  static Future<void> _rubika(String token, String chat, File photo, String text) async {
    final c = _client();
    try {
      final r = await rubikaCall(c, token, 'requestSendFile', {'type': 'Image'});
      final url = '${(r['data'] ?? r)['upload_url']}';
      final u = await _upload(c, Uri.parse(url), 'file', photo);
      final id = (u['data'] ?? u)['file_id'];
      if (id == null) throw Exception('آپلود عکس ناموفق بود');
      await rubikaCall(c, token, 'sendFile', {'chat_id': chat, 'file_id': id, 'text': text});
    } finally {
      c.close(force: true);
    }
  }
}

class PosterPage extends StatefulWidget {
  const PosterPage({super.key});
  @override
  State<PosterPage> createState() => _PosterState();
}

class _PosterState extends State<PosterPage> {
  Future<void> set(String k, Object? v) async {
    setState(() => Poster.cfg[k] = v);
    await Poster.save();
  }

  Widget field(String k, String label) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(initialValue: Poster.s(k), textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: label), onChanged: (v) => set(k, v.trim())),
      );

  Widget pick(String label, String k, int def, Map<int, String> opts) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: DropdownButtonFormField<int>(
          value: opts.containsKey(Poster.n(k, def)) ? Poster.n(k, def) : def,
          decoration: InputDecoration(labelText: label),
          items: [for (final e in opts.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => set(k, v),
        ),
      );

  /// شناسه‌ی چت‌هایی که ربات روبیکا پیامشان را دیده.
  Future<void> findRubika() async {
    final c = HttpClient();
    try {
      final r = await Poster.rubikaCall(c, Poster.s('rbToken'), 'getUpdates', {'limit': 50});
      final ids = {for (final u in ((r['data'] ?? r)['updates'] as List? ?? [])) '${u['chat_id']}'};
      Poster.status.value = ids.isEmpty ? 'چیزی پیدا نشد. یک پیام در کانال بگذارید و دوباره بزنید.' : 'شناسه‌ها:\n${ids.join('\n')}';
    } catch (e) {
      Poster.status.value = 'خطا؛ توکن و اینترنت را بررسی کنید';
    } finally {
      c.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = {for (var h = 0; h <= 24; h++) h: fa('$h')};
    return Scaffold(
      appBar: AppBar(title: const Text('ارسال خودکار')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SwitchListTile(
          title: Text(Poster.on ? 'روشن' : 'خاموش'),
          subtitle: const Text('فقط تا وقتی برنامه باز است ارسال می‌شود. فقط روی یک دستگاه روشن کنید تا پست تکراری نرود.'),
          value: Poster.on,
          onChanged: (v) async {
            await set('on', v);
            if (v) await Poster.tick();
          },
        ),
        pick('فاصله‌ی پست‌ها', 'every', 120, const {30: 'نیم ساعت', 60: '۱ ساعت', 120: '۲ ساعت', 180: '۳ ساعت', 360: '۶ ساعت'}),
        pick('از ساعت', 'from', 9, hours),
        pick('تا ساعت', 'to', 22, hours),
        field('cat', 'فقط این دسته (خالی = همه)'),
        field('footer', 'متن پایین هر پست (تلفن، آدرس…)'),
        field('tgToken', 'توکن ربات تلگرام'),
        field('tgChat', 'کانال تلگرام (مثل @mychannel)'),
        field('proxy', 'پروکسی تلگرام، اگر لازم است (127.0.0.1:10809)'),
        field('rbToken', 'توکن ربات روبیکا'),
        field('rbChat', 'شناسه‌ی کانال روبیکا'),
        TextButton(onPressed: findRubika, child: const Text('پیدا کردن شناسه‌ی روبیکا')),
        FilledButton.icon(onPressed: () => guard(context, Poster.sendNext), icon: const Icon(Icons.send), label: const Text('ارسال آزمایشی (یک کالا)')),
        ValueListenableBuilder<String>(valueListenable: Poster.status, builder: (_, v, __) => Padding(padding: const EdgeInsets.only(top: 10), child: SelectableText(v))),
      ]),
    );
  }
}
