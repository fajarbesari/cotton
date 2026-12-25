import 'dart:async';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/dashboard/domain/models/dashboard_model.dart';
import 'package:cotton/core/usesCase/date_and_time_use_case.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../core/locator_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dashboard_controller.g.dart';
part 'dashboard_controller.freezed.dart';

@freezed
abstract class DashboardState with _$DashboardState {
  const factory DashboardState({
    int? amount,
    int? destroyed,
    int? waiting,
    int? importance,
    EncryptBox? last,
    @Default(false) bool isLoading,
    String? error,
    @Default(false) bool hasLoaded,
  }) = _DashboardState;
}

@riverpod
class DashboardController extends _$DashboardController {
  final _dateAndTime = locator<DateAndTimeUseCase>();
  final _dashboard = locator<DashboardModel>();

  bool _loading = false;

  @override
  DashboardState build() {
    ref.listen(currentUserControllerProvider, (_, next) {
      if (next.value?.id != null) {
        unawaited(initialize());
      }
    });

    final userId = ref.read(currentUserControllerProvider).value?.id;
    if (userId != null) {
      unawaited(initialize());
    }

    return const DashboardState();
  }

  Future<void> initialize() async {
    if (_loading) return;
    final userId = ref.read(currentUserControllerProvider).value?.id;
    if (userId == null) return;

    _loading = true;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final amount = await _dashboard.total(userId);
      final waiting = await _dashboard.waiting(userId);
      final deleted = await _dashboard.deleted(userId);
      final importance = await _dashboard.importance(userId);
      final latest = await _dashboard.latest(userId);

      state = state.copyWith(
        amount: amount,
        waiting: waiting,
        destroyed: deleted,
        importance: importance,
        last: latest,
        isLoading: false,
        hasLoaded: true,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Could not load vault overview');
    } finally {
      _loading = false;
    }
  }

  String get dayTime {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    if (hour < 21) return 'Good evening';
    return 'Good night';
  }
}
