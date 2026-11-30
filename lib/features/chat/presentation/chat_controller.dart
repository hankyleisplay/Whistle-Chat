import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/chat/data/chat_repository.dart';
import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

enum ConversationFilter { all, unread, groups }

@immutable
class ChatState {
  const ChatState({
    this.conversations = const [],
    this.messagesByConversation = const {},
    this.membersByConversation = const {},
    this.typingUsersByConversation = const {},
    this.onlineUserIds = const {},
    this.selectedConversationId,
    this.replyingTo,
    this.searchQuery = '',
    this.filter = ConversationFilter.all,
    this.isLoading = false,
    this.isLoadingOlder = false,
    this.hasMoreHistory = true,
    this.isConnected = true,
    this.isHydratedFromCache = false,
  });

  final List<Conversation> conversations;
  final Map<String, List<ChatMessage>> messagesByConversation;
  final Map<String, List<ChatMember>> membersByConversation;
  final Map<String, List<String>> typingUsersByConversation;
  final Set<String> onlineUserIds;
  final String? selectedConversationId;
  final ChatMessage? replyingTo;
  final String searchQuery;
  final ConversationFilter filter;
  final bool isLoading;
  final bool isLoadingOlder;
  final bool hasMoreHistory;
  final bool isConnected;
  final bool isHydratedFromCache;

  Conversation? get selectedConversation {
    if (selectedConversationId == null) return null;
    for (final conversation in conversations) {
      if (conversation.id == selectedConversationId) return conversation;
    }
    return null;
  }

  List<ChatMessage> get activeMessages {
    final id = selectedConversationId;
    if (id == null) return const [];
    return messagesByConversation[id] ?? const [];
  }

  List<ChatMember> get activeMembers {
    final id = selectedConversationId;
    if (id == null) return const [];
    return membersByConversation[id] ?? const [];
  }

  List<String> get activeTypingUsers {
    final id = selectedConversationId;
    if (id == null) return const [];
    return typingUsersByConversation[id] ?? const [];
  }

  List<Conversation> get filteredConversations {
    final query = searchQuery.trim().toLowerCase();
    return conversations.where((conversation) {
      final matchesFilter = switch (filter) {
        ConversationFilter.all => true,
        ConversationFilter.unread => conversation.unreadCount > 0,
        ConversationFilter.groups => conversation.type == ConversationType.group,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return conversation.title.toLowerCase().contains(query) ||
          conversation.lastMessagePreview.toLowerCase().contains(query);
    }).toList();
  }

  ChatState copyWith({
    List<Conversation>? conversations,
    Map<String, List<ChatMessage>>? messagesByConversation,
    Map<String, List<ChatMember>>? membersByConversation,
    Map<String, List<String>>? typingUsersByConversation,
    Set<String>? onlineUserIds,
    String? selectedConversationId,
    bool clearSelectedConversation = false,
    ChatMessage? replyingTo,
    bool clearReplyingTo = false,
    String? searchQuery,
    ConversationFilter? filter,
    bool? isLoading,
    bool? isLoadingOlder,
    bool? hasMoreHistory,
    bool? isConnected,
    bool? isHydratedFromCache,
  }) {
    return ChatState(
      conversations: conversations ?? this.conversations,
      messagesByConversation:
          messagesByConversation ?? this.messagesByConversation,
      membersByConversation:
          membersByConversation ?? this.membersByConversation,
      typingUsersByConversation:
          typingUsersByConversation ?? this.typingUsersByConversation,
      onlineUserIds: onlineUserIds ?? this.onlineUserIds,
      selectedConversationId: clearSelectedConversation
          ? null
          : (selectedConversationId ?? this.selectedConversationId),
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      searchQuery: searchQuery ?? this.searchQuery,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      isLoadingOlder: isLoadingOlder ?? this.isLoadingOlder,
      hasMoreHistory: hasMoreHistory ?? this.hasMoreHistory,
      isConnected: isConnected ?? this.isConnected,
      isHydratedFromCache: isHydratedFromCache ?? this.isHydratedFromCache,
    );
  }
}

/// Configurable expiry sweep interval; set to `null` in widget tests to avoid
/// background periodic timers.
final expirySweepIntervalProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 15),
);

