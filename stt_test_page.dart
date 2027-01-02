// صفحه‌ی آزمایشی: سنجیدن دقت تشخیص گفتار آفلاین روی اسم کالاهای مغازه.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'logic.dart';
import 'match.dart';
import 'stt_engine.dart';

class SttTestPage extends StatefulWidget {
  const SttTestPage({super.key, this.pick = false});
  /// وقتی از میکروفون دستیار باز شود، متن را برمی‌گرداند.
  final bool pick;
  @override
  State<SttTestPage> createState() => _SttTestState();
}

class _SttTestState extends State<SttTestPage> {
  final rec = AudioRecorder();
  final results = <String>[];
  final bytes = BytesBuilder();
  StreamSubscription<Uint8List>? sub;
  bool recording = false, busy = false;

  @override
  void dispose() {
    sub?.cancel();
    rec.dispose();
    super.dispose();
  }

  /// مدل فشرده داخل برنامه است؛ بار اول باز و ذخیره می‌شود.
  Future<String> _unpack(String name) async {
    final dir = await getApplicationSupportDirectory();
    final out = File('${dir.path}/$name');
    if (!await out.exists()) {
      final gz = await rootBundle.load('assets/stt/$name.bin');
      final tmp = File('${out.path}.tmp');
      await tmp.writeAsBytes(gzip.decode(gz.buffer.asUint8List(gz.offsetInBytes, gz.lengthInBytes)), flush: true);
      await tmp.rename(out.path);
    }
    return out.path;
  }

  Future<void> toggle() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (!recording) {
        if (!await rec.hasPermission()) throw 'اجازه‌ی میکروفون داده نشده';
        bytes.clear();
        final s = await rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
        sub = s.listen(bytes.add);
        recording = true;
      } else {
        final done = sub?.asFuture<void>();
        await rec.stop();
        await done?.timeout(const Duration(seconds: 2), onTimeout: () {});
        await sub?.cancel();
        recording = false;
        final pcm = bytes.takeBytes();
        final model = await _unpack('fa.tzf'), vad = await _unpack('silero_vad.onnx');
        final watch = Stopwatch()..start();
        final text = await _run(model, vad, pcm);
        if (widget.pick && text.isNotEmpty && mounted) {
          Navigator.pop(context, text);
          return;
        }
        final near = matchNames(text, [for (final p in items) p.name]);
        final found = near.isEmpty ? 'کالایی پیدا نشد' : [for (var i = 0; i < near.length; i++) '${i + 1}) ${near[i]}'].join('\n');
        results.insert(0, '${text.isEmpty ? '(چیزی تشخیص داده نشد)' : text}\n${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} ثانیه\n—— کالاهای نزدیک ——\n$found');
      }
    } catch (e) {
      recording = false;
      results.insert(0, 'خطا: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  // جدا از State تا چیزی غیرقابل‌ارسال به Isolate نرود.
  static Future<String> _run(String model, String vad, Uint8List pcm) => Isolate.run(() => transcribe('libtinyasr.so', model, vad, pcm));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.pick ? 'بگویید' : 'آزمایش صدا به متن'), actions: [
          IconButton(tooltip: 'کپی همه', icon: const Icon(Icons.copy), onPressed: () => Clipboard.setData(ClipboardData(text: results.join('\n\n')))),
        ]),
        body: SafeArea(
          child: Column(children: [
            const Padding(padding: EdgeInsets.all(12), child: Text('دکمه را بزنید، یک جمله بگویید و دوباره بزنید. صدا از گوشی بیرون نمی‌رود.')),
            Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [for (final r in results) Card(child: Padding(padding: const EdgeInsets.all(10), child: SelectableText(r)))])),
            if (busy) const LinearProgressIndicator(),
            Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(onPressed: busy ? null : toggle, icon: Icon(recording ? Icons.stop : Icons.mic), label: Text(recording ? 'تمام شد' : 'شروع ضبط'))),
          ]),
        ),
      );
}
