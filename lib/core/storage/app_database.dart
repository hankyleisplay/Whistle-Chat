import 'package:drift/drift.dart';

part 'app_database.g.dart';

class CachedConversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get type => text()();
  IntColumn get memberCount => integer()();
  TextColumn get lastMessagePreview => text()();
  DateTimeColumn get lastMessageAt => dateTime()();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();
  BoolColumn get isEncrypted => boolean().withDefault(const Constant(true))();
  IntColumn get disappearingSeconds => integer().nullable()();
  TextColumn get peerUserId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedMessages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text()();
  TextColumn get senderId => text()();
  TextColumn get senderName => text()();
  TextColumn get content => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get messageType => text().withDefault(const Constant('text'))();
  TextColumn get status => text().withDefault(const Constant('read'))();
  BoolColumn get isEncrypted => boolean().withDefault(const Constant(true))();
  DateTimeColumn get expiresAt => dateTime().nullable()();
  TextColumn get attachmentName => text().nullable()();
  TextColumn get attachmentMeta => text().nullable()();
  IntColumn get readByCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [CachedConversations, CachedMessages])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}
