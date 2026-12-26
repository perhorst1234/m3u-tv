import 'package:flutter_test/flutter_test.dart';
import 'package:m3u_tv/app/app_shell.dart';
import 'package:m3u_tv/features/settings/account_dialog.dart';
import 'package:m3u_tv/l10n/app_localizations.dart';
import 'package:m3u_tv/services/app_state_controller.dart';
import 'package:m3u_tv/services/secure_storage.dart';
import 'package:m3u_tv/services/xtream_service.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('popup signs in directly and stores credentials', (
    tester,
  ) async {
    final storage = InMemorySecureStorage();
    Future<Object?> transport(XtreamRequest request) async =>
        switch (request.action) {
          null => <String, Object?>{
            'user_info': {'auth': 1, 'status': 'Active'},
            'm3u_editor': {'version': '0.14.14'},
          },
          'get_client_config' => <String, Object?>{},
          _ => <Object?>[],
        };
    late AppStateController state;
    await tester.runAsync(() async {
      state = AppStateController(
        secureStorage: storage,
        xtreamService: XtreamService(transport: transport),
      );
    });
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AccountDialog(
                  appState: state,
                  deviceType: DeviceType.desktop,
                ),
              ),
              child: const Text('Open account'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open account'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), 'https://editor.test');
    await tester.enterText(fields.at(1), 'first-user');
    await tester.enterText(fields.at(2), 'test-only-password');
    await tester.ensureVisible(find.text('Connect'));
    await tester.tap(find.text('Connect'));
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(AccountDialog).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(AccountDialog), findsNothing);
    expect(state.isConfigured, isTrue);
    expect(state.savedPlaylists.playlists, hasLength(1));
    expect(await storage.read('m3ue_tv_credentials'), isNotNull);
  });
}
