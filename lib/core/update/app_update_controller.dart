import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/auth/auth_controller.dart';
import '../config/app_config.dart';

/// Pure semantic version + build-number comparator matching `/api/mobile/version`.
class AppUpdateEvaluator {
  const AppUpdateEvaluator._();

  static (int, int, int) parseSemver(String raw) {
    final clean = raw.trim().split('+').first.split('-').first;
    final parts =
        clean.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
    return (
      parts.isNotEmpty ? parts[0] : 0,
      parts.length > 1 ? parts[1] : 0,
      parts.length > 2 ? parts[2] : 0,
    );
  }

  /// Returns `-1` if `(versionA, buildA) < (versionB, buildB)`, `0` if equal, `1` if greater.
  static int compareRelease({
    required String versionA,
    required int buildA,
    required String versionB,
    required int buildB,
  }) {
    final a = parseSemver(versionA);
    final b = parseSemver(versionB);

    if (a.$1 != b.$1) return a.$1 < b.$1 ? -1 : 1;
    if (a.$2 != b.$2) return a.$2 < b.$2 ? -1 : 1;
    if (a.$3 != b.$3) return a.$3 < b.$3 ? -1 : 1;

    if (buildA > 0 && buildB > 0 && buildA != buildB) {
      return buildA < buildB ? -1 : 1;
    }
    return 0;
  }
}

@immutable
class AppUpdateState {
  const AppUpdateState({
    this.isChecking = false,
    this.isManualChecking = false,
    this.hasCheckedOnce = false,
    this.updateAvailable = false,
    this.forceUpdate = false,
    this.latestVersion,
    this.latestBuildNumber,
    this.releaseNotesEn,
    this.releaseNotesAr,
    this.recommendedUrl,
    this.hasPlayNativeUpdate = false,
    this.playImmediateAllowed = false,
    this.playFlexibleAllowed = false,
    this.flexibleInstallStatus = InstallStatus.unknown,
    this.dismissedForSession = false,
  });

  final bool isChecking;
  final bool isManualChecking;
  final bool hasCheckedOnce;
  final bool updateAvailable;
  final bool forceUpdate;
  final String? latestVersion;
  final int? latestBuildNumber;
  final String? releaseNotesEn;
  final String? releaseNotesAr;
  final String? recommendedUrl;

  final bool hasPlayNativeUpdate;
  final bool playImmediateAllowed;
  final bool playFlexibleAllowed;
  final InstallStatus flexibleInstallStatus;
  final bool dismissedForSession;

  bool get isDownloadingFlexible =>
      flexibleInstallStatus == InstallStatus.pending ||
      flexibleInstallStatus == InstallStatus.downloading ||
      flexibleInstallStatus == InstallStatus.installing;

  bool get isFlexibleReadyToInstall =>
      flexibleInstallStatus == InstallStatus.downloaded;

  bool get shouldShowBanner =>
      !forceUpdate &&
      (isFlexibleReadyToInstall ||
          isDownloadingFlexible ||
          (updateAvailable && !dismissedForSession));

  String? releaseNotes(bool isAr) {
    final primary = isAr ? releaseNotesAr : releaseNotesEn;
    final secondary = isAr ? releaseNotesEn : releaseNotesAr;
    if (primary != null && primary.trim().isNotEmpty) return primary.trim();
    if (secondary != null && secondary.trim().isNotEmpty) {
      return secondary.trim();
    }
    return null;
  }

  AppUpdateState copyWith({
    bool? isChecking,
    bool? isManualChecking,
    bool? hasCheckedOnce,
    bool? updateAvailable,
    bool? forceUpdate,
    String? latestVersion,
    int? latestBuildNumber,
    String? releaseNotesEn,
    String? releaseNotesAr,
    String? recommendedUrl,
    bool? hasPlayNativeUpdate,
    bool? playImmediateAllowed,
    bool? playFlexibleAllowed,
    InstallStatus? flexibleInstallStatus,
    bool? dismissedForSession,
  }) {
    return AppUpdateState(
      isChecking: isChecking ?? this.isChecking,
      isManualChecking: isManualChecking ?? this.isManualChecking,
      hasCheckedOnce: hasCheckedOnce ?? this.hasCheckedOnce,
      updateAvailable: updateAvailable ?? this.updateAvailable,
      forceUpdate: forceUpdate ?? this.forceUpdate,
      latestVersion: latestVersion ?? this.latestVersion,
      latestBuildNumber: latestBuildNumber ?? this.latestBuildNumber,
      releaseNotesEn: releaseNotesEn ?? this.releaseNotesEn,
      releaseNotesAr: releaseNotesAr ?? this.releaseNotesAr,
      recommendedUrl: recommendedUrl ?? this.recommendedUrl,
      hasPlayNativeUpdate: hasPlayNativeUpdate ?? this.hasPlayNativeUpdate,
      playImmediateAllowed: playImmediateAllowed ?? this.playImmediateAllowed,
      playFlexibleAllowed: playFlexibleAllowed ?? this.playFlexibleAllowed,
      flexibleInstallStatus:
          flexibleInstallStatus ?? this.flexibleInstallStatus,
      dismissedForSession: dismissedForSession ?? this.dismissedForSession,
    );
  }
}

