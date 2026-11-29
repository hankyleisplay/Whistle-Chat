import 'package:drift_flutter/drift_flutter.dart';
import 'package:whistle_chat/core/storage/app_database.dart';
import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';

ChatCacheStore createPlatformChatCacheStore() {
  final db = AppDatabase(driftDatabase(name: 'whistle_chat_cache'));
  return DriftChatCacheStore(db);
}
