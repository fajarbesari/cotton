import 'package:cotton/core/static/text_themize.dart';
import 'package:material_ui/material_ui.dart';

class CircularProgress extends StatelessWidget {
  const CircularProgress({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 24,
      child: CircularProgressIndicator(color: context.primary),
    );
  }
}