/// Store-compliant In-App Update controller combining:
/// 1. Official Android Google Play In-App Updates (`InAppUpdate` Flexible & Immediate flows)
/// 2. Remote `/api/mobile/version` checks for iOS App Store, release notes, force-upgrade gates,
///    and 1-tap APK beta test links when sideloaded outside Google Play.
class AppUpdateController extends Notifier<AppUpdateState> {
  StreamSubscription<InstallStatus>? _installSub;

  @override
  AppUpdateState build() {
    ref.onDispose(() {
      _installSub?.cancel();
    });
    return const AppUpdateState();
  }

  String get _platformName {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.android => 'android',
      _ => 'android',
    };
  }

  void _ensureInstallListener() {
    if (_installSub != null ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      _installSub = InAppUpdate.installUpdateListener.listen(
        (status) {
          state = state.copyWith(flexibleInstallStatus: status);
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  /// Checks both `/api/mobile/version` and (on Android) Google Play's `AppUpdateManager`.
  /// Returns `true` if an update is available.
  Future<bool> checkForUpdates({
    bool userInitiated = false,
    bool checkPlayStoreChannel = true,
    String currentVersion = AppConfig.appVersion,
    int currentBuildNumber = AppConfig.appBuildNumber,
  }) async {
    if (state.isChecking) return state.updateAvailable;

    final apiClient = ref.read(elAppApiClientProvider);

    state = state.copyWith(
      isChecking: true,
      isManualChecking: userInitiated,
      dismissedForSession: userInitiated ? false : state.dismissedForSession,
    );

    var remoteUpdateAvailable = false;
    var remoteForceUpdate = false;
    String? latestVer;
    int? latestBuild;
    String? notesEn;
    String? notesAr;
    String? targetUrl;

    // 1. Remote `/api/mobile/version` check
    try {
      final res = await apiClient.fetchMobileVersionInfo(
        platform: _platformName,
        version: currentVersion,
        buildNumber: currentBuildNumber,
      );

      final platformKey = _platformName == 'ios' ? 'ios' : 'android';
      final platformBlock = res[platformKey] is Map
          ? Map<String, dynamic>.from(res[platformKey] as Map)
          : const <String, dynamic>{};

      latestVer = (platformBlock['latestVersion'] as String?) ??
          (res['latestVersion'] as String?);
      latestBuild = (platformBlock['latestBuildNumber'] as num?)?.toInt() ??
          (res['latestBuildNumber'] as num?)?.toInt() ??
          0;

      final minVer = (platformBlock['minRequiredVersion'] as String?) ??
          (res['minRequiredVersion'] as String?);
      final minBuild =
          (platformBlock['minRequiredBuildNumber'] as num?)?.toInt() ??
              (res['minRequiredBuildNumber'] as num?)?.toInt() ??
              0;

      if (latestVer != null && latestVer.trim().isNotEmpty) {
        remoteUpdateAvailable = AppUpdateEvaluator.compareRelease(
              versionA: currentVersion,
              buildA: currentBuildNumber,
              versionB: latestVer,
              buildB: latestBuild,
            ) <
            0;
      }

      if (minVer != null && minVer.trim().isNotEmpty) {
        remoteForceUpdate = AppUpdateEvaluator.compareRelease(
              versionA: currentVersion,
              buildA: currentBuildNumber,
              versionB: minVer,
              buildB: minBuild,
            ) <
            0;
      }

      if (res['releaseNotes'] is Map) {
        final notes = Map<String, dynamic>.from(res['releaseNotes'] as Map);
        notesEn = notes['en'] as String?;
        notesAr = notes['ar'] as String?;
      }

      if (res['evaluation'] is Map) {
        final eval = Map<String, dynamic>.from(res['evaluation'] as Map);
        targetUrl = eval['recommendedUrl'] as String?;
      }
      targetUrl ??= (_platformName == 'ios')
          ? (platformBlock['appStoreUrl'] as String?)
          : ((platformBlock['directDownloadUrl'] as String?) ??
              (platformBlock['playStoreUrl'] as String?));
    } catch (_) {
      // Non-fatal if offline
    }

    // 2. Official Android Google Play In-App Updates check (no-op when sideloaded or on iOS)
    var hasPlayUpdate = false;
    var immediateAllowed = false;
    var flexibleAllowed = false;
    var installStatus = state.flexibleInstallStatus;

    if (checkPlayStoreChannel &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        final info = await InAppUpdate.checkForUpdate()
            .timeout(const Duration(seconds: 3));
        installStatus = info.installStatus;
        if (info.updateAvailability == UpdateAvailability.updateAvailable ||
            info.updateAvailability ==
                UpdateAvailability.developerTriggeredUpdateInProgress) {
          hasPlayUpdate = true;
          immediateAllowed = info.immediateUpdateAllowed;
          flexibleAllowed = info.flexibleUpdateAllowed;
          if (info.updatePriority >= 4 && immediateAllowed) {
            remoteForceUpdate = true;
          }
        }
      } catch (_) {
        // Expected when testing a sideloaded APK not installed through Google Play
      }
    }

    final anyUpdate = remoteUpdateAvailable ||
        remoteForceUpdate ||
        hasPlayUpdate ||
        installStatus == InstallStatus.downloaded;

    state = state.copyWith(
      isChecking: false,
      isManualChecking: false,
      hasCheckedOnce: true,
      updateAvailable: anyUpdate,
      forceUpdate: remoteForceUpdate,
      latestVersion: latestVer ?? state.latestVersion,
      latestBuildNumber: latestBuild ?? state.latestBuildNumber,
      releaseNotesEn: notesEn ?? state.releaseNotesEn,
      releaseNotesAr: notesAr ?? state.releaseNotesAr,
      recommendedUrl: targetUrl ?? state.recommendedUrl,
      hasPlayNativeUpdate: hasPlayUpdate,
      playImmediateAllowed: immediateAllowed,
      playFlexibleAllowed: flexibleAllowed,
      flexibleInstallStatus: installStatus,
    );

    if (remoteForceUpdate && hasPlayUpdate && immediateAllowed) {
      unawaited(_runPlayImmediateUpdate());
    }

    return anyUpdate;
  }

  Future<void> _runPlayImmediateUpdate() async {
    try {
      await InAppUpdate.performImmediateUpdate();
    } catch (_) {}
  }

  /// Starts or completes the update:
  /// - Completes already-downloaded Play flexible update (`completeFlexibleUpdate`)
  /// - Runs Play immediate update (if `forceUpdate`) or background flexible update (if Play-installed)
  /// - Falls back to opening the configured Store / direct beta APK link
  Future<void> triggerUpdate() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      if (state.isFlexibleReadyToInstall) {
        try {
          await InAppUpdate.completeFlexibleUpdate();
          return;
        } catch (_) {}
      }

      if (state.hasPlayNativeUpdate) {
        if (state.forceUpdate && state.playImmediateAllowed) {
          try {
            final res = await InAppUpdate.performImmediateUpdate();
            if (res == AppUpdateResult.success) return;
          } catch (_) {}
        }

        if (state.playFlexibleAllowed) {
          _ensureInstallListener();
          try {
            state = state.copyWith(
              flexibleInstallStatus: InstallStatus.downloading,
            );
            final res = await InAppUpdate.startFlexibleUpdate();
            if (res == AppUpdateResult.success) {
              state = state.copyWith(
                flexibleInstallStatus: InstallStatus.downloaded,
              );
              return;
            } else {
              state = state.copyWith(
                flexibleInstallStatus: InstallStatus.canceled,
              );
              return;
            }
          } catch (_) {
            state = state.copyWith(flexibleInstallStatus: InstallStatus.failed);
          }
        }
      }
    }

    final urlStr = (state.recommendedUrl ?? '').trim();
    final fallbackUrl = urlStr.isNotEmpty
        ? urlStr
        : (_platformName == 'ios'
            ? 'https://elapp.ai'
            : 'https://play.google.com/store/apps/details?id=ai.elapp.app');
    final uri = Uri.tryParse(fallbackUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void dismissBanner() {
    if (state.forceUpdate) return;
    state = state.copyWith(dismissedForSession: true);
  }
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);
