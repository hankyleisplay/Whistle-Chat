import 'package:flutter/foundation.dart';

@immutable
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.email,
    this.statusMessage = '',
    this.isOnline = true,
  });

  final String id;
  final String username;
  final String displayName;
  final String email;
  final String statusMessage;
  final bool isOnline;

  String get initials {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return 'W';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return String.fromCharCodes(trimmed.runes.take(2)).toUpperCase();
  }

  AppUser copyWith({
    String? username,
    String? displayName,
    String? email,
    String? statusMessage,
    bool? isOnline,
  }) {
    return AppUser(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      statusMessage: statusMessage ?? this.statusMessage,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}
