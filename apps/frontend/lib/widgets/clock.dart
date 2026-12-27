import 'dart:async';

import 'package:cotton/core/utils/extensions_date_time.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

class Clock extends HookWidget {
  const Clock({super.key, required this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final time = useState(DateTime.now().formattedTime);

    useEffect(() {
      final timer = Timer.periodic(const Duration(seconds: 1), (_) {
        time.value = DateTime.now().formattedTime;
      });
      return timer.cancel;
    }, const []);

    return Text(
      time.value,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
