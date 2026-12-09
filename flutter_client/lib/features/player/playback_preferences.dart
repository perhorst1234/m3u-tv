import 'package:m3u_tv/navigation/app_router.dart';
import 'package:m3u_tv/playback/player_adapter.dart';

const preferEnglishAudio = bool.fromEnvironment('M3U_TV_PREFER_ENGLISH_AUDIO');
const autoSkipIntro = bool.fromEnvironment('M3U_TV_AUTO_SKIP_INTRO');

const preferredAudioLanguageKey = 'preferred_audio_language';
final _dutchSeries = RegExp(
  r'\((?:NL|Netherlands)\)\s*$',
  caseSensitive: false,
);
final _alternateAudio = RegExp(
  r'\b(commentary|commentaar|audio description|audiodescriptie)\b',
  caseSensitive: false,
);

String? preferredAudioLanguageFor(PlayerArgs args) {
  if (args.type != 'vod' && args.type != 'series') return null;
  final language = _languageCode(args.metadata['original_language']);
  final seriesName = args.metadata['series_name'];
  final title = seriesName is String ? seriesName : args.title;
  // The provider's country suffix is more specific than the catalog category:
  // Dutch streaming-service categories include English originals and dubs.
  final dutch =
      args.type == 'series' &&
      (language == 'nld' || (language == null && _dutchSeries.hasMatch(title)));
  return dutch ? 'nld' : 'eng';
}

PlaybackTrack? preferredAudioTrack(
  List<PlaybackTrack> tracks,
  String language,
) {
  for (final track in tracks) {
    if (_alternateAudio.hasMatch(track.label)) continue;
    if ((_languageCode(track.language) ?? _languageCode(track.label)) ==
        language) {
      return track;
    }
  }
  return null;
}

String? _languageCode(Object? raw) {
  if (raw is! String) return null;
  return switch (raw.trim().toLowerCase().split(RegExp('[^a-z]+')).first) {
    'en' || 'eng' || 'english' => 'eng',
    'nl' || 'nld' || 'dut' || 'dutch' || 'nederlands' => 'nld',
    '' || 'und' || 'unknown' => null,
    final other => other,
  };
}
