// Pure Dart (dart:io only). Local-network sync transport.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'secure.dart';

final _photoName = RegExp(r'^[A-Za-z0-9_.\-]+$');

final _netSalt = utf8.encode('asia-sync-v2');
Future<SecretKey> _netKey(String code) => deriveKey(code.replaceAll(' ', ''), _netSalt);

Future<List<int>> _readAll(Stream<List<int>> s, [int max = 60 << 20]) async {
  final b = BytesBuilder();
  await for (final c in s) {
    b.add(c);
    if (b.length > max) throw Exception('داده بیش از حد بزرگ است');
  }
  return b.takeBytes();
}

class SyncServer {
  final _fails = <String, int>{};
  final _blockedUntil = <String, DateTime>{};
  String _keyCode = '';
  Future<SecretKey>? _key;
  final String Function() getCode;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> pkg) onPackage;
  final List<String> Function() havePhotos;
  final List<String> Function() missingPhotos;
  final Future<List<int>?> Function(String name) readPhoto;
  final Future<void> Function(String name, List<int> bytes) writePhoto;
  final void Function(String msg)? log;
  HttpServer? _srv;
  int port = 0;
  SyncServer({required this.getCode, required this.onPackage, required this.havePhotos, required this.missingPhotos, required this.readPhoto, required this.writePhoto, this.log});

  bool get running => _srv != null;

  Future<void> start(int p) async {
    await stop();
    final srv = await HttpServer.bind(InternetAddress.anyIPv4, p);
    _srv = srv;
    port = srv.port;
    srv.listen((req) {
      _handle(req).catchError((Object e) {
        log?.call('خطا: $e');
        try {
          req.response.statusCode = 500;
          req.response.close();
        } catch (_) {}
      });
    });
  }

  Future<void> stop() async {
    final s = _srv;
    _srv = null;
    if (s != null) await s.close(force: true);
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    final path = req.uri.path;
    if (req.method == 'GET' && path == '/ping') {
      res.write('asia-sync');
      await res.close();
      return;
    }
    final ip = req.connectionInfo?.remoteAddress.address ?? '';
    final until = _blockedUntil[ip];
    if (until != null && DateTime.now().isBefore(until)) {
      res.statusCode = 429;
      await res.close();
      return;
    }
    final code = getCode();
    if (_keyCode != code || _key == null) {
      _keyCode = code;
      _key = _netKey(code);
    }
    final key = await _key!;
    final route = '${req.method} $path';
    List<int> plain;
    try {
      // فقط کسی که کد را دارد می‌تواند این را بسازد (خود کد روی شبکه فرستاده نمی‌شود)
      final auth = base64Decode(req.headers.value('x-auth') ?? '');
      if (utf8.decode(await unseal(key, auth, 'auth')) != route) throw Exception('route');
      plain = req.method == 'GET' ? <int>[] : await unseal(key, await _readAll(req), route);
    } catch (_) {
      final n = _fails[ip] = (_fails[ip] ?? 0) + 1;
      if (n >= 5) {
        _fails.remove(ip);
        _blockedUntil[ip] = DateTime.now().add(const Duration(minutes: 10));
      }
      res.statusCode = 403;
      await res.close();
      return;
    }
    _fails.remove(ip);
    Future<void> reply(List<int> data) async {
      res.add(await seal(key, data, 'reply $route'));
    }

    if (req.method == 'POST' && path == '/sync') {
      final body = jsonDecode(utf8.decode(plain)) as Map;
      final pkg = Map<String, dynamic>.from(body['pkg'] as Map);
      final theirs = (body['photos'] as List? ?? []).map((e) => '$e').toSet();
      final mine = await onPackage(pkg);
      final miss = missingPhotos();
      final need = theirs.where((n) => miss.contains(n) && _photoName.hasMatch(n)).toList();
      await reply(utf8.encode(jsonEncode({'pkg': mine, 'photos': havePhotos(), 'need': need})));
      await res.close();
      log?.call('همگام‌سازی انجام شد ($ip)');
      return;
    }
    if (path.startsWith('/photo/')) {
      final name = path.substring(7);
      if (!_photoName.hasMatch(name) || name.startsWith('.')) {
        res.statusCode = 400;
      } else if (req.method == 'GET') {
        final b = await readPhoto(name);
        if (b == null) {
          res.statusCode = 404;
        } else {
          await reply(b);
        }
      } else if (req.method == 'PUT') {
        await writePhoto(name, plain);
      }
      await res.close();
      return;
    }
    res.statusCode = 404;
    await res.close();
  }
}