class ChatController extends Notifier<ChatState> {
  final _uuid = const Uuid();
  StreamSubscription<List<Conversation>>? _convSub;
  StreamSubscription<Set<String>>? _onlineSub;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<List<ChatMessage>>? _activeMsgSub;
  StreamSubscription<List<String>>? _activeTypingSub;
  Timer? _typingDebounce;
  Timer? _expirySweepTimer;
  bool _isCurrentlyTyping = false;

  @override
  ChatState build() {
    final repo = ref.watch(chatRepositoryProvider);
    ref.watch(chatCacheStoreProvider);
    final sweepInterval = ref.watch(expirySweepIntervalProvider);

    _convSub?.cancel();
    _convSub = repo.watchConversations().listen((conversations) {
      final synced = _applyOnlineFlags(conversations, state.onlineUserIds);
      state = state.copyWith(conversations: synced);
      ref.read(chatCacheStoreProvider).saveConversations(synced);
    });

    _onlineSub?.cancel();
    _onlineSub = repo.watchOnlineUserIds().listen((onlineIds) {
      final synced = _applyOnlineFlags(state.conversations, onlineIds);
      state = state.copyWith(
        onlineUserIds: onlineIds,
        conversations: synced,
      );
    });

    _connSub?.cancel();
    _connSub = repo.watchConnectionStatus().listen((connected) {
      state = state.copyWith(isConnected: connected);
    });

    _expirySweepTimer?.cancel();
    if (sweepInterval != null) {
      _expirySweepTimer = Timer.periodic(
        sweepInterval,
        (_) => purgeExpiredMessages(),
      );
    }

    ref.onDispose(() {
      _typingDebounce?.cancel();
      _expirySweepTimer?.cancel();
      _convSub?.cancel();
      _onlineSub?.cancel();
      _connSub?.cancel();
      _activeMsgSub?.cancel();
      _activeTypingSub?.cancel();
    });

    Future.microtask(loadConversations);
    return const ChatState(isLoading: true);
  }

  Future<int> purgeExpiredMessages() async {
    final now = DateTime.now();
    final cache = ref.read(chatCacheStoreProvider);
    var removedLocally = 0;

    final cleanedMap = <String, List<ChatMessage>>{};
    for (final entry in state.messagesByConversation.entries) {
      final kept = <ChatMessage>[];
      for (final message in entry.value) {
        final expired =
            message.expiresAt != null && !message.expiresAt!.isAfter(now);
        if (expired) {
          removedLocally++;
          await cache.deleteMessage(message.id);
        } else {
          kept.add(message);
        }
      }
      cleanedMap[entry.key] = kept;
    }

    if (removedLocally > 0) {
      state = state.copyWith(messagesByConversation: cleanedMap);
    }

    final removedRemotely =
        await ref.read(chatRepositoryProvider).purgeExpiredMessages();
    return removedLocally > removedRemotely ? removedLocally : removedRemotely;
  }

  List<Conversation> _applyOnlineFlags(
    List<Conversation> conversations,
    Set<String> onlineIds,
  ) {
    if (onlineIds.isEmpty) return conversations;
    return conversations.map((c) {
      if (c.peerUserId != null) {
        return c.copyWith(isOnline: onlineIds.contains(c.peerUserId));
      }
      return c;
    }).toList();
  }

  Future<void> loadConversations() async {
    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);
    final currentUser = ref.read(authControllerProvider).user;

    final cachedConvs = await cache.getCachedConversations();
    if (cachedConvs.isNotEmpty) {
      final firstId = state.selectedConversationId ?? cachedConvs.first.id;
      final cachedMsgs = await cache.getCachedMessages(firstId);
      state = state.copyWith(
        conversations: cachedConvs,
        selectedConversationId: firstId,
        messagesByConversation: {
          ...state.messagesByConversation,
          firstId: cachedMsgs,
        },
        isLoading: false,
        isHydratedFromCache: true,
      );
    }

    if (currentUser != null) {
      await repo.trackPresence(currentUser);
    }

    final conversations = await repo.fetchConversations();
    await cache.saveConversations(conversations);

    final initialId = state.selectedConversationId ??
        (conversations.isNotEmpty ? conversations.first.id : null);

    final messageMap = Map<String, List<ChatMessage>>.from(
      state.messagesByConversation,
    );
    final memberMap = Map<String, List<ChatMember>>.from(
      state.membersByConversation,
    );

