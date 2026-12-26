import 'dart:async';

import 'package:m3u_tv/app/app_shell.dart' show DeviceType;
import 'package:m3u_tv/features/settings/sections/connection_section.dart';
import 'package:m3u_tv/features/settings/sections/trakt_card.dart';
import 'package:m3u_tv/services/app_state_controller.dart';
import 'package:m3u_tv/services/domain_models.dart';
import 'package:m3u_tv/services/saved_playlists_service.dart';
import 'package:material_ui/material_ui.dart';

/// Direct account access from every browsing screen, including first launch.
class AccountDialog extends StatefulWidget {
  const AccountDialog({
    super.key,
    required this.appState,
    required this.deviceType,
  });

  final AppStateController appState;
  final DeviceType deviceType;

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  bool _adding = false;
  bool _busy = false;
  String? _error;

  Future<void> _connect(UserCredentials credentials) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final error = await widget.appState.switchToPlaylist(credentials);
      if (!mounted) return;
      if (error == null) {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.appState,
    builder: (context, _) {
      final state = widget.appState;
      final size = MediaQuery.sizeOf(context);
      final loginForm = _adding || !state.isConfigured;
      return PopScope(
        canPop: !_busy,
        child: Dialog(
          child: SizedBox(
            width: 560,
            height: (size.height - 80).clamp(240.0, 680.0),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text('Account', style: TextStyle(fontSize: 24)),
                      ),
                      IconButton(
                        tooltip: 'Sluiten',
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (_busy) const LinearProgressIndicator(),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _busy,
                    child: loginForm
                        ? ConnectionFormBody(
                            onConnect: _connect,
                            preferManualSignIn: true,
                            compact: true,
                            initialValues: UserCredentials(
                              server:
                                  state.authNotifier.credentials?.server ??
                                  const String.fromEnvironment(
                                    'M3U_TV_DEFAULT_SERVER',
                                  ),
                              username: '',
                              password: '',
                            ),
                            error: _error,
                            devicePairingService: state.devicePairingService,
                            deviceType: widget.deviceType,
                            savedPlaylists: _adding
                                ? const <SavedPlaylist>[]
                                : state.savedPlaylists.recentFirst,
                            onPaired: state.savedPlaylists.adoptPaired,
                          )
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final account
                                    in state.savedPlaylists.recentFirst)
                                  ListTile(
                                    leading: const Icon(
                                      Icons.account_circle_outlined,
                                    ),
                                    title: Text(
                                      playlistDisplayName(
                                        account,
                                        state.savedPlaylists.playlists,
                                      ),
                                    ),
                                    trailing:
                                        state.savedPlaylists
                                                .find(
                                                  state
                                                      .authNotifier
                                                      .credentials,
                                                )
                                                ?.id ==
                                            account.id
                                        ? const Icon(Icons.check)
                                        : null,
                                    onTap: () => unawaited(
                                      _connect(account.credentials),
                                    ),
                                  ),
                                TextButton.icon(
                                  onPressed: () =>
                                      setState(() => _adding = true),
                                  icon: const Icon(Icons.person_add_outlined),
                                  label: const Text('Account toevoegen'),
                                ),
                                if (state.viewers.length > 1) ...[
                                  const Divider(),
                                  const Text('Kijkprofiel'),
                                  for (final viewer in state.viewers)
                                    ListTile(
                                      title: Text(viewer.name),
                                      trailing:
                                          state.activeViewer?.ulid ==
                                              viewer.ulid
                                          ? const Icon(Icons.check)
                                          : null,
                                      onTap: () async {
                                        await state.switchViewer(viewer);
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                                    ),
                                ],
                                const Divider(height: 32),
                                TraktCard(
                                  traktService: state.traktService,
                                  serverAccount: state.authNotifier.authResponse
                                      ?.serverWatchHistory('trakt'),
                                ),
                                if (_error != null)
                                  Text(
                                    _error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                ),
                if (_adding && state.isConfigured)
                  TextButton(
                    onPressed: () => setState(() => _adding = false),
                    child: const Text('Terug'),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