class NetResult {
  final String summary;
  final int photosIn, photosOut;
  NetResult(this.summary, this.photosIn, this.photosOut);
}

class SyncClient {
  static Future<NetResult> run({
    required String hostPort,
    required String code,
    required Map<String, dynamic> pkg,
    required List<String> myPhotos,
    required Future<String> Function(Map<String, dynamic> remote) apply,
    required List<String> Function() missingPhotos,
    required Future<List<int>?> Function(String name) readPhoto,
    required Future<void> Function(String name, List<int> bytes) writePhoto,
  }) async {
    var host = hostPort.trim();
    var port = 8765;
    final i = host.lastIndexOf(':');
    if (i > 0) {
      port = int.tryParse(host.substring(i + 1)) ?? 8765;
      host = host.substring(0, i);
    }
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final key = await _netKey(code);
      Future<({int status, List<int> data})> send(String method, String path, [List<int>? body]) async {
        final route = '$method $path';
        final rq = await c.openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));
        rq.headers.set('x-auth', base64Encode(await seal(key, utf8.encode(route), 'auth')));
        if (body != null) rq.add(await seal(key, body, route));
        final rs = await rq.close().timeout(const Duration(seconds: 90));
        final raw = await _readAll(rs);
        final ok = rs.statusCode == 200 && raw.isNotEmpty;
        return (status: rs.statusCode, data: ok ? await unseal(key, raw, 'reply $route') : <int>[]);
      }

      final r = await send('POST', '/sync', utf8.encode(jsonEncode({'pkg': pkg, 'photos': myPhotos})));
      if (r.status == 403) throw Exception('کد اشتباه است');
      if (r.status == 429) throw Exception('به خاطر تلاش زیاد، ۱۰ دقیقه بعد امتحان کنید');
      if (r.status != 200) throw Exception('پاسخ نامعتبر از دستگاه مقابل (${r.status})');
      final m = jsonDecode(utf8.decode(r.data)) as Map;
      final summary = await apply(Map<String, dynamic>.from(m['pkg'] as Map));
      final have = (m['photos'] as List? ?? []).map((e) => '$e').toSet();
      var pin = 0, pout = 0;
      for (final n in missingPhotos()) {
        if (!have.contains(n) || !_photoName.hasMatch(n)) continue;
        try {
          final g = await send('GET', '/photo/$n');
          if (g.status == 200) {
            await writePhoto(n, g.data);
            pin++;
          }
        } catch (_) {}
      }
      for (final n in (m['need'] as List? ?? []).map((e) => '$e')) {
        if (!_photoName.hasMatch(n)) continue;
        final b = await readPhoto(n);
        if (b == null) continue;
        try {
          if ((await send('PUT', '/photo/$n', b)).status == 200) pout++;
        } catch (_) {}
      }
      return NetResult(summary, pin, pout);
    } on SocketException {
      throw Exception('اتصال برقرار نشد. آدرس را بررسی کنید، هر دو دستگاه روی یک وای‌فای باشند و برنامه‌ی ویندوز باز باشد.');
    } on TimeoutException {
      throw Exception('زمان اتصال تمام شد');
    } finally {
      c.close(force: true);
    }
  }
}
