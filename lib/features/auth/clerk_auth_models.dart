import 'package:flutter/foundation.dart';

@immutable
class ClerkUserProfile {
  const ClerkUserProfile({
    required this.id,
    required this.email,
    this.firstName,
    this.lastName,
    this.customName,
    this.imageUrl,
  });

  final String id;
  final String email;
  final String? firstName;
  final String? lastName;
  final String? customName;
  final String? imageUrl;

  String get displayName {
    if (customName != null && customName!.trim().isNotEmpty) {
      return customName!.trim();
    }
    final combined = [firstName, lastName]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    if (combined.isNotEmpty) return combined;
    if (email.isNotEmpty) return email.split('@').first;
    return 'EL App Member';
  }

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return displayName.isNotEmpty ? displayName[0].toUpperCase() : 'E';
  }

  factory ClerkUserProfile.fromClerkJson(Map<String, dynamic> json) {
    String email = '';
    final primaryId = json['primary_email_address_id'] as String?;
    final emails = json['email_addresses'];
    if (emails is List) {
      for (final item in emails) {
        if (item is Map<String, dynamic>) {
          final addr = item['email_address'] as String? ?? '';
          if (primaryId != null && item['id'] == primaryId && addr.isNotEmpty) {
            email = addr;
            break;
          }
          if (email.isEmpty && addr.isNotEmpty) {
            email = addr;
          }
        }
      }
    }

    String? customName;
    final pubMeta = json['public_metadata'];
    if (pubMeta is Map<String, dynamic>) {
      final rawCustom = pubMeta['customName'];
      if (rawCustom is String && rawCustom.trim().isNotEmpty) {
        customName = rawCustom.trim();
      }
    }

    return ClerkUserProfile(
      id: (json['id'] as String?) ?? '',
      email: email,
      firstName: json['first_name'] as String?,
      lastName: json['last_name'] as String?,
      customName: customName,
      imageUrl: (json['image_url'] as String?) ??
          (json['profile_image_url'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'first_name': firstName,
        'last_name': lastName,
        if (customName != null) 'public_metadata': {'customName': customName},
        'image_url': imageUrl,
      };
}

enum PendingVerificationKind {
  none,
  signInSecondFactorEmailCode,
  signInFirstFactorEmailCode,
  signUpEmailCode,
}

@immutable
class AuthSessionState {
  const AuthSessionState({
    required this.isInitialized,
    required this.guestId,
    this.user,
    this.activeSessionId,
    this.isBusy = false,
    this.errorMessage,
    this.pendingVerification = PendingVerificationKind.none,
    this.pendingAttemptId,
    this.pendingEmail,
  });

  final bool isInitialized;
  final String guestId;
  final ClerkUserProfile? user;
  final String? activeSessionId;
  final bool isBusy;
  final String? errorMessage;
  final PendingVerificationKind pendingVerification;
  final String? pendingAttemptId;
  final String? pendingEmail;

  bool get isSignedIn =>
      user != null &&
      user!.id.isNotEmpty &&
      activeSessionId != null &&
      activeSessionId!.isNotEmpty;

  bool get isGuest => !isSignedIn;

  String get effectiveActorId => isSignedIn ? user!.id : guestId;

  AuthSessionState copyWith({
    bool? isInitialized,
    String? guestId,
    ClerkUserProfile? user,
    bool clearUser = false,
    String? activeSessionId,
    bool clearSessionId = false,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    PendingVerificationKind? pendingVerification,
    String? pendingAttemptId,
    bool clearPending = false,
    String? pendingEmail,
  }) {
    return AuthSessionState(
      isInitialized: isInitialized ?? this.isInitialized,
      guestId: guestId ?? this.guestId,
      user: clearUser ? null : (user ?? this.user),
      activeSessionId:
          clearSessionId ? null : (activeSessionId ?? this.activeSessionId),
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingVerification: clearPending
          ? PendingVerificationKind.none
          : (pendingVerification ?? this.pendingVerification),
      pendingAttemptId:
          clearPending ? null : (pendingAttemptId ?? this.pendingAttemptId),
      pendingEmail: clearPending ? null : (pendingEmail ?? this.pendingEmail),
    );
  }
}

class ClerkAuthException implements Exception {
  const ClerkAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}
