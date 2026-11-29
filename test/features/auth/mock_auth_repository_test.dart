import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/features/auth/data/auth_repository.dart';

void main() {
  group('MockAuthRepository', () {
    late MockAuthRepository repo;

    setUp(() {
      repo = MockAuthRepository();
    });

    tearDown(() {
      repo.dispose();
    });

    test('signs in as demo user and updates profile', () async {
      final user = await repo.signInAsDemo();
      expect(user.displayName, 'Hank');
      expect(repo.currentUser?.id, user.id);

      final updated = await repo.updateProfile(
        displayName: 'Hank Lin',
        statusMessage: '加密聊天中',
      );
      expect(updated.displayName, 'Hank Lin');
      expect(updated.statusMessage, '加密聊天中');
    });

    test('rejects invalid email and short password', () async {
      await expectLater(
        repo.signIn(email: 'not-an-email', password: 'password123'),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        repo.signIn(email: 'user@example.com', password: '123'),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('signs out cleanly', () async {
      await repo.signInAsDemo();
      await repo.signOut();
      expect(repo.currentUser, isNull);
    });
  });
}
