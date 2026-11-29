import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/chat/data/chat_repository.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

enum ConversationFilter { all, unread, groups }

@immutable
class ChatState {
  const ChatState({
    this.conversations = const [],
    this.messagesByConversation = const {},
    this.selectedConversationId,
    this.searchQuery = '',
    this.filter = ConversationFilter.all,
    this.isLoading = false,
  });

  final List<Conversation> conversations;
  final Map<String, List<ChatMessage>> messagesByConversation;
  final String? selectedConversationId;
  final String searchQuery;
  final ConversationFilter filter;
  final bool isLoading;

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
    String? selectedConversationId,
    bool clearSelectedConversation = false,
    String? searchQuery,
    ConversationFilter? filter,
    bool? isLoading,
  }) {
    return ChatState(
      conversations: conversations ?? this.conversations,
      messagesByConversation:
          messagesByConversation ?? this.messagesByConversation,
      selectedConversationId: clearSelectedConversation
          ? null
          : (selectedConversationId ?? this.selectedConversationId),
      searchQuery: searchQuery ?? this.searchQuery,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class ChatController extends Notifier<ChatState> {
  @override
  ChatState build() {
    ref.watch(chatRepositoryProvider);
    Future.microtask(loadConversations);
    return const ChatState(isLoading: true);
  }

  Future<void> loadConversations() async {
    final repo = ref.read(chatRepositoryProvider);
    final conversations = await repo.fetchConversations();
    final initialId = state.selectedConversationId ??
        (conversations.isNotEmpty ? conversations.first.id : null);

    Map<String, List<ChatMessage>> messageMap = Map.from(
      state.messagesByConversation,
    );
    if (initialId != null) {
      messageMap[initialId] = await repo.fetchMessages(initialId);
    }

    state = state.copyWith(
      conversations: conversations,
      messagesByConversation: messageMap,
      selectedConversationId: initialId,
      isLoading: false,
    );
  }

  Future<void> selectConversation(String conversationId) async {
    final repo = ref.read(chatRepositoryProvider);
    await repo.markAsRead(conversationId);
    final messages = await repo.fetchMessages(conversationId);
    final conversations = await repo.fetchConversations();

    state = state.copyWith(
      conversations: conversations,
      selectedConversationId: conversationId,
      messagesByConversation: {
        ...state.messagesByConversation,
        conversationId: messages,
      },
    );
  }

  void clearSelection() {
    state = state.copyWith(clearSelectedConversation: true);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setFilter(ConversationFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    final conversation = state.selectedConversation;
    final currentUser = ref.read(authControllerProvider).user;
    if (trimmed.isEmpty || conversation == null || currentUser == null) return;

    final repo = ref.read(chatRepositoryProvider);
    await repo.sendMessage(
      conversationId: conversation.id,
      sender: currentUser,
      content: trimmed,
      timer: conversation.disappearingTimer,
    );

    final updatedMessages = await repo.fetchMessages(conversation.id);
    final updatedConversations = await repo.fetchConversations();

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
  }) async {
    final currentUser = ref.read(authControllerProvider).user;
    if (title.trim().isEmpty || currentUser == null) return;

    final repo = ref.read(chatRepositoryProvider);
    final created = await repo.createConversation(
      creator: currentUser,
      title: title,
      type: type,
    );
    final messages = await repo.fetchMessages(created.id);
    final conversations = await repo.fetchConversations();

    state = state.copyWith(
      conversations: conversations,
      selectedConversationId: created.id,
      messagesByConversation: {
        ...state.messagesByConversation,
        created.id: messages,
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
    state = state.copyWith(conversations: conversations);
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
