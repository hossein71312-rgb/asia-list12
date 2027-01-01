// تبدیل گفتار به متن آفلاین با TinyASR تلگرام (Apache 2.0). فقط Dart خالص، بدون Flutter.
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

typedef _P = Pointer<Void>;

final DynamicLibrary _c = DynamicLibrary.process();
final _malloc = _c.lookupFunction<_P Function(IntPtr), _P Function(int)>('malloc');
final _free = _c.lookupFunction<Void Function(_P), void Function(_P)>('free');

Pointer<Uint8> _cstr(String s) {
  final b = utf8.encode(s);
  final p = _malloc(b.length + 1).cast<Uint8>();
  p.asTypedList(b.length + 1)
    ..setAll(0, b)
    ..[b.length] = 0;
  return p;
}

String _str(Pointer<Uint8> p) {
  var n = 0;
  while (p[n] != 0) {
    n++;
  }
  return utf8.decode(p.asTypedList(n), allowMalformed: true);
}

/// صدای خام ۱۶ کیلوهرتز، تک‌کاناله، ۱۶ بیتی را به متن فارسی تبدیل می‌کند.
String transcribe(String lib, String model, String vad, Uint8List pcm16) {
  final l = DynamicLibrary.open(lib);
  final load = l.lookupFunction<_P Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, IntPtr), _P Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, int)>('tinyasr_load_file');
  final free = l.lookupFunction<Void Function(_P), void Function(_P)>('tinyasr_free');
  final fileNew = l.lookupFunction<_P Function(_P, Pointer<Uint8>, Uint32, Pointer<Uint8>, IntPtr), _P Function(_P, Pointer<Uint8>, int, Pointer<Uint8>, int)>('tinyasr_file_new');
  final push = l.lookupFunction<Void Function(_P, Pointer<Float>, IntPtr), void Function(_P, Pointer<Float>, int)>('tinyasr_file_push');
  final finish = l.lookupFunction<Void Function(_P), void Function(_P)>('tinyasr_file_finish');
  final next = l.lookupFunction<Pointer<Uint8> Function(_P), Pointer<Uint8> Function(_P)>('tinyasr_file_next');
  final fileFree = l.lookupFunction<Void Function(_P), void Function(_P)>('tinyasr_file_free');

  final n = pcm16.lengthInBytes ~/ 2;
  if (n == 0) return '';
  final mp = _cstr(model), vp = _cstr(vad), fa = _cstr('fa');
  final err = _malloc(512).cast<Uint8>()..[0] = 0;
  final buf = _malloc(n * 4).cast<Float>();
  var m = nullptr.cast<Void>(), f = nullptr.cast<Void>();
  try {
    final data = ByteData.sublistView(pcm16);
    final floats = buf.asTypedList(n);
    for (var i = 0; i < n; i++) {
      floats[i] = data.getInt16(i * 2, Endian.little) / 32768.0;
    }
    m = load(mp, vp, err, 512);
    if (m == nullptr) throw 'مدل بارگذاری نشد: ${_str(err)}';
    f = fileNew(m, fa, 0, err, 512);
    if (f == nullptr) throw 'خطای مدل: ${_str(err)}';
    push(f, buf, n);
    finish(f);
    final words = <String>[];
    for (var r = next(f); r != nullptr; r = next(f)) {
      for (final w in jsonDecode(_str(r)) as List) {
        words.add('${(w as Map)['text']}');
      }
    }
    return words.join(' ').trim();
  } finally {
    fileFree(f);
    free(m);
    for (final p in [mp, vp, fa, err]) {
      _free(p.cast());
    }
    _free(buf.cast());
  }
}
