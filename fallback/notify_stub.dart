import 'package:flutter/material.dart';

Future<void> notifyInit() async {}

Future<void> notifyRefresh() async {}

class NotifyPage extends StatelessWidget {
  const NotifyPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('اعلان‌ها')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('اعلان‌ها در این نسخه موجود نیست.', textAlign: TextAlign.center),
          ),
        ),
      );
}
