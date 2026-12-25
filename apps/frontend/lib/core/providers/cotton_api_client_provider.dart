import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Backend API client (ciphertext-only). Local-first remains the source of truth;
/// this client is the sync/auth transport when backend integration is enabled.
final cottonApiClientProvider = Provider<CottonApiClient>((ref) {
  final client = CottonApiClient();
  ref.onDispose(client.dispose);
  return client;
});
