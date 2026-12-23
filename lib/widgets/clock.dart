import 'package:crypnote/core/providers/clock_stream_provider.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class Clock extends ConsumerWidget {
  const Clock({super.key, required this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Debug: isolate setState-during-build source.
    return Text('--:--:--', style: style);
  }
}
