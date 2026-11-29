// Pure Dart (dart:io only). Local-network sync transport.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

final _photoName = RegExp(r'^[A-Za-z0-9_.\-]+$');

class SyncServer {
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
    if (req.headers.value('x-code') != getCode()) {
      res.statusCode = 403;
      await res.close();
      return;
    }
    if (req.method == 'POST' && path == '/sync') {
      final body = jsonDecode(await utf8.decodeStream(req)) as Map;
      final pkg = Map<String, dynamic>.from(body['pkg'] as Map);
      final theirs = (body['photos'] as List? ?? []).map((e) => '$e').toSet();
      final mine = await onPackage(pkg);
      final miss = missingPhotos();
      final need = theirs.where((n) => miss.contains(n) && _photoName.hasMatch(n)).toList();
      res.headers.contentType = ContentType.json;
      res.add(utf8.encode(jsonEncode({'pkg': mine, 'photos': havePhotos(), 'need': need})));
      await res.close();
      log?.call('همگام‌سازی انجام شد (${req.connectionInfo?.remoteAddress.address ?? ''})');
      return;
    }
    if (path.startsWith('/photo/')) {
      final name = path.substring(7);
      if (!_photoName.hasMatch(name)) {
        res.statusCode = 400;
        await res.close();
        return;
      }
      if (req.method == 'GET') {
        final b = await readPhoto(name);
        if (b == null) {
          res.statusCode = 404;
        } else {
          res.add(b);
        }
        await res.close();
        return;
      }
      if (req.method == 'PUT') {
        final b = BytesBuilder();
        await for (final c in req) {
          b.add(c);
        }
        await writePhoto(name, b.takeBytes());
        await res.close();
        return;
      }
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
      Uri u(String p) => Uri(scheme: 'http', host: host, port: port, path: p);
      final rq = await c.postUrl(u('/sync'));
      rq.headers.set('x-code', code);
      rq.headers.contentType = ContentType.json;
      rq.add(utf8.encode(jsonEncode({'pkg': pkg, 'photos': myPhotos})));
      final rs = await rq.close().timeout(const Duration(seconds: 90));
      if (rs.statusCode == 403) {
        await rs.drain<void>();
        throw Exception('کد اشتباه است');
      }
      final text = await utf8.decodeStream(rs);
      if (rs.statusCode != 200) throw Exception('پاسخ نامعتبر از دستگاه مقابل (${rs.statusCode})');
      final m = jsonDecode(text) as Map;
      final summary = await apply(Map<String, dynamic>.from(m['pkg'] as Map));
      final have = (m['photos'] as List? ?? []).map((e) => '$e').toSet();
      var pin = 0, pout = 0;
      for (final n in missingPhotos()) {
        if (!have.contains(n) || !_photoName.hasMatch(n)) continue;
        try {
          final gr = await c.getUrl(u('/photo/$n'));
          gr.headers.set('x-code', code);
          final g = await gr.close();
          if (g.statusCode == 200) {
            final b = BytesBuilder();
            await for (final ch in g) {
              b.add(ch);
            }
            await writePhoto(n, b.takeBytes());
            pin++;
          } else {
            await g.drain<void>();
          }
        } catch (_) {}
      }
      for (final n in (m['need'] as List? ?? []).map((e) => '$e')) {
        final b = await readPhoto(n);
        if (b == null || !_photoName.hasMatch(n)) continue;
        try {
          final p = await c.putUrl(u('/photo/$n'));
          p.headers.set('x-code', code);
          p.add(b);
          await (await p.close()).drain<void>();
          pout++;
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
