import 'package:cotton/core/providers/cotton_api_client_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/features/profile/domain/synced_settings.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final cottonSyncServiceProvider = Provider<CottonSyncService>((ref) {
  final service = CottonSyncService(
    ref.watch(cottonApiClientProvider),
    settings: [PinSetting(), NameSetting(), AvatarSetting()],
  );
  ref.onDispose(service.dispose);
  return service;
});