    if (initialId != null) {
      final messages = await repo.fetchMessages(initialId);
      final members = await repo.fetchMembers(initialId);
      messageMap[initialId] = messages;
      memberMap[initialId] = members;
      await cache.saveMessages(initialId, messages);
      _subscribeToActiveRoom(initialId);
    }

    state = state.copyWith(
      conversations: conversations,
      messagesByConversation: messageMap,
      membersByConversation: memberMap,
      selectedConversationId: initialId,
      isLoading: false,
    );
  }

  void _subscribeToActiveRoom(String conversationId) {
    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);

    _activeMsgSub?.cancel();
    _activeMsgSub = repo.watchMessages(conversationId).listen((messages) {
      state = state.copyWith(
        messagesByConversation: {
          ...state.messagesByConversation,
          conversationId: messages,
        },
      );
      cache.saveMessages(conversationId, messages);
    });

    _activeTypingSub?.cancel();
    _activeTypingSub = repo.watchTypingUsers(conversationId).listen((users) {
      final me = ref.read(authControllerProvider).user?.displayName;
      final others = users.where((name) => name != me).toList();
      state = state.copyWith(
        typingUsersByConversation: {
          ...state.typingUsersByConversation,
          conversationId: others,
        },
      );
    });
  }

  Future<void> selectConversation(String conversationId) async {
    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);

    final cached = await cache.getCachedMessages(conversationId);
    state = state.copyWith(
      selectedConversationId: conversationId,
      clearReplyingTo: true,
      hasMoreHistory: true,
      messagesByConversation: {
        ...state.messagesByConversation,
        if (cached.isNotEmpty) conversationId: cached,
      },
    );

    _subscribeToActiveRoom(conversationId);

    final messages = await repo.fetchMessages(conversationId);
    final latestId = messages.isNotEmpty ? messages.last.id : null;
    await repo.markAsRead(conversationId, upToMessageId: latestId);

    final refreshedMessages = await repo.fetchMessages(conversationId);
    final members = await repo.fetchMembers(conversationId);
    final conversations = await repo.fetchConversations();

    await cache.saveMessages(conversationId, refreshedMessages);
    await cache.saveConversations(conversations);

    state = state.copyWith(
      conversations: conversations,
      selectedConversationId: conversationId,
      hasMoreHistory: refreshedMessages.length >= 50,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversationId: refreshedMessages,
      },
      membersByConversation: {
        ...state.membersByConversation,
        conversationId: members,
      },
    );
  }

  Future<void> loadOlderMessages() async {
    final conversationId = state.selectedConversationId;
    final current = state.activeMessages;
    if (conversationId == null ||
        state.isLoadingOlder ||
        !state.hasMoreHistory ||
        current.isEmpty) {
      return;
    }

    state = state.copyWith(isLoadingOlder: true);
    final older = await ref.read(chatRepositoryProvider).fetchMessages(
          conversationId,
          limit: 30,
          before: current.first.createdAt,
        );

    final existingIds = current.map((m) => m.id).toSet();
    final uniqueOlder = older.where((m) => !existingIds.contains(m.id)).toList();

    state = state.copyWith(
      isLoadingOlder: false,
      hasMoreHistory: uniqueOlder.length >= 30,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversationId: [...uniqueOlder, ...current],
      },
    );
  }

  void setReplyingTo(ChatMessage? message) {
    if (message == null) {
      state = state.copyWith(clearReplyingTo: true);
    } else {
      state = state.copyWith(replyingTo: message);
    }
  }

  void clearSelection() {
    _activeMsgSub?.cancel();
    _activeTypingSub?.cancel();
    state = state.copyWith(
      clearSelectedConversation: true,
      clearReplyingTo: true,
    );
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setFilter(ConversationFilter filter) {
    state = state.copyWith(filter: filter);
  }

  void notifyComposerChanged(String text) {
    final conversation = state.selectedConversation;
    final user = ref.read(authControllerProvider).user;
    if (conversation == null || user == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final hasText = text.trim().isNotEmpty;

    if (hasText && !_isCurrentlyTyping) {
      _isCurrentlyTyping = true;
      repo.setTyping(
        conversationId: conversation.id,
        user: user,
        isTyping: true,
      );
    }

    _typingDebounce?.cancel();
    if (!hasText) {
      if (_isCurrentlyTyping) {
        _isCurrentlyTyping = false;
        repo.setTyping(
          conversationId: conversation.id,
          user: user,
          isTyping: false,
        );
      }
      return;
    }

    _typingDebounce = Timer(const Duration(milliseconds: 2500), () {
      _isCurrentlyTyping = false;
      repo.setTyping(
        conversationId: conversation.id,
        user: user,
        isTyping: false,
      );
    });
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    final conversation = state.selectedConversation;
    final currentUser = ref.read(authControllerProvider).user;
    if (trimmed.isEmpty || conversation == null || currentUser == null) return;

    final replyTarget = state.replyingTo;
    notifyComposerChanged('');

    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);

    final optimisticId = 'optimistic-${_uuid.v4()}';
    final now = DateTime.now();
    final expiresAt = conversation.disappearingTimer.seconds != null
        ? now.add(Duration(seconds: conversation.disappearingTimer.seconds!))
        : null;

    final optimisticMessage = ChatMessage(
      id: optimisticId,
      conversationId: conversation.id,
      senderId: currentUser.id,
      senderName: currentUser.displayName,
      content: trimmed,
      createdAt: now,
      status: MessageDeliveryStatus.sending,
      expiresAt: expiresAt,
      replyToMessageId: replyTarget?.id,
      replyToSenderName: replyTarget?.senderName,
      replyToPreview: replyTarget?.content,
    );

    final existing = state.messagesByConversation[conversation.id] ?? const [];
    final optimisticList = [...existing, optimisticMessage];
    final optimisticConvs = state.conversations.map((c) {
      if (c.id != conversation.id) return c;
      return c.copyWith(
        lastMessagePreview: trimmed,
        lastMessageAt: now,
        unreadCount: 0,
      );
    }).toList();

    state = state.copyWith(
      clearReplyingTo: true,
      conversations: optimisticConvs,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversation.id: optimisticList,
      },
    );
    await cache.upsertMessage(optimisticMessage);

    try {
      await repo.sendMessage(
        conversationId: conversation.id,
        sender: currentUser,
        content: trimmed,
        timer: conversation.disappearingTimer,
        replyTo: replyTarget,
      );
      await cache.deleteMessage(optimisticId);

      final updatedMessages = await repo.fetchMessages(conversation.id);
      final updatedConversations = await repo.fetchConversations();

      await cache.saveMessages(conversation.id, updatedMessages);
      await cache.saveConversations(updatedConversations);

      state = state.copyWith(
        conversations: updatedConversations,
        messagesByConversation: {
          ...state.messagesByConversation,
          conversation.id: updatedMessages,
        },
      );
    } catch (_) {
      final failedMessage = optimisticMessage.copyWith(
        status: MessageDeliveryStatus.failed,
      );
      final failedList =
          (state.messagesByConversation[conversation.id] ?? const [])
              .map((m) => m.id == optimisticId ? failedMessage : m)
              .toList();
      await cache.upsertMessage(failedMessage);
      state = state.copyWith(
        messagesByConversation: {
          ...state.messagesByConversation,
          conversation.id: failedList,
        },
      );
    }
  }

  Future<void> toggleReaction(String messageId, String emoji) async {
    final conversationId = state.selectedConversationId;
    final userId = ref.read(authControllerProvider).user?.id;
    if (conversationId == null || userId == null) return;

    final repo = ref.read(chatRepositoryProvider);
    await repo.toggleReaction(
      conversationId: conversationId,
      messageId: messageId,
      userId: userId,
      emoji: emoji,
    );
    final updatedMessages = await repo.fetchMessages(conversationId);
    state = state.copyWith(
      messagesByConversation: {
        ...state.messagesByConversation,
        conversationId: updatedMessages,
      },
    );
  }

  Future<void> deleteMessage(String messageId) async {
    final conversationId = state.selectedConversationId;
    if (conversationId == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);
    await repo.deleteMessage(
      conversationId: conversationId,
      messageId: messageId,
    );
    await cache.deleteMessage(messageId);

    final updatedMessages = await repo.fetchMessages(conversationId);
    final updatedConversations = await repo.fetchConversations();
    state = state.copyWith(
      conversations: updatedConversations,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversationId: updatedMessages,
      },
    );
  }

  Future<void> retryFailedMessage(ChatMessage failedMessage) async {
    final cache = ref.read(chatCacheStoreProvider);
    final currentList =
        (state.messagesByConversation[failedMessage.conversationId] ?? const [])
            .where((m) => m.id != failedMessage.id)
            .toList();
    await cache.deleteMessage(failedMessage.id);
    state = state.copyWith(
      messagesByConversation: {
        ...state.messagesByConversation,
        failedMessage.conversationId: currentList,
      },
    );
    await sendMessage(failedMessage.content);
  }

  Future<void> sendMediaMessage(
    MediaPayload payload, {
    String caption = '',
  }) async {
    final conversation = state.selectedConversation;
    final currentUser = ref.read(authControllerProvider).user;
    if (conversation == null || currentUser == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);

    await repo.sendMediaMessage(
      conversationId: conversation.id,
      sender: currentUser,
      payload: payload,
      caption: caption,
      timer: conversation.disappearingTimer,
    );

    final updatedMessages = await repo.fetchMessages(conversation.id);
    final updatedConversations = await repo.fetchConversations();
    await cache.saveMessages(conversation.id, updatedMessages);
    await cache.saveConversations(updatedConversations);

    state = state.copyWith(
      conversations: updatedConversations,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversation.id: updatedMessages,
      },
    );
  }

  Future<void> createConversation({
    required String title,
    required ConversationType type,
    List<ChatMember> initialMembers = const [],
  }) async {
    final currentUser = ref.read(authControllerProvider).user;
    if (title.trim().isEmpty || currentUser == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final cache = ref.read(chatCacheStoreProvider);
    final created = await repo.createConversation(
      creator: currentUser,
      title: title,
      type: type,
      initialMembers: initialMembers,
    );
    final messages = await repo.fetchMessages(created.id);
    final members = await repo.fetchMembers(created.id);
    final conversations = await repo.fetchConversations();

    await cache.saveConversations(conversations);
    await cache.saveMessages(created.id, messages);
    _subscribeToActiveRoom(created.id);

    state = state.copyWith(
      conversations: conversations,
      selectedConversationId: created.id,
      messagesByConversation: {
        ...state.messagesByConversation,
        created.id: messages,
      },
      membersByConversation: {
        ...state.membersByConversation,
        created.id: members,
      },
    );
  }

  Future<List<ChatMember>> searchUsers(String query) {
    return ref.read(chatRepositoryProvider).searchUsers(query);
  }

  Future<void> addMemberToSelected(ChatMember member) async {
    final conversation = state.selectedConversation;
    final actor = ref.read(authControllerProvider).user;
    if (conversation == null || actor == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final updatedMembers = await repo.addMember(
      conversationId: conversation.id,
      member: member,
      actor: actor,
    );
    final updatedMessages = await repo.fetchMessages(conversation.id);
    final updatedConversations = await repo.fetchConversations();

    state = state.copyWith(
      conversations: updatedConversations,
      membersByConversation: {
        ...state.membersByConversation,
        conversation.id: updatedMembers,
      },
      messagesByConversation: {
        ...state.messagesByConversation,
        conversation.id: updatedMessages,
      },
    );
  }

  Future<void> removeMemberFromSelected(String userId) async {
    final conversation = state.selectedConversation;
    final actor = ref.read(authControllerProvider).user;
    if (conversation == null || actor == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final updatedMembers = await repo.removeMember(
      conversationId: conversation.id,
      userId: userId,
      actor: actor,
    );
    final updatedMessages = await repo.fetchMessages(conversation.id);
    final updatedConversations = await repo.fetchConversations();

    state = state.copyWith(
      conversations: updatedConversations,
      membersByConversation: {
        ...state.membersByConversation,
        conversation.id: updatedMembers,
      },
      messagesByConversation: {
        ...state.messagesByConversation,
        conversation.id: updatedMessages,
      },
    );
  }

  Future<void> updateDisappearingTimer(DisappearingTimer timer) async {
    final conversation = state.selectedConversation;
    if (conversation == null) return;

    final repo = ref.read(chatRepositoryProvider);
    await repo.updateDisappearingTimer(
      conversationId: conversation.id,
      timer: timer,
    );
    final conversations = await repo.fetchConversations();
    await ref.read(chatCacheStoreProvider).saveConversations(conversations);
    state = state.copyWith(conversations: conversations);
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
