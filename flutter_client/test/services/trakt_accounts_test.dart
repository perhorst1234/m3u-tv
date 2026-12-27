import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:m3u_tv/services/secure_storage.dart';
import 'package:m3u_tv/services/trakt_service.dart';

void main() {
  Future<void> seed(SecureStorage storage, String name) async {
    await storage.write('trakt_access_token', 'access-$name');
    await storage.write('trakt_refresh_token', 'refresh-$name');
    await storage.write('trakt_account_name', name);
    await storage.write(
      'trakt_token_expiry',
      '${DateTime.now().millisecondsSinceEpoch ~/ 1000 + 86400}',
    );
  }

  test(
    'Dutch shows use the current account and exclude foreign dubs',
    () async {
      final storage = InMemorySecureStorage();
      await seed(AccountSecureStorage(storage, 'account-b'), 'second');
      final service = TraktService(storage: storage);
      addTearDown(service.dispose);
      await service.selectAccount('account-b');
      final matches = await http.runWithClient(
        () => service.recommendations(dutchOnly: true),
        () => MockClient((request) async {
          expect(request.url.path, '/recommendations/shows');
          expect(request.url.queryParameters['languages'], 'nl');
          expect(request.url.queryParameters['extended'], 'full');
          expect(request.headers['authorization'], 'Bearer access-second');
          return http.Response(
            '[{"language":"en","ids":{"tmdb":12}},'
            '{"language":"nl","ids":{"tmdb":34}},{"ids":{"tmdb":56}}]',
            200,
          );
        }),
      );
      expect(matches, {
        'shows': [34],
      });
    },
  );

  test(
    'legacy Trakt belongs only to the previously active M3U account',
    () async {
      final storage = InMemorySecureStorage();
      await seed(storage, 'first');
      final service = TraktService(storage: storage);
      addTearDown(service.dispose);
      await service.selectAccount('account-a', migrateLegacy: true);
      expect(service.accountName, 'first');
      expect(service.isConnected, isTrue);
      expect(await storage.read('trakt_access_token'), isNull);

      await service.selectAccount('account-b', migrateLegacy: true);
      expect(service.isConnected, isFalse);
      expect(service.accountName, isNull);
      await seed(AccountSecureStorage(storage, 'account-b'), 'second');
      await service.selectAccount('account-a');
      expect(service.accountName, 'first');
      await service.selectAccount('account-b');
      expect(service.accountName, 'second');
    },
  );

  test(
    'restart restores only the selected account and disconnect leaves others intact',
    () async {
      final storage = InMemorySecureStorage();
      await seed(AccountSecureStorage(storage, 'account-a'), 'first');
      await seed(AccountSecureStorage(storage, 'account-b'), 'second');
      final service = TraktService(storage: storage);
      addTearDown(service.dispose);
      await service.selectAccount('account-b');
      expect(service.accountName, 'second');
      await service.disconnect();
      await service.selectAccount('account-a');
      expect(service.accountName, 'first');

      final restarted = TraktService(storage: storage);
      addTearDown(restarted.dispose);
      await restarted.selectAccount('account-a');
      expect(restarted.accountName, 'first');
      await restarted.selectAccount('account-b');
      expect(restarted.isConnected, isFalse);
    },
  );

  test('rapid switches discard stale account restoration', () async {
    final storage = InMemorySecureStorage();
    await seed(AccountSecureStorage(storage, 'account-a'), 'first');
    await seed(AccountSecureStorage(storage, 'account-b'), 'second');
    final service = TraktService(storage: storage);
    addTearDown(service.dispose);
    final first = service.selectAccount('account-a');
    final second = service.selectAccount('account-b');
    await Future.wait([first, second]);
    expect(service.accountName, 'second');
    expect(service.isConnected, isTrue);
    await service.selectAccount(null);
    expect(service.isConnected, isFalse);
    expect(service.accountName, isNull);
  });
}
