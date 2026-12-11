// v1.9.1: voice search / voice add-to-invoice (Android). Uses the phone's own speech recognizer.
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'main.dart';
import 'voice.dart';

/// Shows a small "listening" dialog and returns the recognized sentence (null if cancelled or failed).
Future<String?> listenOnce(BuildContext c) => showDialog<String>(context: c, barrierDismissible: false, builder: (_) => const _ListenDialog());

class _ListenDialog extends StatefulWidget {
  const _ListenDialog();
  @override
  State<_ListenDialog> createState() => _ListenState();
}

class _ListenState extends State<_ListenDialog> {
  final stt = SpeechToText();
  String text = '', msg = 'در حال آماده‌سازی…';
  bool done = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      final ok = await stt.initialize(
        onError: (e) {
          if (!done && mounted) setState(() => msg = 'صدا شنیده نشد؛ دوباره امتحان کنید');
        },
      );
      if (!ok) {
        if (mounted) setState(() => msg = 'تشخیص گفتار روی این گوشی فعال نیست یا اجازه‌ی میکروفون داده نشده');
        return;
      }
      String? loc;
      for (final l in await stt.locales()) {
        if (l.localeId.toLowerCase().startsWith('fa')) {
          loc = l.localeId;
          break;
        }
      }
      if (mounted) setState(() => msg = 'بگویید: «دو تا کابل شارژ»');
      await stt.listen(
        localeId: loc,
        listenFor: const Duration(seconds: 12),
        pauseFor: const Duration(seconds: 3),
        onResult: (SpeechRecognitionResult r) {
          if (!mounted) return;
          setState(() => text = r.recognizedWords);
          if (r.finalResult && !done) {
            done = true;
            Navigator.pop(context, r.recognizedWords.trim().isEmpty ? null : r.recognizedWords);
          }
        },
      );
    } catch (e, s) {
      logErr(e, s);
      if (mounted) setState(() => msg = 'خطا در تشخیص گفتار');
    }
  }

  @override
  void dispose() {
    stt.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Row(children: [Icon(Icons.mic, color: Colors.red), SizedBox(width: 8), Text('در حال شنیدن')]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(msg),
          if (text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, text.trim().isEmpty ? null : text), child: Text(text.trim().isEmpty ? 'بستن' : 'تأیید')),
        ],
      );
}

/// «دو تا کابل شارژ» → پیدا کردن کالا و افزودن به فاکتور با [addQty].
Future<void> voiceSale(BuildContext c, void Function(Product p, int qty) addQty) async {
  final t = await listenOnce(c);
  if (t == null || !c.mounted) return;
  final v = parseVoice(t);
  final found = matchProducts(v.name, items);
  if (found.isEmpty) {
    snack(c, 'کالایی با این نام پیدا نشد: «${v.name}»');
    return;
  }
  Product? p = found.length == 1 || hn(found.first.name) == hn(v.name) ? found.first : null;
  p ??= await showModalBottomSheet<Product>(
    context: c,
    builder: (_) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(padding: const EdgeInsets.all(12), child: Text('«${v.name}» — کدام کالا؟ (${fa('${v.qty}')} عدد)')),
        for (final x in found) ListTile(title: Text(x.name), subtitle: Text('موجودی ${fa('${x.qty}')}'), trailing: Text(money(x.sell)), onTap: () => Navigator.pop(c, x)),
      ]),
    ),
  );
  if (p == null || !c.mounted) return;
  addQty(p, v.qty);
}
