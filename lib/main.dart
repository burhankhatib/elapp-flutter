import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/l10n/app_language.dart';
import 'features/explore/audio_dock_controller.dart';
import 'features/explore/el_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-edge system bars for modern Android 15+ & iOS
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );

  final sharedPrefs = await SharedPreferences.getInstance();

  ElAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init<ElAudioHandler>(
      builder: ElAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'ai.elapp.app.channel.audio',
        androidNotificationChannelName: 'EL App Audio & Worship',
        androidNotificationChannelDescription:
            'Worship music and theological voice playback controls',
        androidNotificationIcon: 'drawable/ic_stat_elapp',
        androidShowNotificationBadge: false,
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: false,
        preloadArtwork: true,
      ),
    );
  } catch (_) {
    audioHandler = ElAudioHandler();
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPrefs),
        elAudioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const ElApp(),
    ),
  );
}
