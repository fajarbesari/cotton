import 'package:crypnote/features/crypnote/domain/models/nearest_encryptbox_model.dart';
import 'package:crypnote/features/crypnote/providers/current_nearest_encryptbox_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'nearest_encryptbox_notifier.g.dart';

@riverpod
class NearestEncryptBoxNotifier extends _$NearestEncryptBoxNotifier {
  @override
  Stream<NearestFlow> build() async* {
    final current = ref.watch(currentNearestEncryptBoxControllerProvider);
    final encryptBox = current.encryptBox;

    // Emit immediately, then re-evaluate periodically so waiting->elapsed->destroy transitions happen.
    while (true) {
      yield NearestFlow.fromScheduleAt(encryptBox?.scheduleAt);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}
