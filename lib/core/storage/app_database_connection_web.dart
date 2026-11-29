import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';

ChatCacheStore createPlatformChatCacheStore() {
  return MemoryChatCacheStore();
}
